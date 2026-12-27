// 用 index.html 裡同一份規則，模擬兩種人各玩 6 週。
// 跑法：node sim.js
// 每天：照那種人的花法記帳 → 照固定順序花（還款 > 修缸 > 買魚 > 開館 > 換材料 > 加大 > 裝修）→ 過一天。
const fs = require('fs');
const path = require('path');

const html = fs.readFileSync(path.join(__dirname, 'index.html'), 'utf8');
const m = html.match(/<script id="rules">([\s\S]*?)<\/script>/);
if (!m) throw new Error('找不到規則那一塊');
const Rules = new Function(m[1] + '\nreturn Rules;')();

const WEEKS = +(process.argv[2] || 6);

function run(persona) {
  const s = Rules.newState();
  const rows = [];
  const first = {};
  let prevStar = 1;
  for (let d = 1; d <= WEEKS * 7; d++) {
    Rules.recordAs(s, persona);
    const tanksBefore = Rules.tanks(s).length;
    const hallsBefore = s.halls;
    Rules.autoManage(s);
    if (tanksBefore < 2 && Rules.tanks(s).length >= 2) first.tank2 = d;
    if (hallsBefore < 2 && s.halls >= 2) first.hall2 = d;
    const st = Rules.star(s);
    if (st > prevStar) { for (let k = prevStar + 1; k <= st; k++) first['star' + k] = d; prevStar = st; }
    if (s.paid >= 3 && !first.half) first.half = d;
    Rules.nextDay(s);
    if (d % 7 === 0) {
      const pop = Rules.popularity(s);
      rows.push({
        週: d / 7, 修好的缸: Rules.tanks(s).length, 人氣: pop.total, 稱號加成: pop.spec.pct + '%',
        還款: s.paid + '/' + Rules.P.debt.length, 星: Rules.star(s), 館: s.halls, 累計門票: s.earned, 手上門票: s.tickets
      });
    }
  }
  return { s, rows, first, pop: Rules.popularity(s).total };
}

const wk = (d) => (d ? '第 ' + Math.ceil(d / 7) + ' 週（第 ' + d + ' 天）' : '6 週內沒到');
const out = {};
for (const p of ['food', 'mixed']) {
  const r = run(p);
  out[p] = r;
  console.log('\n== ' + (p === 'food' ? '幾乎都花吃喝' : '各類都花') + ' ==');
  console.table(r.rows);
  console.log('修好第二缸：' + wk(r.first.tank2));
  console.log('還掉一半（3 期）：' + wk(r.first.half));
  console.log('2 星：' + wk(r.first.star2) + '　3 星：' + wk(r.first.star3) + '　4 星：' + wk(r.first.star4));
  console.log('開珊瑚館：' + wk(r.first.hall2));
  const kinds = {};
  Rules.tanks(r.s).forEach((t) => { kinds[Rules.N.tank[t.kind]] = (kinds[Rules.N.tank[t.kind]] || 0) + 1; });
  console.log('缸的種類：' + JSON.stringify(kinds));
}

const gap = (a, b) => (Math.abs(a - b) / Math.max(a, b) * 100).toFixed(1) + '%';
const f = out.food, x = out.mixed;
console.log('\n== 兩種人差多少（第 ' + WEEKS + ' 週結束）==');
console.log('累計門票：' + f.s.earned + ' 對 ' + x.s.earned + '，差 ' + gap(f.s.earned, x.s.earned));
console.log('人氣：' + f.pop + ' 對 ' + x.pop + '，差 ' + gap(f.pop, x.pop));
console.log('修好的缸：' + Rules.tanks(f.s).length + ' 對 ' + Rules.tanks(x.s).length);
console.log('還款：' + f.s.paid + ' 對 ' + x.s.paid + '　星：' + Rules.star(f.s) + ' 對 ' + Rules.star(x.s));
console.log('開珊瑚館：第 ' + (f.first.hall2 || '-') + ' 天 對 第 ' + (x.first.hall2 || '-') + ' 天');
