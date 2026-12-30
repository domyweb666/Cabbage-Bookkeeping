// node sim-costs.js：加了開銷、設施、空地上的店之後，開到第 5 館要幾天，跟沒有開銷的時候比。
// 用 index.html 裡同一份規則，把後三館（app 才有）的價錢接上去。
// 第一張表（三種情況）：改之前（沒開銷、沒設施）、第一段（開銷＋售票亭、過濾機房）、第一加第二段（再加空地）。
// 第二張表（配法）：五塊空地怎麼配，換不同記帳習慣的人來跑，看哪一種配法最快。
// 第三張表（員工）：同一種空地配法，不請人、各種請法、四位全請全培訓，開到第 5 館各要幾天。
// 客人照日子輪（校外教學、攝影社、約會的人），招牌缸每天換成對得上、人氣最高的那一缸；試玩版沒有沉船，約會的人對不上。
// 模擬裡的人每天都會自己收門票、自己補貨，所以售票員代收、採購員補貨在這裡看不出好處，只看得到薪水。
// node sim-costs.js stage1 會多印第一段原本那張表（有開銷不升設施、開銷占門票幾成）。
// node sim-costs.js staff 只印員工那張表。
const fs = require('fs');
const path = require('path');

const html = fs.readFileSync(path.join(__dirname, 'index.html'), 'utf8');
const found = html.match(/<script id="rules">([\s\S]*?)<\/script>/);
if (!found) throw new Error('找不到規則那一塊');
const load = () => new Function(found[1] + '\nreturn Rules;')();

const MAX_DAYS = 2500;
// 開了第 5 館以後再跑幾天，看五塊空地都有東西時店占幾成。
const AFTER_DAYS = 60;
// 試別的數字：node sim-costs.js '{"powerHallTenths":[2,10,20,30,40],"lot":{"boost":[5,10,15]},"staff":{"fromHalls":3}}'
// 會蓋掉 index.html 裡 P 的同名欄位，lot、staff 裡面的只蓋有寫的那幾欄。
const ARGS = process.argv.slice(2);
const OVERRIDE = JSON.parse(ARGS.find((a) => a.startsWith('{')) || '{}');

// 後三館照 app 的 MuseumParams：洄游館、夜行館、深海館。
function extend(R) {
  const P = R.P;
  P.nextHalls.push([4, 1000], [5, 4000], [5, 9000]);
  P.repairTickets.push(300, 1000, 2500);
  P.upgradeTickets[0].push(400, 1000, 2000);
  P.upgradeTickets[1].push(1500, 3500, 6000);
  // 試玩版只有兩種人，這裡多三種：幾乎都花購物、很少記、每天記滿三筆還對帳。
  R.PERSONAS.shop = [['shop', 'shop', 'shop'], ['shop', 'shop'], ['shop', 'shop', 'food'], ['shop', 'shop', 'ride'],
    ['shop', 'shop', 'shop'], ['shop', 'shop'], []];
  R.PERSONAS.light = [['food'], [], ['shop', 'food'], [], ['ride'], [], []];
  R.PERSONAS.keen = [['food', 'shop', 'fun'], ['shop', 'food', 'ride'], ['food', 'fun', 'shop'], ['food', 'shop', 'other'],
    ['ride', 'food', 'shop'], ['shop', 'food', 'fun'], ['food', 'shop', 'other']];
}
const NAMES = { food: '幾乎都花吃喝', mixed: '各類都花', shop: '幾乎都花購物', light: '一週只記三天', keen: '每天記滿還對帳' };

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

// 招牌缸換成今天的客人想看、人氣最高的那一缸；沒有對得上的就不動。
function pickStar(R, s, guest) {
  let best = -1, most = 0;
  s.sites.forEach((t, i) => { if (t && R.wants(guest, t) && R.tankScore(t).pop > most) { best = i; most = R.tankScore(t).pop; } });
  if (best >= 0) s.star = best;
}

// lots：五塊空地的配法（g 紀念品店、s 小吃部、l 休息區，例如 'sglsg'），不給就是不管空地。
// staff：每種員工最高請到幾級，例如 { clerk: 3, keeper: 2 }，不給就是不請人。guests：有沒有客人（招牌缸對上會多賣）。
function run({ persona, costs, facilities, big, lots, top, staff, guests }) {
  const R = load();
  extend(R);
  const P = R.P;
  for (const key of Object.keys(OVERRIDE)) {
    if (key === 'lot' || key === 'staff') Object.assign(P[key], OVERRIDE[key]); else P[key] = OVERRIDE[key];
  }
  if (!costs) P.costFromTanks = Infinity;
  if (!facilities) R.FACILITIES.forEach((id) => { P.facility[id].price = []; });
  R.AUTO.lots = lots ? lots.split('').map((c) => ({ g: 'gift', s: 'snack', l: 'lounge' }[c])) : null;
  R.AUTO.top = top || 3;
  R.AUTO.staff = staff || null;
  const s = R.newState();
  const hallDay = {};
  // 每一段（開了幾館）的毛收入、店賣的、開銷加總。
  const stage = {};
  let done = 0;
  for (let d = 1; d <= MAX_DAYS && done < AFTER_DAYS; d++) {
    R.recordAs(s, persona);
    // 每天記滿還對帳的人：每週多 5 份自選（對帳），每 30 天多 10 份（月結）。
    if (persona === 'keen') { if (d % 7 === 0) s.free += 5; if (d % 30 === 0) s.free += 10; }
    for (let guard = 0; guard < 2000; guard++) {
      if (big && buyBig(R, s)) continue;
      if (!R.autoStep(s)) break;
    }
    if (!hallDay[s.halls]) hallDay[s.halls] = d;
    const guest = guests ? R.guestOn(s) : undefined;
    if (guest) pickStar(R, s, guest);
    if (R.isRecorded(s)) {
      const b = R.bill(s, guest);
      const st = stage[s.halls] || (stage[s.halls] = { gross: 0, shop: 0, cost: 0, cost0: 0, cost3: 0, feed: 0, open: 0, empty: 0, salary: 0, days: 0 });
      st.gross += b.gross; st.shop += b.shop; st.cost += b.feed + b.power; st.feed += b.feed; st.salary += b.salary; st.days++;
      st.cost0 += b.feed + Math.min(b.gross - b.feed, R.powerCost(s, 0));
      st.cost3 += b.feed + Math.min(b.gross - b.feed, R.powerCost(s, 3));
      for (let h = 0; h < s.halls; h++) {
        const l = R.lotAt(s, h);
        if (l && R.isShop(l.kind)) { st.open++; if (l.stock <= 0) st.empty++; }
      }
    }
    R.nextDay(s, guest);
    if (s.halls >= 5) done++;
  }
  return { hallDay, stage, s };
}

const pct = (a, b) => (b ? Math.round(a / b * 100) + '%' : '-');
const slower = (a, b) => (a && b ? (b >= a ? '+' : '') + Math.round((b - a) / a * 100) + '%' : '-');
const BUY = [[false, '只買小魚'], [true, '買得起就買大魚']];

if (ARGS.includes('stage1')) {
  for (const [big, label] of BUY) {
    for (const persona of ['food', 'mixed']) {
      console.log(`\n== ${NAMES[persona]}，${label} ==`);
      const before = run({ persona, costs: false, facilities: false, big });
      const plain = run({ persona, costs: true, facilities: false, big });
      const full = run({ persona, costs: true, facilities: true, big });
      console.log('開到第幾館｜改之前｜有開銷不升設施（慢多少）｜有開銷也升設施（慢多少）｜那之前開銷占門票：沒過濾機房／滿級／實際');
      for (const h of [2, 3, 4, 5]) {
        const a = before.hallDay[h], b = plain.hallDay[h], c = full.hallDay[h];
        const st = plain.stage[h - 1] || {}, sf = full.stage[h - 1] || {};
        console.log(`第 ${h} 館｜${a || '-'} 天｜${b || '-'} 天（${slower(a, b)}）｜${c || '-'} 天（${slower(a, c)}）`
          + `｜${pct(st.cost0, st.gross)}／${pct(st.cost3, st.gross)}／${pct(sf.cost, sf.gross)}，飼料 ${pct(st.feed, st.gross)}`);
      }
      console.log('升設施那一輪開到第 5 館時：售票亭 ' + full.s.booth + ' 級、過濾機房 ' + full.s.filter + ' 級');
    }
  }
}

// 五塊空地的配法。第一個字是第 1 館的空地。
const PLANS = ['sglsg', 'sssss', 'ggggg', 'lllll', 'slsls', 'glglg', 'sllll', 'gllll', 'sglll', 'gslll', 'ssgll', 'ggsll', 'sgsgl', 'gsgsg'];
const days = (r) => [2, 3, 4, 5].map((h) => r.hallDay[h] || '-').join('／');
const fifth = (r) => r.hallDay[5] || 9999;
// 同一種配法，店和休息區最高升到 1、2、3 級各跑一次，拿最快的。代管看到買得起就升，不一定划算。
function tryPlan(persona, big, lots, guests) {
  let best = null;
  for (const top of [1, 2, 3]) {
    const r = run({ persona, costs: true, facilities: true, big, lots, top, guests });
    if (!best || fifth(r) < fifth(best.r)) best = { lots, top, r };
  }
  return best;
}

// ---- 員工
// 請法：每種員工最高請到幾級。字是 c 售票員、k 飼育員、g 導覽員、b 採購員，後面的數字是幾級。
const CREWS = ['c1', 'c2', 'c3', 'k3', 'g3', 'b3', 'c2k2', 'c3k3', 'c3g3', 'c2g2', 'k3g3', 'c3k3g3', 'c3k3g3b3'];
const ALL = 'c3k3g3b3';
function crewOf(code) {
  const out = {}, name = { c: 'clerk', k: 'keeper', g: 'guide', b: 'buyer' };
  (code.match(/[ckgb]\d/g) || []).forEach((x) => { out[name[x[0]]] = +x[1]; });
  return out;
}
function staffTable() {
  console.log('\n######## 員工：開到第 2／3／4／5 館的天數（有客人，招牌缸每天挑對得上的）########');
  console.log('請法的字：c 售票員、k 飼育員、g 導覽員、b 採購員，數字是最高培訓到幾級');
  for (const [big, label] of BUY) {
    for (const persona of ['food', 'mixed', 'shop', 'keen', 'light']) {
      const plan = PLANS.map((lots) => tryPlan(persona, big, lots, true)).sort((a, b) => fifth(a.r) - fifth(b.r))[0];
      const base = plan.r;
      const rows = CREWS.map((code) => ({ code, r: run({ persona, costs: true, facilities: true, big, lots: plan.lots, top: plan.top, staff: crewOf(code), guests: true }) }));
      const good = rows.filter((x) => x.code !== ALL).sort((a, b) => fifth(a.r) - fifth(b.r))[0];
      const all = rows.find((x) => x.code === ALL);
      const pay = (r) => { const st = r.stage[5] || {}; return st.days ? (st.salary / st.days).toFixed(0) + ' 張（占 ' + pct(st.salary, st.gross) + '）' : '-'; };
      console.log(`${NAMES[persona]}，${label}（空地 ${plan.lots}、最高 ${plan.top} 級）`);
      console.log(`  不請人　　　　　${days(base)}`);
      console.log(`  請對人　　　　　${days(good.r)}（第 5 館 ${slower(base.hallDay[5], good.r.hallDay[5])}，請法 ${good.code}，第 5 館以後每天薪水 ${pay(good.r)}）`);
      console.log(`  四位全請全培訓　${days(all.r)}（第 5 館 ${slower(base.hallDay[5], all.r.hallDay[5])}，每天薪水 ${pay(all.r)}）`);
      console.log('  各種請法的第 5 館：' + rows.map((x) => `${x.code} ${x.r.hallDay[5] || '-'}`).join('、'));
    }
  }
}
if (ARGS.includes('staff')) { staffTable(); process.exit(0); }

console.log('\n######## 三種情況：開到第 2／3／4／5 館的天數 ########');
for (const [big, label] of BUY) {
  for (const persona of ['food', 'mixed', 'shop', 'keen', 'light']) {
    const before = run({ persona, costs: false, facilities: false, big });
    const one = run({ persona, costs: true, facilities: true, big });
    const two = run({ persona, costs: true, facilities: true, big, lots: PLANS[0], top: 2 });
    const best = PLANS.map((lots) => tryPlan(persona, big, lots)).sort((a, b) => fifth(a.r) - fifth(b.r))[0];
    console.log(`${NAMES[persona]}，${label}`);
    console.log(`  改之前　　　　　${days(before)}`);
    console.log(`  第一段　　　　　${days(one)}（第 5 館 ${slower(before.hallDay[5], one.hallDay[5])}）`);
    console.log(`  第一加第二段　　${days(two)}（第 5 館 ${slower(before.hallDay[5], two.hallDay[5])}，代管預設的配法 ${PLANS[0]}、最高升到 2 級）`);
    console.log(`  　配得最好　　　${days(best.r)}（第 5 館 ${slower(before.hallDay[5], best.r.hallDay[5])}，配法 ${best.lots}、最高升到 ${best.top} 級）`);
  }
}

console.log('\n######## 配法比較：開到第 5 館的天數（最高升到幾級）｜之後 60 天店占毛收入幾成｜店沒貨的日子占幾成 ########');
console.log('配法的字：s 小吃部、g 紀念品店、l 休息區，第一個字是第 1 館');
for (const [big, label] of BUY) {
  for (const persona of ['food', 'mixed', 'shop', 'light', 'keen']) {
    const base = run({ persona, costs: true, facilities: true, big });
    const before = run({ persona, costs: false, facilities: false, big });
    const rows = PLANS.map((lots) => tryPlan(persona, big, lots));
    const fastest = Math.min(...rows.map((x) => fifth(x.r)));
    console.log(`\n== ${NAMES[persona]}，${label}（改之前 ${before.hallDay[5] || '-'} 天，不蓋 ${base.hallDay[5] || '-'} 天）==`);
    console.log(rows.map(({ lots, top, r }) => {
      const st = r.stage[5] || {};
      return `${lots} ${r.hallDay[5] || '-'}天（${top}）${fifth(r) === fastest ? '★' : ''}｜${pct(st.shop, st.gross)}｜${pct(st.empty, st.open)}`;
    }).join('\n'));
  }
}

staffTable();
