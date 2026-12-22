// 試玩版的規則，跟畫面分開，node 也能直接跑（sim.js）。要調難度只改這個檔。
(function (root) {
  const TANKS = [
    { id: "food", name: "飲食", budget: 8000 },
    { id: "ride", name: "交通", budget: 1500 },
    { id: "shop", name: "購物", budget: 3000 },
    { id: "fun", name: "娛樂", budget: 2000 },
  ];
  const DECOR = [
    { id: "G01", name: "水草", cost: 15 },
    { id: "G02", name: "石頭", cost: 15 },
    { id: "G03", name: "貝殼", cost: 20 },
    { id: "G04", name: "珊瑚", cost: 30 },
  ];
  // tank：只去哪一缸。min／max：那一缸的水剩百分之幾。decor：旁邊要有什麼。day：幾號以後。
  const FISH = [
    { id: "D01", name: "孔雀魚", min: 20 },
    { id: "D02", name: "小丑魚", tank: "food", min: 50 },
    { id: "D03", name: "蝴蝶魚", tank: "shop", min: 50 },
    { id: "D04", name: "海龜", tank: "food", min: 50, decor: "G04" },
    { id: "D05", name: "清潔蝦", max: 40 },
    { id: "D06", name: "鸚哥魚", tank: "fun", min: 50 },
    { id: "D07", name: "魟魚", tank: "ride", min: 50, decor: "G02" },
    { id: "D08", name: "藍倒吊", min: 80, day: 10 },
    { id: "D09", name: "神仙魚", tank: "shop", min: 40, decor: "G01" },
    { id: "D10", name: "雀鯛", tank: "ride", min: 30 },
    { id: "D11", name: "獅子魚", tank: "fun", min: 30, decor: "G04" },
    { id: "D12", name: "飛魚", tank: "ride", min: 70 },
    { id: "F02", name: "寄居蟹", max: 40, decor: "G03" },
    { id: "F03", name: "海星", max: 15 },
    { id: "V01", name: "河豚", tank: "food", min: 30, day: 20 },
    { id: "V02", name: "海馬", tank: "fun", min: 20, decor: "G01" },
    { id: "V03", name: "翻車魚", min: 60, day: 25 },
  ];
  const HOME_AT = 3; // 來幾次就住下來（正式版想做 5 次，試玩縮短）
  const DAYS = 30;
  const PEARLS_START = 20;
  const PEARLS_WEEK = 5;
  const PEARLS_MONTH = 10;

  const newGame = () => ({
    v: 1, month: 1, day: 1, stage: "day", spent: { food: 0, ride: 0, shop: 0, fun: 0 }, rows: [], picked: [],
    bait: null, pearls: PEARLS_START, decor: {}, seen: {}, clues: {}, log: [], guest: null, checked: false,
  });
  const budget = (t) => TANKS.find((x) => x.id === t).budget;
  const left = (g, t) => budget(t) - g.spent[t];
  const water = (g, t) => Math.max(0, Math.round((left(g, t) / budget(t)) * 100));
  const hasDecor = (g, t, d) => g.decor[d] === t;
  const autoBait = (g) => TANKS.reduce((a, b) => (water(g, b.id) > water(g, a.id) ? b : a)).id;
  const isSunday = (g) => g.day % 7 === 0;

  // 每個條件一條提示。ok 是現在在那一缸做到了沒。
  function conditions(f) {
    const list = [];
    if (f.tank) list.push({ key: "tank", ok: (g, t) => t === f.tank });
    if (f.min) list.push({ key: "water", ok: (g, t) => water(g, t) >= f.min });
    if (f.max) list.push({ key: "water", ok: (g, t) => water(g, t) < f.max });
    if (f.decor) list.push({ key: "decor", ok: (g, t) => hasDecor(g, t, f.decor) });
    if (f.day) list.push({ key: "day", ok: (g) => g.day >= f.day });
    return list;
  }
  const comes = (g, f, t) => conditions(f).every((c) => c.ok(g, t));

  /** 今晚誰會來：條件都符合的裡面挑最久沒來的。都沒來過就挑條件最多的。沒有抽籤。 */
  function whoComes(g, t) {
    const last = (f) => (g.seen[f.id] ? g.seen[f.id].last : -1);
    return FISH.filter((f) => comes(g, f, t))
      .sort((a, b) => last(a) - last(b) || conditions(b).length - conditions(a).length)[0] || null;
  }
  /** 只差一點的那一種：給一條還沒給過的提示，先給沒做到的那一條。 */
  function nearMiss(g, t) {
    const known = (f) => g.clues[f.id] || [];
    const near = FISH.filter((f) => !g.seen[f.id] && !comes(g, f, t) && conditions(f).some((c) => !known(f).includes(c.key)))
      .map((f) => ({ f, miss: conditions(f).filter((c) => !c.ok(g, t)) }))
      .sort((a, b) => a.miss.length - b.miss.length || known(b.f).length - known(a.f).length)[0];
    if (!near) return null;
    const clue = near.miss.concat(conditions(near.f)).find((c) => !known(near.f).includes(c.key));
    return { id: near.f.id, key: clue.key };
  }

  // 每天會遇到的花費。全部都花會超支三成左右，要自己挑。日子固定，每次玩都一樣，才好比較。
  const FOOD = [["早餐", 55], ["便當", 110], ["晚餐", 150], ["手搖飲", 65], ["咖啡", 80], ["鹹酥雞", 90]];
  const SHOP = [["襪子", 290], ["保養品", 780], ["外套", 1280], ["手機殼", 390], ["書", 420], ["行動電源", 690]];
  const FUN = [["電影票", 320], ["KTV", 560], ["展覽", 350], ["遊戲", 590], ["按摩", 700]];
  function offers(g) {
    const n = (g.month - 1) * DAYS + g.day;
    const list = [["food", ...FOOD[n % 3]], ["food", ...FOOD[(n + 1) % 3]], ["ride", "捷運", 40]];
    if (n % 2) list.push(["food", ...FOOD[3 + (n % 3)]]);
    if (n % 6 === 5) list.push(["food", "聚餐", 480]);
    if (n % 5 === 3) list.push(["ride", "計程車", 220]);
    if (n % 5 === 2) list.push(["shop", ...SHOP[Math.floor(n / 5) % SHOP.length]]);
    if (n % 6 === 0) list.push(["fun", ...FUN[Math.floor(n / 6) % FUN.length]]);
    return list.map(([tank, name, amount], i) => ({ i, tank, name, amount }));
  }

  function spend(g, i) {
    const o = offers(g)[i];
    if (!o || g.stage !== "day" || g.picked.includes(i)) return null;
    g.picked.push(i);
    g.spent[o.tank] += o.amount;
    const row = { tank: o.tank, name: o.name, amount: o.amount, day: g.day };
    g.rows.push(row);
    return row;
  }
  function undo(g, i) {
    const at = g.picked.indexOf(i), o = offers(g)[i];
    if (at < 0 || g.stage !== "day") return;
    g.picked.splice(at, 1);
    g.spent[o.tank] -= o.amount;
    g.rows.splice(g.rows.findIndex((r) => r.day === g.day && r.name === o.name && r.tank === o.tank), 1);
  }
  function check(g) {
    if (!isSunday(g) || g.checked || g.stage !== "day") return false;
    g.checked = true; g.pearls += PEARLS_WEEK; return true;
  }
  /** 天黑：決定誰來、給提示，跳到隔天早上（還沒揭曉）。 */
  function sleep(g) {
    if (g.stage !== "day") return;
    const tank = g.bait || autoBait(g);
    const f = whoComes(g, tank), hint = nearMiss(g, tank);
    g.guest = { tank, id: f && f.id, hint };
    g.stage = "morning";
  }
  /** 早上揭曉：記進圖鑑，進到新的一天。 */
  function reveal(g) {
    if (g.stage !== "morning") return null;
    const { tank, id, hint } = g.guest, stamp = (g.month - 1) * DAYS + g.day;
    const old = g.seen[id];
    if (id) g.seen[id] = { times: (old ? old.times : 0) + 1, last: stamp, first: old ? old.first : stamp, tank };
    if (hint) (g.clues[hint.id] = g.clues[hint.id] || []).push(hint.key);
    const result = { tank, id, hint, isNew: !!id && !old, times: id ? g.seen[id].times : 0 };
    g.log.push({ day: g.day, id, isNew: result.isNew });
    g.picked = []; g.checked = false; g.bait = null;
    if (g.day >= DAYS) { g.stage = "end"; g.pearls += PEARLS_MONTH; } else { g.day += 1; g.stage = "day"; }
    return result;
  }
  function nextMonth(g) {
    if (g.stage !== "end") return;
    Object.assign(g, { month: g.month + 1, day: 1, stage: "day", spent: { food: 0, ride: 0, shop: 0, fun: 0 }, rows: [], guest: null });
  }
  function place(g, d, tank) {
    if (!(d in g.decor)) {
      const cost = DECOR.find((x) => x.id === d).cost;
      if (g.pearls < cost) return false;
      g.pearls -= cost;
    }
    g.decor[d] = tank; return true;
  }
  const api = { TANKS, DECOR, FISH, HOME_AT, DAYS, newGame, left, water, autoBait, isSunday, conditions, whoComes, nearMiss, offers, spend, undo, check, sleep, reveal, nextMonth, place };
  if (typeof module !== "undefined") module.exports = api; else root.Rules = api;
})(this);
