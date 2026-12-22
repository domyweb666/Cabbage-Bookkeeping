// 三種人各玩兩個月，看有沒有哪一晚沒魚來、多久來一種新的。node sim.js
const R = require("./rules.js");
const people = {
  "全部都花": () => true,
  "一般（花七成）": (o, n) => (o.i * 7 + n * 3) % 10 < 7,
  "很省（花四成）": (o, n) => (o.i * 7 + n * 3) % 10 < 4,
  "都沒花": () => false,
};
for (const smart of [false, true]) for (const [name, buys] of Object.entries(people)) {
  const g = R.newGame(); let empty = 0; const marks = []; let clues = 0;
  for (let m = 0; m < 2; m++) {
    while (g.stage !== "end") {
      R.offers(g).forEach((o) => buys(o, g.day) && R.spend(g, o.i));
      R.check(g);
      if (smart) { // 會想的人：買得起就買造景，放在有新魚會來的缸
        for (const d of R.DECOR) if (!(d.id in g.decor) && g.pearls >= d.cost) R.place(g, d.id, (R.FISH.find((f) => f.decor === d.id && f.tank) || { tank: "food" }).tank);
        const t = R.TANKS.find((t) => { const f = R.whoComes(g, t.id); return f && !g.seen[f.id]; });
        if (t) g.bait = t.id;
      }
      R.sleep(g); const r = R.reveal(g);
      if (!r.id) empty++; if (r.hint) clues++;
    }
    const left = R.TANKS.map((t) => R.water(g, t.id) + "%").join(" ");
    marks.push(`第${m + 1}月見過${Object.keys(g.seen).length}種 住下${Object.values(g.seen).filter((s) => s.times >= R.HOME_AT).length} 剩水 ${left}`);
    R.nextMonth(g);
  }
  const news = g.log.map((l, i) => l.isNew ? i + 1 : 0).filter(Boolean);
  console.log(smart ? "會想" : "全自動", name, "| 空的晚上", empty, "|", marks.join(" | "), "| 新魚出現在第", news.join(","), "晚 | 提示", clues);
}
