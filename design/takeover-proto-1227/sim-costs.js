// node sim-costs.js：加了開銷和設施之後，開到第 5 館要幾天，跟沒有開銷的時候比。
// 用 index.html 裡同一份規則，把後三館（app 才有）的價錢接上去。
// 三種跑法：改之前（沒開銷、沒設施）、有開銷不升設施、有開銷也升設施。
// 兩種買魚的習慣：只買小魚（試玩版代管的做法）、買得起就買大的。
const fs = require('fs');
const path = require('path');

const html = fs.readFileSync(path.join(__dirname, 'index.html'), 'utf8');
const found = html.match(/<script id="rules">([\s\S]*?)<\/script>/);
if (!found) throw new Error('找不到規則那一塊');
const load = () => new Function(found[1] + '\nreturn Rules;')();

const MAX_DAYS = 2500;
// 試別的數字：node sim-costs.js '{"powerHallTenths":[2,10,20,30,40]}'，會蓋掉 index.html 裡 P 的同名欄位。
const OVERRIDE = process.argv[2] || '{}';

// 後三館照 app 的 MuseumParams：洄游館、夜行館、深海館。
function extend(R) {
  const P = R.P;
  P.nextHalls.push([4, 1000], [5, 4000], [5, 9000]);
  P.repairTickets.push(300, 1000, 2500);
  P.upgradeTickets[0].push(400, 1000, 2000);
  P.upgradeTickets[1].push(1500, 3500, 6000);
}

// 買魚：買得起就買放得下的最大那一種，兩種喜歡這裡的輪流買。
function buyBig(R, s) {
  for (let i = 0; i < s.sites.length; i++) {
    const t = s.sites[i];
    if (!t) continue;
    const room = R.room(t);
    for (const size of [3, 2, 1]) {
      if (room < size || s.tickets < R.P.fishPrice[size]) continue;
      const liked = R.FISH.filter((f) => f.home === t.kind && f.size === size);
      const pick = liked.find((f) => t.fish.indexOf(f.id) < 0) || liked[0];
      if (R.buyFish(s, i, pick.id)) return true;
    }
  }
  return false;
}

function run({ persona, costs, facilities, big }) {
  const R = load();
  extend(R);
  const P = R.P;
  Object.assign(P, JSON.parse(OVERRIDE));
  if (!costs) P.costFromTanks = Infinity;
  if (!facilities) R.FACILITIES.forEach((id) => { P.facility[id].price = []; });
  const s = R.newState();
  const hallDay = {};
  // 每一段（開了幾館）的毛收入和開銷加總，算開銷吃掉幾成。
  const stage = {};
  for (let d = 1; d <= MAX_DAYS && s.halls < 5; d++) {
    R.recordAs(s, persona);
    for (let guard = 0; guard < 2000; guard++) {
      if (big && buyBig(R, s)) continue;
      if (!R.autoStep(s)) break;
    }
    if (!hallDay[s.halls]) hallDay[s.halls] = d;
    if (R.isRecorded(s)) {
      const b = R.bill(s);
      const st = stage[s.halls] || (stage[s.halls] = { gross: 0, cost: 0, cost0: 0, cost3: 0, feed: 0 });
      st.gross += b.gross; st.cost += b.feed + b.power; st.feed += b.feed;
      st.cost0 += b.feed + Math.min(b.gross - b.feed, R.powerCost(s, 0));
      st.cost3 += b.feed + Math.min(b.gross - b.feed, R.powerCost(s, 3));
    }
    R.nextDay(s);
  }
  return { hallDay, stage, s };
}

const pct = (a, b) => (b ? Math.round(a / b * 100) + '%' : '-');
for (const big of [false, true]) {
  for (const persona of ['food', 'mixed']) {
    console.log(`\n== ${persona === 'food' ? '幾乎都花吃喝' : '各類都花'}，${big ? '買得起就買大魚' : '只買小魚'} ==`);
    const before = run({ persona, costs: false, facilities: false, big });
    const plain = run({ persona, costs: true, facilities: false, big });
    const full = run({ persona, costs: true, facilities: true, big });
    console.log('開到第幾館｜改之前｜有開銷不升設施（慢多少）｜有開銷也升設施（慢多少）｜那之前開銷占門票：沒過濾機房／滿級／實際');
    for (const h of [2, 3, 4, 5]) {
      const a = before.hallDay[h], b = plain.hallDay[h], c = full.hallDay[h];
      const st = plain.stage[h - 1] || {}, sf = full.stage[h - 1] || {};
      console.log(`第 ${h} 館｜${a || '-'} 天｜${b || '-'} 天（${a && b ? pct(b - a, a) : '-'}）｜${c || '-'} 天（${a && c ? pct(c - a, a) : '-'}）`
        + `｜${pct(st.cost0, st.gross)}／${pct(st.cost3, st.gross)}／${pct(sf.cost, sf.gross)}，飼料 ${pct(st.feed, st.gross)}`);
    }
    console.log('升設施那一輪開到第 5 館時：售票亭 ' + full.s.booth + ' 級、過濾機房 ' + full.s.filter + ' 級');
  }
}
