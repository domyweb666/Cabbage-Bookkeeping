// 幾種玩法各跑很多個月，看三種喊價守住的機會。node sim.js
const R = require("./rules.js");
const ways = {
  "全部都買": () => true,
  "亂選": () => Math.random() < 0.5,
  "能忍就忍": () => false,
  "便宜才買": (g, e) => e.amount <= R.tankOf(g.tank).usual * 0.1,
  "看剩多少": (g, e) => { const left = (g.cap - g.spent) / (8 - e.day); return e.amount <= left * 0.6 || g.patience === 1 && e.amount < left; },
};
const N = 3000;
for (const [name, buys] of Object.entries(ways)) for (const adapt of [false, true]) {
  const out = [0, 1, 2].map((call) => {
    let win = 0, burst = 0, picks = 0;
    for (let i = 0; i < N; i++) {
      const g = R.newGame(i * 7919 + 1); R.bid(g, R.TANKS[i % 4].id, call); R.run(g);
      while (g.stage !== "count") {
        if (g.stage === "recall") { // 會改喊的人：照目前速度推，選守得住的最大那條
          let c = g.call; if (adapt) { const guess = g.spent * 7 / 3.2; c = guess <= g.caps[2] ? 2 : guess <= g.caps[1] ? 1 : 0; } R.recall(g, c);
        } else { picks++; R.choose(g, buys(g, R.now(g))); }
      }
      burst += g.rows.filter((r) => r.how === "burst").length; if (R.count(g).win) win++;
    }
    return `${R.CALLS[call].name} ${Math.round(win / N * 100)}%（失手 ${(burst / N).toFixed(1)} 次、選 ${(picks / N).toFixed(1)} 次）`;
  });
  console.log(name, adapt ? "會改喊" : "不改喊", "|", out.join(" | "));
}
for (const t of R.TANKS) { let w = 0; for (let i = 0; i < N; i++) { const g = R.newGame(i + 1); R.bid(g, t.id, 2); R.run(g); while (g.stage !== "count") g.stage === "recall" ? R.recall(g, 2) : R.choose(g, ways["看剩多少"](g, R.now(g))); if (R.count(g).win) w++; } console.log(t.name, "大魚影，看剩多少：", Math.round(w / N * 100) + "%"); }
