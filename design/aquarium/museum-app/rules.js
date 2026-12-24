// 白菜水族館 app 草稿的規則。從試玩版 play-museum/rules.js 改來：
// 票價照規劃檔（0／150／1000／4000／9000），「過一晚」換成真的日子，門票要進館收。
// 花多少錢只拿來顯示，沒有任何一條規則會用到。
(function (root) {
  const KINDS = [
    { id: "food", mat: "海藻", tank: "海藻林" },
    { id: "ride", mat: "礁石", tank: "岩礁" },
    { id: "fun", mat: "珊瑚", tank: "珊瑚礁" },
    { id: "shop", mat: "貝殼", tank: "沙地" },
  ];
  // home：喜歡哪一種缸。size：占幾格。
  const FISH = [
    { id: "D01", name: "孔雀魚", home: "food", size: 1 }, { id: "D02", name: "小丑魚", home: "food", size: 1 },
    { id: "V01", name: "河豚", home: "food", size: 2 }, { id: "D04", name: "海龜", home: "food", size: 3 },
    { id: "D10", name: "雀鯛", home: "ride", size: 1 }, { id: "D05", name: "清潔蝦", home: "ride", size: 1 },
    { id: "D12", name: "飛魚", home: "ride", size: 2 }, { id: "V03", name: "翻車魚", home: "ride", size: 3 },
    { id: "V02", name: "海馬", home: "fun", size: 1 }, { id: "D03", name: "蝴蝶魚", home: "fun", size: 1 },
    { id: "D06", name: "鸚哥魚", home: "fun", size: 2 }, { id: "D11", name: "獅子魚", home: "fun", size: 3 },
    { id: "F03", name: "海星", home: "shop", size: 1 }, { id: "F02", name: "寄居蟹", home: "shop", size: 1 },
    { id: "D08", name: "藍倒吊", home: "shop", size: 2 }, { id: "D07", name: "魟魚", home: "shop", size: 3 },
  ];
  const SIZE = { 1: { name: "小", pop: 2, cost: 10 }, 2: { name: "中", pop: 5, cost: 80 }, 3: { name: "大", pop: 9, cost: 300 } };
  const HALLS = [
    { name: "淺海館", mat: 0, tix: 0, tankTix: 10 },
    { name: "珊瑚館", mat: 20, tix: 150, tankTix: 50 },
    { name: "洄游館", mat: 30, tix: 1000, tankTix: 300 },
    { name: "夜行館", mat: 40, tix: 4000, tankTix: 1000 },
    { name: "深海館", mat: 50, tix: 9000, tankTix: 2500 },
  ];
  const SITES = 6, CAP = [4, 6, 8], TANK_MAT = 6, SHIP = 60;
  // 升級：價錢看這缸當初蓋在第幾館（t.hall），搬家不會變便宜。
  const UP = [{ mat: 8, tix: [50, 150, 400, 1000, 2000] }, { mat: 14, tix: [300, 600, 1500, 3500, 6000] }];
  const PER_DAY = [0, 2, 3, 4], NO_SPEND = 4, RECONCILE = 5, SWAP = 2;
  const MIX = 0.25, DIFF = 0.1, SAME = -0.2;
  const GUESTS = [
    { id: "class", name: "校外教學", want: "想看一缸裡有 3 種魚", ok: (t) => new Set(t.fish).size >= 3 },
    { id: "photo", name: "攝影社", want: "想看有大魚的缸", ok: (t) => t.fish.some((f) => fish(f).size === 3) },
    { id: "date", name: "約會的人", want: "想看有沉船的缸", ok: (t) => t.ship },
  ];
  const fish = (id) => FISH.find((f) => f.id === id), kind = (id) => KINDS.find((k) => k.id === id);
  function rand(n) { let t = (n * 0x9e3779b1 + 0x6d2b79f5) | 0; t = Math.imul(t ^ (t >>> 15), 1 | t); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }

  /** anchor：第幾天是 2026-12-23。yest：昨天有沒有記（null 是還沒有昨天）。due：缸上還沒收的門票。 */
  function newGame(seed = 7, anchor = 1) {
    const g = { seed, day: 1, anchor, mats: { food: 4, ride: 0, fun: 0, shop: 0 }, free: 2, tix: 20, halls: 1, sites: Array(SITES).fill(null),
      store: [], star: 0, n: 0, none: false, week: null, yest: null, got: 0, days: 0, led: [], bal: 48260 };
    g.sites[0] = { k: "food", hall: 0, lv: 0, fish: ["D02", "D01"], ship: false, due: 0 };
    return g;
  }
  const dateOf = (g, day = g.day) => new Date(2026, 11, 23 + day - g.anchor);
  const weekOf = (g) => { const d = dateOf(g); return Math.floor((Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 864e5 + 3) / 7); };

  // ---- 記帳
  /** 再記一筆會拿幾份：第一筆 2，第二、三筆各 1，之後 0。按過「今天沒花錢」就不再多拿。 */
  const nextGain = (g) => g.none ? 0 : PER_DAY[Math.min(3, g.n + 1)] - PER_DAY[Math.min(3, g.n)];
  function record(g, row) {
    const n = nextGain(g); g.n++; g.led.push({ day: g.day, ...row }); g.bal += row.inc ? row.amt : -row.amt;
    if (row.k === "any") g.free += n; else g.mats[row.k] += n;
    return { k: row.k, n };
  }
  function noSpend(g) { if (g.none || g.n) return 0; g.none = true; g.free += NO_SPEND; return NO_SPEND; }
  const canCheck = (g) => g.week !== weekOf(g);
  function check(g) { if (!canCheck(g)) return 0; g.week = weekOf(g); g.free += RECONCILE; return RECONCILE; }

  // ---- 付材料：先用同一種，再用自選，最後 2 份換 1 份（拿最多的那種）。short 是還差幾份。
  function plan(g, k, n) {
    const use = { food: 0, ride: 0, fun: 0, shop: 0 }, left = { ...g.mats }; let need = n, swapped = 0;
    const most = (skip) => KINDS.map((x) => x.id).filter((x) => x !== skip).sort((a, b) => left[b] - left[a])[0];
    const take = (id, c) => { use[id] += c; left[id] -= c; };
    if (k) { const c = Math.min(left[k], need); take(k, c); need -= c; } else while (need > 0 && left[most()]) { take(most(), 1); need--; }
    const free = Math.min(g.free, need); need -= free;
    while (need > 0 && k) { const m = most(k); if (left[m] < SWAP) break; take(m, SWAP); swapped++; need--; }
    return { use, free, swapped, short: need };
  }
  function pay(g, p, tix) { for (const k in p.use) g.mats[k] -= p.use[k]; g.free -= p.free; g.tix -= tix; }
  const total = (g) => g.free + Object.values(g.mats).reduce((a, x) => a + x, 0);

  // ---- 蓋缸、變大、開館
  const hallOf = (i) => Math.floor(i / SITES);
  const used = (t) => t.fish.reduce((a, f) => a + fish(f).size, 0), room = (t) => CAP[t.lv] - used(t);
  function build(g, i, k) {
    const tix = HALLS[hallOf(i)].tankTix, p = plan(g, k, TANK_MAT);
    if (i >= g.halls * SITES || g.sites[i] || p.short || g.tix < tix) return false;
    pay(g, p, tix); g.sites[i] = { k, hall: hallOf(i), lv: 0, fish: [], ship: false, due: 0 }; return true;
  }
  /** 這缸下一次升級要多少。滿級回 null。 */
  function upOf(g, i) { const t = g.sites[i], u = t && UP[t.lv]; return u ? { mat: u.mat, tix: u.tix[t.hall ?? hallOf(i)] } : null; }
  function upgrade(g, i) {
    const t = g.sites[i], u = upOf(g, i), p = u && plan(g, t.k, u.mat);
    if (!p || p.short || g.tix < u.tix) return false;
    pay(g, p, u.tix); t.lv++; return true;
  }
  const canOpen = (g) => { const h = HALLS[g.halls]; return !!h && total(g) >= h.mat && g.tix >= h.tix; };
  function openHall(g) { if (!canOpen(g)) return false; const h = HALLS[g.halls]; pay(g, plan(g, null, h.mat), h.tix); g.halls++; g.sites.push(...Array(SITES).fill(null)); return true; }
  /** 放魚：收起來的先用，沒有才買。 */
  function addFish(g, i, id) {
    const t = g.sites[i], f = fish(id), s = g.store.indexOf(id), cost = s < 0 ? SIZE[f.size].cost : 0;
    if (!t || room(t) < f.size || g.tix < cost) return false;
    if (s >= 0) g.store.splice(s, 1); g.tix -= cost; t.fish.push(id); return true;
  }
  function takeFish(g, i, n) { const [id] = g.sites[i].fish.splice(n, 1); if (id) g.store.push(id); return !!id; }
  function addShip(g, i) { const t = g.sites[i]; if (!t || t.ship || g.tix < SHIP) return false; g.tix -= SHIP; t.ship = true; return true; }
  /** 搬家免費。招牌和還沒收的門票跟著缸走。 */
  function move(g, a, b) { if (a === b) return; [g.sites[a], g.sites[b]] = [g.sites[b], g.sites[a]]; if (g.star === a) g.star = b; else if (g.star === b) g.star = a; }

  // ---- 人氣、門票
  const next = (g, i) => [i - 1, i + 1].filter((j) => j >= 0 && hallOf(i) === hallOf(j) && g.sites[j]);
  /** 在這個位置放這種缸，隔壁帶來多少加減。 */
  const near = (g, i, k) => next(g, i).reduce((a, j) => a + (g.sites[j].k === k ? SAME : DIFF), 0);
  function score(g, i) {
    const t = g.sites[i]; if (!t) return null;
    const base = t.fish.reduce((a, f) => a + SIZE[fish(f).size].pop, 0), parts = [];
    if (new Set(t.fish.filter((f) => fish(f).home === t.k)).size >= 2) parts.push({ why: "mix", v: MIX });
    for (const j of next(g, i)) parts.push(g.sites[j].k === t.k ? { why: "same", v: SAME } : { why: "diff", v: DIFF });
    return { base, parts, pop: Math.round(base * (1 + parts.reduce((a, p) => a + p.v, 0))) };
  }
  const pops = (g) => g.sites.map((_, i) => score(g, i)?.pop || 0);
  const guest = (g, day = g.day) => GUESTS[day <= 2 ? 0 : Math.floor(rand(g.seed * 31 + day * 7) * GUESTS.length)];
  const starHit = (g) => { const t = g.sites[g.star]; return !!t && t.fish.length > 0 && guest(g).ok(t); };
  const recorded = (g) => g.n > 0 || g.none;
  function income(g) { const p = pops(g), sum = p.reduce((a, b) => a + b, 0), extra = starHit(g) ? p[g.star] : 0; return { sum, extra, total: sum + extra }; }
  /** 還沒收的門票，合計。 */
  const due = (g) => g.sites.reduce((a, t) => a + (t ? t.due : 0), 0);
  function collect(g) { const each = g.sites.map((t) => (t ? t.due : 0)), sum = due(g); g.sites.forEach((t) => { if (t) t.due = 0; }); g.tix += sum; g.got = sum; g.days = 0; return { each, sum }; }
  /** 換日。那天有記帳，每缸把當天的門票留著等人來收；沒記就沒有，已有的不動。 */
  function nextDay(g) {
    if (recorded(g)) { const p = pops(g), hit = starHit(g); g.sites.forEach((t, i) => { if (t) t.due += p[i] * (hit && i === g.star ? 2 : 1); }); g.days++; }
    g.yest = recorded(g); g.got = 0; g.day++; g.n = 0; g.none = false;
  }
  root.Rules = { KINDS, FISH, SIZE, HALLS, SITES, CAP, TANK_MAT, upOf, SHIP, GUESTS, RECONCILE, NO_SPEND, rand, fish, kind, newGame, dateOf, weekOf, nextGain, record, noSpend, canCheck, check,
    plan, total, build, upgrade, canOpen, openHall, addFish, takeFish, addShip, move, hallOf, used, room, near, score, pops, guest, starHit, recorded, income, due, collect, nextDay };
})(typeof window === "undefined" ? globalThis : window);
