// 2026-12-27 起不再用：規則改成「接手水族館」，比對改由 design/takeover-proto-1227/golden.js 產生。
// 這支和 museum-app/rules.js 是舊規則（鄰缸加減、材料開館），留著對照，不要再跑，會蓋掉新的測試資料。
// node golden.js：用 app 草稿的 rules.js 跑固定劇本，把每一步的結果寫進 Swift 的 MuseumGoldenTests.swift。
// Swift 那邊逐步比對，兩邊的規則才不會各走各的。改了 rules.js 的數字，先改 Swift，再重跑這支。
const fs = require("fs"), path = require("path"), A = require("assert");
require("../museum-app/rules.js");
const R = globalThis.Rules, K = R.KINDS.map((k) => k.id);
const OUT = path.join(__dirname, "../../../ios/Packages/FinanceCore/Tests/FinanceCoreTests/MuseumGoldenTests.swift");

// 一步之後的樣子。Swift 的 snapshot 要排成一模一樣的字。
const site = (t, pop) => !t ? "-" : `${t.k}${t.hall}${t.lv}${t.ship ? "*" : ""}:${t.fish.join("+")}=${pop}/${t.due}`;
function shot(g) {
  const p = R.pops(g);
  return `m${K.map((k) => g.mats[k]).join(",")} f${g.free} t${g.tix} h${g.halls} s${g.star} [${g.store.join("+")}] ${g.sites.map((t, i) => site(t, p[i])).join(" ")}`;
}
const bit = (x) => (x ? 1 : 0);
const OPS = {
  rec: (g, k) => R.record(g, { k, amt: 100 }).n,
  none: (g) => R.noSpend(g),
  check: (g) => R.check(g),
  build: (g, i, k) => bit(R.build(g, +i, k)),
  up: (g, i) => bit(R.upgrade(g, +i)),
  open: (g) => bit(R.openHall(g)),
  fish: (g, i, id) => bit(R.addFish(g, +i, id)),
  take: (g, i, n) => bit(g.sites[i] && R.takeFish(g, +i, +n)),
  ship: (g, i) => bit(R.addShip(g, +i)),
  move: (g, a, b) => { R.move(g, +a, +b); return 1; },
  star: (g, i) => { if (!g.sites[i]) return 0; g.star = +i; return 1; },
  collect: (g) => R.collect(g).sum,
  // 下面兩個只有測試用：直接塞材料、門票。
  give: (g, free, tix) => { g.free += +free; g.tix += +tix; return 1; },
  mats: (g, ...n) => { K.forEach((k, i) => { g.mats[k] = +n[i]; }); g.free = 0; return 1; },
};
function play(steps, seed = 7) {
  const g = R.newGame(seed), out = [];
  for (const s of steps) {
    let [op, ...a] = (typeof s === "function" ? s(g) : s).split(" "), n;
    if (op === "next") { a = [R.guest(g).id]; const was = R.due(g); R.nextDay(g); n = R.due(g) - was; }
    else n = OPS[op](g, ...a);
    out.push(`${[op, ...a].join(" ")} > ${n} | ${shot(g)}`);
  }
  return out;
}

// ---- 劇本
const day = (...recs) => [...recs.map((k) => "rec " + k), "next"];
const SCRIPTS = {
  "拿材料和排缸": [
    "none", "rec food", "next", "next", "rec food", "rec ride", "rec any", "rec shop", "none", "check", "check", "next",
    "build 1 food", "build 1 ride", "build 0 ride", "build 6 ride", "give 20 200", "build 1 food", "build 2 fun", "fish 1 V01", "fish 1 D01",
    "fish 1 D01", "fish 1 D02", "fish 2 D11", "fish 2 V02", "fish 2 V02", "move 1 2", "move 0 4", "move 4 5", "move 3 3",
    ...day("fun"), "collect", "collect", "take 5 0", "take 5 5", "fish 5 D02", "next", "collect",
  ],
  "2 換 1 和付不起": [
    "give 0 500", "mats 5 0 0 0", "build 1 food", "mats 6 0 0 0", "build 1 food", "mats 11 0 0 0", "build 2 ride", "mats 12 0 0 0", "build 2 ride",
    "mats 3 2 5 5", "build 3 ride", "give 1 0", "build 3 ride", "mats 4 4 4 0", "build 4 shop", "mats 1 9 9 9", "give 2 0", "build 4 food",
    "mats 2 3 9 1", "up 0", "mats 9 9 9 9", "give 3 -400", "up 0", "ship 0", "ship 0", "ship 5", "mats 5 5 5 4", "give 0 500", "open", "give 1 0", "open", "open",
    "build 6 shop", "mats 8 8 8 8", "build 6 shop", "fish 6 D07", "fish 6 F03", "fish 6 F02",
  ],
  "升級看蓋在第幾館": [
    "give 400 9000", "open", "build 6 ride", "up 6", "move 6 1", "up 1", "up 1", "move 0 11", "up 11", "up 11", "up 11", "up 3",
    "open", "build 12 fun", "move 12 2", "up 2", "up 2", "build 12 shop", "up 12", "fish 1 V03", "fish 1 D12", "fish 1 D10", "fish 1 D05", "fish 1 D05", "fish 1 D01",
    "take 1 0", "fish 2 V03", "take 2 0", "fish 12 V03", "star 1", "move 1 17", "rec any", "next", "collect",
  ],
  "招牌對上三種客人": [
    "give 60 2000", "build 1 fun", "build 2 food", "fish 1 D11", "fish 2 D01", "ship 2", "star 1", "star 5",
    ...day("food"), ...day("food"), ...day("ride"), ...day("fun"), "star 2", ...day("shop"), ...day("any"), ...day("food"), ...day("food"), "next",
    "check", "none", "next", "collect", "up 0", "fish 0 V01", "star 0", ...day("food"), ...day("food"), ...day("food"), ...day("food"),
    "star 1", "move 1 0", ...day("food"), ...day("food"), ...day("food"), ...day("food"), "check", "collect",
  ],
};
// 開滿五個館，每一館各蓋、各升一次。
SCRIPTS["開到第五館"] = ["give 600 60000", "ship 0"].concat(...[0, 1, 2, 3, 4].map((h) => [
  ...(h ? ["open"] : []), `build ${h * 6 + 1} ${K[(h + 1) % 4]}`, `build ${h * 6 + 2} ${K[(h + 1) % 4]}`, `build ${h * 6 + 5} ${K[(h + 3) % 4]}`,
  `up ${h * 6 + 1}`, `up ${h * 6 + 1}`, `up ${h * 6 + 1}`, `fish ${h * 6 + 1} ${R.FISH[(h * 5) % 16].id}`, `fish ${h * 6 + 5} ${R.FISH[(h * 7 + 3) % 16].id}`,
])).concat(["open", "rec shop", "next", "collect"]);
// 亂按：固定種子，按得成按不成都比。
SCRIPTS["亂按"] = Array.from({ length: 260 }, (_, n) => (g) => {
  const r = (k, m) => Math.floor(R.rand(n * 16 + k) * m), i = r(1, g.sites.length), j = r(2, g.sites.length), k = K[r(3, 4)], f = R.FISH[r(4, 16)].id, x = R.rand(n * 16);
  if (n % 40 === 0) return `give ${r(5, 30)} ${r(6, 2500)}`;
  if (x < .18) return `rec ${[...K, "any"][r(3, 5)]}`; if (x < .3) return "next"; if (x < .34) return "collect"; if (x < .37) return "check"; if (x < .39) return "none";
  if (x < .53) return `build ${i} ${k}`; if (x < .75) return `fish ${i} ${f}`; if (x < .82) return `up ${i}`; if (x < .87) return `move ${i} ${j}`;
  if (x < .91) return `star ${i}`; if (x < .94) return `take ${i} ${r(5, 3)}`; if (x < .97) return `ship ${i}`; return "open";
});

// ---- 四種人各玩 365 天。客人照 Swift 的算法（日期字串做 FNV-1a），其他全部走 rules.js。
function fnv(text) { let h = 0xcbf29ce484222325n; for (const b of Buffer.from(text)) h = ((h ^ BigInt(b)) * 0x100000001b3n) & 0xffffffffffffffffn; return h; }
const dayText = (d) => new Date(Date.UTC(2026, 11, 22 + d)).toISOString().slice(0, 10);
const guestOn = (d) => d <= 2 ? 0 : Number(fnv(dayText(d)) % 3n);
function rng(a) { return () => { a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
const PEOPLE = [["週二天", 2 / 7, 0.2, true], ["週五天", 5 / 7, 0.6, true], ["每天", 1, 1, true], ["週五天隨便擺", 5 / 7, 0.6, false]];
const MIX = [0.52, 0.67, 0.77, 0.85];
function step(g, smart) { // 做一件事，沒事可做回 false
  const n = g.sites.length, empty = g.sites.indexOf(null), prev = empty % 6 ? g.sites[empty - 1]?.k : null;
  if (empty >= 0) {
    let k = null; for (const x of K) if (!(smart && x === prev) && (k === null || g.mats[x] > g.mats[k])) k = x;
    if (R.build(g, empty, k)) return true;
  } else if (R.openHall(g)) return true;
  for (let i = 0; i < n; i++) {
    const t = g.sites[i], room = t ? R.room(t) : 0; if (!room) continue; let best = null, twin = null;
    for (const f of R.FISH) {
      if (f.size > room || R.SIZE[f.size].cost > g.tix || (smart && f.home !== t.k)) continue;
      if (smart && t.fish.includes(f.id)) { if (!twin || f.size > twin.size) twin = f; } else if (!best || f.size > best.size) best = f;
    }
    best = best || twin;
    if (best && R.addFish(g, i, best.id)) return true;
  }
  if (smart && g.tix >= 60 && g.sites[2]?.fish.length && !g.sites[2].ship && !g.sites.some((t) => t?.ship) && R.addShip(g, 2)) return true;
  const daily = R.pops(g).reduce((a, b) => a + b, 0), keep = empty >= 0 ? 12 : R.HALLS[g.halls]?.mat || 0, full = empty < 0 && g.halls === 5;
  let pick = -1, price = null;
  for (let i = 0; i < n; i++) { const u = R.upOf(g, i); if (u && (!price || u.tix < price.tix) && (full || (u.tix <= 3 * daily && R.total(g) - u.mat >= keep))) { pick = i; price = u; } }
  return pick >= 0 && R.upgrade(g, pick);
}
function live(seed, [, rate, rec, smart]) {
  const g = R.newGame(1), r = rng(seed), open = [], left = []; let done = 0, pop90 = 0;
  for (let d = 1; d <= 365; d++) {
    if (r() < rate) {
      R.collect(g);
      if (r() < 0.1) R.noSpend(g);
      else for (let n = 1 + Math.floor(r() * 4); n > 0; n--) { const x = r(); R.record(g, { k: K[MIX.findIndex((m) => x < m)] || "any", amt: 100 }); }
      if (d % 7 === 5 && r() < rec) R.check(g);
      const was = g.halls; for (let go = 0; go < 8 && step(g, smart); go++); for (let h = was; h < g.halls; h++) open.push(d);
      if (smart) { const p = R.pops(g); let best = -1; g.sites.forEach((t, i) => { if (t && t.fish.length && R.GUESTS[guestOn(d)].ok(t) && (best < 0 || p[i] > p[best])) best = i; }); if (best >= 0) g.star = best; }
    }
    if (!done && g.halls === 5 && g.sites.every((t) => t && t.lv === 2)) done = d;
    if (d === 90) pop90 = R.pops(g).reduce((a, b) => a + b, 0);
    if ([90, 180, 365].includes(d)) left.push(R.total(g));
    // rules.js 的換日用它自己抽的客人，先把招牌移開，再照 Swift 的客人補上多的那一倍。
    const t = g.sites[g.star], extra = R.recorded(g) && t && t.fish.length && R.GUESTS[guestOn(d)].ok(t) ? R.pops(g)[g.star] : 0, star = g.star;
    g.star = -1; R.nextDay(g); g.star = star; t.due += extra;
  }
  return { line: `${seed} 開館${open.join(",")} 滿級${done} 剩${left.join(",")} 人氣${pop90},${R.pops(g).reduce((a, b) => a + b, 0)} 門票${g.tix}`, open, done, left };
}

const golden = Object.entries(SCRIPTS).map(([name, steps]) => [`# ${name}`, ...play(steps)].join("\n")).join("\n");
const SEEDS = 2, sims = PEOPLE.map((p) => Array.from({ length: SEEDS }, (_, s) => live(s + 1, p)));
const sim = PEOPLE.map((p, i) => [`# ${p[0]}`, ...sims[i].map((x) => x.line)].join("\n")).join("\n");
if (process.argv.includes("--print")) { console.log(sim); PEOPLE.forEach((p) => { const a = Array.from({ length: 101 }, (_, s) => live(s + 1, p)), mm = (f) => { const v = a.map(f).map((x) => x || 999).sort((x, y) => x - y); return `${v[0]}/${v[50]}/${v[100]}`; };
  console.log(p[0], "第2~5館", [0, 1, 2, 3].map((h) => mm((x) => x.open[h])).join("  "), "滿級", mm((x) => x.done), "剩", [0, 1, 2].map((h) => mm((x) => x.left[h])).join("  ")); });
  const c = [0, 0, 0]; let same = 0, long = 0; for (let d = 3; d <= 367; d++) { c[guestOn(d)]++; same = guestOn(d) === guestOn(d - 1) ? same + 1 : 1; long = Math.max(long, same); } console.log("客人", c, "最長連續", long); }
else {
  const put = (text, mark, body) => { const re = new RegExp(`(// ${mark}-BEGIN[^\\n]*\\n)[\\s\\S]*?(// ${mark}-END)`); A(re.test(text), mark); return text.replace(re, (_, a, b) => a + body + b); };
  let text = fs.readFileSync(OUT, "utf8");
  text = put(text, "GOLDEN", `private let goldenSteps = """\n${golden}\n"""\n`);
  text = put(text, "SIM", `let museumGoldenSims = """\n${sim}\n"""\n`);
  fs.writeFileSync(OUT, text); console.log("寫好", OUT, golden.split("\n").length, "行");
}
