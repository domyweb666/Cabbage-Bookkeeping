// 每週喊價試玩版的規則，跟畫面分開，node 也能直接跑（sim.js）。要調難度只改這個檔。
(function (root) {
  // usual：平常一週花多少。must：躲不掉的花費（名稱、最少、最多、一週幾天）。wants：可買可不買。
  const TANKS = [
    { id: "food", name: "飲食", usual: 2300, must: ["三餐", 140, 200, 7], fish: ["D02", "V01", "D04"],
      wants: [["手搖飲", 65], ["咖啡", 90], ["鹹酥雞", 110], ["外送", 230], ["甜點", 130], ["朋友聚餐", 420], ["宵夜", 160], ["早午餐", 260], ["吃到飽", 520]] },
    { id: "ride", name: "交通", usual: 660, must: ["通勤", 40, 65, 5], fish: ["D10", "D12", "D07"],
      wants: [["計程車", 150], ["共享機車", 45], ["下雨叫車", 120], ["共享單車", 20], ["停車費", 60], ["睡過頭叫車", 170], ["租機車", 200], ["客運", 80], ["深夜計程車", 210]] },
    { id: "shop", name: "購物", usual: 1300, must: ["日用品", 90, 170, 3], fish: ["D03", "D09", "D08"],
      wants: [["襪子", 150], ["保養品", 480], ["手機殼", 290], ["書", 320], ["小盆栽", 120], ["特價上衣", 390], ["香氛蠟燭", 350], ["文具", 80], ["新杯子", 220]] },
    { id: "fun", name: "娛樂", usual: 1000, must: ["串流月費", 80, 130, 2], fish: ["D06", "V02", "D11"],
      wants: [["電影", 320], ["唱歌", 420], ["扭蛋", 80], ["展覽", 280], ["手機遊戲", 170], ["桌遊店", 250], ["漫畫", 110], ["按摩", 500], ["貼圖", 60]] },
  ];
  const FISH = {
    D02: "小丑魚", V01: "河豚", D04: "海龜", D10: "雀鯛", D12: "飛魚", D07: "魟魚", D03: "蝴蝶魚", D09: "神仙魚", D08: "藍倒吊",
    D06: "鸚哥魚", V02: "海馬", D11: "獅子魚", F02: "寄居蟹", V03: "翻車魚",
  };
  const CALLS = [{ name: "小魚影", pct: 95 }, { name: "中魚影", pct: 82 }, { name: "大魚影", pct: 70 }];
  const WEEKS = 4, PATIENCE = 3, WANTS = 9, RECALL_DAY = 4;
  const tankOf = (id) => TANKS.find((t) => t.id === id);
  const round = (n) => Math.round(n / 10) * 10;

  const newGame = (seed) => ({ v: 1, seed: seed >>> 0 || 1, month: 1, week: 1, stage: "bid", tank: null, call: null, events: [], at: 0,
    spent: 0, patience: PATIENCE, recalled: false, asked: false, rows: [], seen: {}, last: null, results: [] });
  // 亂數存在 seed 裡，重新整理不會換一批花費
  function rand(g) { g.seed = (g.seed + 0x6d2b79f5) >>> 0; let t = g.seed; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }
  const shuffle = (g, a) => { a = a.slice(); for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(rand(g) * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };

  /** 平常一週花多少，試玩版固定。正式版只看沒喊價的那幾週，不然守得越好下次越難。 */
  const usual = (g, id) => tankOf(id).usual;
  const limit = (g, id, call) => round(usual(g, id) * CALLS[call].pct / 100);
  /** 上週喊過的那類這週不能再喊，逼人輪著看每一類。 */
  const canPick = (g, id) => g.stage === "bid" && g.last !== id;

  function makeWeek(g, t) {
    const [name, lo, hi, days] = t.must, mustDays = shuffle(g, [1, 2, 3, 4, 5, 6, 7]).slice(0, days);
    const list = mustDays.map((day) => ({ day, kind: "must", name, amount: Math.round(lo + rand(g) * (hi - lo)) }));
    const wantDays = shuffle(g, [1, 2, 3, 4, 5, 6, 7, 2, 5, 6, 7]).slice(0, WANTS);
    shuffle(g, t.wants).slice(0, WANTS).forEach(([n, amount], i) => list.push({ day: wantDays[i], kind: "want", name: n, amount: Math.round(amount * (0.9 + rand(g) * 0.2) / 5) * 5 }));
    return list.sort((a, b) => a.day - b.day || (a.kind === "must" ? -1 : b.kind === "must" ? 1 : 0));
  }
  /** 喊價前就知道的事：這週最貴的那一筆是什麼、星期幾。選了類別就排好，換類別再換回來也一樣。 */
  function plan(g, id) { g.plans = g.plans || {}; if (!g.plans[id]) g.plans[id] = makeWeek(g, tankOf(id)); return g.plans[id].filter((e) => e.kind === "want").reduce((a, b) => (b.amount > a.amount ? b : a)); }
  function bid(g, id, call) {
    if (!canPick(g, id)) return false;
    plan(g, id);
    Object.assign(g, { stage: "week", tank: id, call, cap: limit(g, id, call), caps: CALLS.map((_, i) => limit(g, id, i)), events: g.plans[id], at: 0, spent: 0, patience: PATIENCE, recalled: false, asked: false, rows: [], plans: null });
    return true;
  }
  const now = (g) => g.events[g.at] || null;
  const add = (g, e, how) => { g.spent += e.amount; g.rows.push({ ...e, how }); };
  /** 往下走到要做決定的地方。躲不掉的直接記，沒耐心時想要的也直接買。回傳剛剛自動記了哪些。 */
  function run(g) {
    const auto = [];
    while (g.stage === "week") {
      const e = now(g);
      if (!g.asked && (!e || e.day >= RECALL_DAY)) { g.asked = true; g.stage = "recall"; break; }
      if (!e) { g.stage = "count"; break; }
      if (e.kind === "must") { add(g, e, "must"); auto.push({ ...e }); g.at++; continue; }
      if (g.patience <= 0) { add(g, e, "burst"); auto.push({ ...e, burst: true }); g.patience = 2; g.at++; continue; }
      break;
    }
    return auto;
  }
  function choose(g, buy) {
    const e = now(g); if (g.stage !== "week" || !e || e.kind !== "want") return [];
    if (buy) { add(g, e, "buy"); g.patience = Math.min(PATIENCE, g.patience + 1); } else { g.rows.push({ ...e, how: "skip" }); g.patience--; }
    g.at++; return run(g);
  }
  /** 週四可以改喊一次：往下追大的，或往上退一級保住。 */
  function recall(g, call) {
    if (g.stage !== "recall") return [];
    if (call !== g.call) { g.recalled = true; g.from = g.call; g.call = call; g.cap = g.caps[call]; }
    g.stage = "week"; return run(g);
  }
  function count(g) {
    if (g.stage !== "count") return null;
    const win = g.spent <= g.cap, id = win ? tankOf(g.tank).fish[g.call] : g.seen.F02 ? null : "F02";
    const isNew = !!id && !g.seen[id]; if (id) g.seen[id] = (g.seen[id] || 0) + 1;
    const r = { month: g.month, week: g.week, tank: g.tank, call: g.call, cap: g.cap, spent: g.spent, usual: usual(g, g.tank), win, id, isNew };
    g.results.push(r); g.last = g.tank; g.stage = "counted";
    return r;
  }
  function next(g) {
    if (g.stage !== "counted") return;
    g.tank = null; g.rows = [];
    if (g.week < WEEKS) { g.week++; g.stage = "bid"; return; }
    g.stage = "end"; if (monthWins(g) >= 3) g.seen.V03 = (g.seen.V03 || 0) + 1;
  }
  const monthRows = (g) => g.results.filter((r) => r.month === g.month);
  const monthWins = (g) => monthRows(g).filter((r) => r.win).length;
  function nextMonth(g) { if (g.stage === "end") Object.assign(g, { month: g.month + 1, week: 1, stage: "bid" }); }
  const api = { TANKS, FISH, CALLS, WEEKS, PATIENCE, newGame, tankOf, usual, limit, canPick, plan, bid, now, run, choose, recall, count, next, nextMonth, monthRows, monthWins };
  if (typeof module !== "undefined") module.exports = api; else root.Rules = api;
})(this);
