// node golden.js：用試玩版（index.html）裡同一份規則跑固定劇本，把每一步的結果寫進 Swift 的 MuseumGoldenTests.swift。
// Swift 那邊逐步比對，app 的規則才不會跟試玩版各走各的。改了試玩版的數字，先改 Swift，再重跑這支。
// node golden.js --print 只印不寫。
const fs = require('fs');
const path = require('path');
const assert = require('assert');

const html = fs.readFileSync(path.join(__dirname, 'index.html'), 'utf8');
const found = html.match(/<script id="rules">([\s\S]*?)<\/script>/);
if (!found) throw new Error('找不到規則那一塊');
const R = new Function(found[1] + '\nreturn Rules;')();
const P = R.P;
const OUT = path.join(__dirname, '../../ios/Packages/FinanceCore/Tests/FinanceCoreTests/MuseumGoldenTests.swift');

// 一步之後的樣子。Swift 的 snapshot 要排成一模一樣的字。
const KEY = { tanks: 'tanks', pop: 'popularity', paid: 'paid', decor: 'refits' };
function shot(s) {
  const pop = R.popularity(s), needs = R.starNeeds(s);
  const each = {};
  pop.tanks.forEach((t) => { each[t.site] = t.pop; });
  const sites = s.sites.map((t, i) => (!t ? '-' : `${t.kind}${t.hall}${t.level}:${t.fish.join('+')}=${each[i]}`));
  // 最近一次過天的結算單：一共賣的／飼料／水電／其中店賣的／薪水／其中特展多賣的。休館或還沒過過天是 0/0/0/0/0/0。
  const bill = s.bill || { gross: 0, feed: 0, power: 0, shop: 0, salary: 0, show: 0 };
  // 後面四樣設施的級數（飼料間、導覽板、繁殖室、表演池），繁殖室「過了幾個開館日 # 生過幾隻 [還沒接走的]」。
  const late = `a${s.pantry}o${s.board}u${s.nursery}c${s.pool} N${s.breedDays}#${s.born}[${s.babies.join('+')}]`;
  // 員工：四位照順序，「幾級」加「在職 + 或不在 -」。招牌缸在第幾個缸位。
  const crew = R.STAFF.map((k) => `${s.staff[k].level}${s.staff[k].on ? '+' : '-'}`).join('');
  // 空地：每間館一塊，沒蓋是 -，蓋了是「哪一種 幾級 : 貨還夠幾天」。
  const lots = s.lots.map((l) => (l ? `${l.kind}${l.level}:${l.stock}` : '-')).join(',');
  // 下一樣可以加強的：蓋空地、升設施、升空地上的。
  const side = R.nextSide(s);
  const goal = !side ? '-' : (side.type === 'facility' || side.type === 'staff' ? side.id : side.type + side.hall) + `>${side.level}@${side.mats}/${side.tickets}`;
  const need = needs ? `${needs.next}:` + needs.list.map((n) => `${KEY[n.key]}${n.have}/${n.need}`).join(',') : '-';
  return `d${s.day} m${R.KINDS.map((k) => s.mats[k]).join(',')} f${s.free} t${s.tickets} h${s.halls}`
    + ` p${s.paid} r[${s.decor.join('+')}] s${R.star(s)}`
    + ` pop${pop.total}=${pop.sum}+${pop.specExtra}+${pop.decorExtra} ${pop.spec.kind}${pop.spec.count}/${pop.spec.pct}`
    + ` n${need} b${s.booth}w${s.filter}${late} e${bill.gross}/${bill.feed}/${bill.power}/${bill.shop}/${bill.salary}/${bill.show} L${lots} S${crew}*${s.star} g${goal} | ${sites.join(' ')}`;
}
const bit = (x) => (x ? 1 : 0);
const OPS = {
  rec: (s, cat) => R.record(s, cat).count,
  none: (s) => { const g = R.noSpend(s); return g ? g.count : 0; },
  next: (s) => R.nextDay(s).tickets,
  pay: (s) => bit(R.payDebt(s)),
  // 試玩版的畫面只會給開了的館的缸位，規則函式本身沒擋，劇本寫錯就停下來。
  repair: (s, i, kind) => { assert(+i < s.sites.length, `第 ${i} 個缸位還沒開`); return bit(R.repair(s, +i, kind)); },
  fish: (s, i, id) => bit(R.buyFish(s, +i, id)),
  up: (s, i) => bit(R.upgrade(s, +i)),
  swap: (s, kind) => bit(R.swap(s, kind)),
  open: (s) => bit(R.openHall(s)),
  refit: (s, id) => bit(R.buyDecor(s, id)),
  fac: (s, id) => bit(R.buyFacility(s, id)),
  // 空地：蓋、改蓋別種、升級、補一份貨。
  lot: (s, h, kind) => bit(R.buildLot(s, +h, kind)),
  lotto: (s, h, kind) => bit(R.changeLot(s, +h, kind)),
  lotup: (s, h) => bit(R.upgradeLot(s, +h)),
  stock: (s, h) => bit(R.restock(s, +h)),
  // 員工：請人、培訓、請走。star 是換招牌缸，nextg 是過一天而且指定來哪一種客人（導覽員要對上客人才有用）。
  hire: (s, k) => bit(R.hire(s, k)),
  train: (s, k) => bit(R.train(s, k)),
  fire: (s, k) => bit(R.dismiss(s, k)),
  star: (s, i) => { if (!s.sites[+i]) return 0; s.star = +i; return 1; },
  nextg: (s, guest) => R.nextDay(s, guest).tickets,
  // 把繁殖室的第 i 隻放進第 site 個缸位。
  baby: (s, i, site) => bit(R.placeBaby(s, +i, +site)),
  // 只有測試用：導覽板、繁殖室、表演池改成開到第 n 館就能蓋（試玩版只有兩個館，本來蓋不到）。
  late: (s, n) => { LATE.forEach((id) => { P.facility[id].fromHalls = +n; }); return 1; },
  // 下面兩個只有測試用：直接塞自選材料和門票、把四種材料設成指定的數字。
  give: (s, free, tickets) => { s.free += +free; s.tickets += +tickets; return 1; },
  mats: (s, ...n) => { R.KINDS.forEach((k, i) => { s.mats[k] = +n[i]; }); return 1; },
};
function run(s, step, out) {
  const [op, ...args] = step.split(' ');
  const result = OPS[op](s, ...args);
  out.push(`${step} > ${result} | ${shot(s)}`);
  return result;
}
// 每一套劇本開始前，把 late 改過的館數改回來。
const LATE = ['board', 'nursery', 'pool'];
const LATE_FROM = LATE.map((id) => P.facility[id].fromHalls);
const resetLate = () => LATE.forEach((id, i) => { P.facility[id].fromHalls = LATE_FROM[i]; });
function play(steps) {
  resetLate();
  const s = R.newState(), out = [];
  for (const step of steps) {
    // 劇本寫錯時把前幾步印出來，才看得出停在哪裡。
    try { run(s, typeof step === 'function' ? step(s) : step, out); } catch (e) { console.error(out.slice(-4).join('\n')); throw e; }
  }
  return out;
}

// 代管（autoStep）做了哪一件事：比對前後的樣子，換成上面的一步，再重做一次確認對得上。
function stepOf(before, after, name) {
  const grew = (f) => after.sites.findIndex((t, i) => t && f(t, before.sites[i]));
  switch (name) {
    case 'pay': return 'pay';
    case 'open': return 'open';
    case 'repair': { const i = grew((t, was) => !was); return `repair ${i} ${after.sites[i].kind}`; }
    case 'fish': { const i = grew((t, was) => was && t.fish.length > was.fish.length); return `fish ${i} ${after.sites[i].fish.slice(-1)[0]}`; }
    case 'upgrade': return `up ${grew((t, was) => was && t.level > was.level)}`;
    case 'swap': return `swap ${R.KINDS.find((k) => after.mats[k] < before.mats[k])}`;
    case 'decor': return `refit ${after.decor.slice(-1)[0]}`;
    case 'booth': case 'filter': case 'pantry': case 'board': case 'nursery': case 'pool': return `fac ${name}`;
    case 'baby': { const i = before.babies.findIndex((id, n) => after.babies[n] !== id); return `baby ${i} ${grew((t, was) => was && t.fish.length > was.fish.length)}`; }
    case 'lot': { const h = after.lots.findIndex((l, i) => l && !before.lots[i]); return `lot ${h} ${after.lots[h].kind}`; }
    case 'lotup': return `lotup ${after.lots.findIndex((l, i) => l && before.lots[i] && l.level > before.lots[i].level)}`;
    case 'restock': return `stock ${after.lots.findIndex((l, i) => l && before.lots[i] && l.stock > before.lots[i].stock)}`;
    case 'hire': return `hire ${R.STAFF.find((k) => after.staff[k].on && !before.staff[k].on)}`;
    case 'train': return `train ${R.STAFF.find((k) => after.staff[k].level > before.staff[k].level)}`;
    default: throw new Error('不認得的一步：' + name);
  }
}
const copy = (s) => JSON.parse(JSON.stringify(s));
function live(persona, weeks) {
  resetLate();
  const s = R.newState(), out = [];
  for (let d = 1; d <= weeks * 7; d++) {
    const plan = R.PERSONAS[persona][(d - 1) % 7];
    for (const cat of plan) run(s, `rec ${cat}`, out);
    for (let guard = 0; guard < 500; guard++) {
      const before = copy(s), probe = copy(s), name = R.autoStep(probe);
      if (!name) break;
      const step = stepOf(before, probe, name);
      assert.strictEqual(run(s, step, out), 1, step);
      assert.deepStrictEqual(s, probe, '重做的一步跟代管做的不一樣：' + step);
    }
    run(s, 'next', out);
  }
  return out;
}

// ---- 劇本
const day = (...cats) => [...cats.map((c) => 'rec ' + c), 'next'];
const week = (...cats) => [].concat(...Array.from({ length: 7 }, () => day(...cats)));
const SCRIPTS = {
  '開局和拿材料': [
    'pay', 'open', 'refit carpet', 'swap food', 'up 0', 'repair 1 ride', 'repair 0 food', 'fish 0 D04', 'fish 0 V01', 'fish 0 D01', 'fish 0 D01',
    'none', 'none', 'next', 'next', 'rec food', 'rec ride', 'rec other', 'rec shop', 'none', 'next',
    'repair 1 ride', 'repair 2 food', 'rec fun', 'rec fun', 'rec fun', 'swap fun', 'swap fun', 'swap ride', 'next',
  ],
  '材料怎麼付和換': [
    'give 0 500', 'mats 5 0 0 0', 'give -6 0', 'repair 1 food', 'mats 6 0 0 0', 'repair 1 food', 'mats 3 9 0 0', 'repair 2 food', 'give 2 0', 'repair 2 food',
    'give 1 0', 'repair 2 food', 'mats 2 9 2 3', 'swap food', 'swap ride', 'swap ride', 'swap ride', 'swap ride', 'swap shop', 'repair 3 shop', 'repair 3 fun',
    'mats 7 0 0 0', 'up 0', 'give 1 0', 'up 0', 'mats 14 0 0 0', 'up 0', 'give 0 300', 'up 0', 'up 0', 'fish 0 D04', 'fish 0 D04', 'fish 0 V01',
  ],
  '開館布置，門票夠就能一直裝': [
    'give 0 29', 'pay', 'give 0 1', 'pay', 'pay', ...week('food'), 'pay', 'give 0 100', 'pay', 'pay',
    ...week('ride'), ...week('ride'), ...week('ride'), 'give 0 2000', 'pay', 'pay', 'pay', 'pay',
    ...week(), ...week('other'), 'pay', 'refit lamp', 'pay', 'pay', 'refit lamp', 'refit lamp', 'refit screen', 'refit carpet', 'refit carpet', ...day('food'),
    ...week(), ...week(), 'pay',
  ],
  '稱號': [
    'give 60 600', 'repair 1 food', 'fish 1 D01', 'fish 1 D02', 'repair 2 food', 'fish 2 V01', ...day('food'),
    'repair 3 food', ...day('food'), 'repair 4 ride', 'repair 5 food', 'fish 5 D04', ...day('food'),
    'give 60 6000', 'pay', ...week('shop'), 'pay', ...week('shop'), 'pay', ...week('shop'), 'open', 'pay', 'fish 3 D04', 'fish 4 V03', 'fish 4 D10', 'open',
    'up 3', 'up 3', 'fish 3 D04', 'fish 3 V01', 'up 5', 'up 5', 'fish 5 D04', 'fish 5 V01', 'fish 2 D01', 'fish 2 D02', 'open', 'open',
    'repair 6 ride', 'repair 7 ride', 'repair 8 ride', 'repair 9 ride', 'repair 10 ride', 'repair 11 food', ...day('fun'),
    'up 6', 'up 6', 'fish 6 V03', 'fish 6 V03', 'fish 6 D12', ...day('fun'),
  ],
};
// 一路升到 5 星：兩個館 12 缸都加到最大、放滿大魚，欠款還完，三項裝修做完。
const fill = (i, big, mid) => [`up ${i}`, `up ${i}`, `fish ${i} ${big}`, `fish ${i} ${big}`, `fish ${i} ${mid}`];
SCRIPTS['升到五星'] = ['give 400 60000', ...[1, 2, 3, 4, 5].map((i) => `repair ${i} food`), 'pay']
  .concat(...[0, 1, 2, 3, 4, 5].map((i) => fill(i, 'D04', 'V01')))
  .concat(...[2, 3, 4].map(() => [...week('food'), 'open', 'pay']), ['open', 'open'])
  .concat([6, 7, 8, 9, 10, 11].map((i) => `repair ${i} ${i < 9 ? 'food' : 'fun'}`), ['refit carpet'])
  .concat(...[6, 7, 8, 9, 10, 11].map((i) => fill(i, i < 9 ? 'D04' : 'D11', i < 9 ? 'V01' : 'D06')))
  .concat(...[5, 6].map(() => [...week('food'), 'pay']))
  .concat(['refit carpet', 'refit lamp', 'refit screen', ...day('food'), ...day()]);
// 開銷和設施：兩個缸沒有開銷、第三個缸起才有、門票不夠扣就扣到 0、休館不扣、售票亭和過濾機房各升三級。
SCRIPTS['開銷和設施'] = [
  'give 30 1000', 'fish 0 V01', 'repair 1 food', 'fish 1 D04', 'fish 1 D01', ...day('food'), ...day(),
  'repair 2 ride', ...day('food'), 'fish 2 V03', 'fish 2 D10', ...day('ride'), 'none', 'next', 'next',
  'fac filter', 'fac booth', ...day('fun'), 'fac booth', 'give 0 900', 'mats 2 9 0 4', 'fac booth', 'fac booth', ...day('shop'),
  'give 150 20000', 'repair 3 fun', 'repair 4 fun', 'repair 5 shop', 'pay', 'pay', 'pay', 'pay', 'fish 3 D11', 'fish 4 D06', 'fish 5 D07', ...day('food'),
  'up 1', 'up 1', 'fish 1 D04', 'up 2', 'up 2', 'fish 2 V03', 'up 3', 'fish 3 V02', 'fish 3 D06', 'fish 4 D03', 'fish 4 V02', 'fish 5 F03', ...day('food'),
  'open', 'repair 6 ride', 'repair 7 ride', 'repair 8 ride', 'repair 9 ride', 'repair 10 ride', 'repair 11 ride', ...day('food'),
  'up 6', 'up 6', 'up 7', ...day('food'), 'fac filter', ...day('food'), 'fac filter', 'fac filter', ...day('food'), 'fac booth', 'fac booth', 'fac filter', ...day('food'),
];
// 兩個館的水電：珊瑚館的缸比淺海館耗得多，空缸、加大過的缸都照算。
// 門票不夠扣的情形試玩版走不到（開珊瑚館要人氣 100），在 MuseumCostTests 裡測。
SCRIPTS['兩個館的水電'] = [
  'give 200 15000', ...[1, 2, 3, 4, 5].map((i) => `repair ${i} food`), 'pay', 'pay', 'pay', 'pay',
  ...[1, 2, 3, 4, 5].map((i) => `fish ${i} D04`), ...[1, 2, 3, 4, 5].map((i) => `up ${i}`), ...[1, 2, 3, 4, 5].map((i) => `fish ${i} D04`), ...day('food'), 'open',
  ...[6, 7, 8, 9, 10, 11].map((i) => `repair ${i} ride`), ...day('food'), ...[6, 7, 8, 9].map((i) => `up ${i}`), 'up 6', 'up 7', ...day('food'),
  'fac filter', 'fac filter', 'fac filter', 'fac filter', ...day('food'), ...day(), 'none', 'next',
];
// 空地和店：三個缸以前不能蓋、三選一、補貨和上限、沒貨不賣、休館不耗貨、升級、改蓋退貨、休息區讓店多賣、第二館的空地。
SCRIPTS['空地和店'] = [
  'give 30 2000', 'lot 0 gift', 'repair 1 food', 'repair 2 food', 'fish 1 D04', 'fish 2 D04', 'fish 2 V01',
  'lot 1 gift', 'lot 0 soup', 'lot 0 gift', 'lot 0 snack', ...day('food'),
  'mats 0 0 0 2', 'stock 0', 'stock 0', 'stock 0', 'stock 0', 'stock 0', 'stock 0', 'stock 0', ...day('shop'), ...day('shop'), 'next', 'none', 'next',
  'lotup 0', ...day('fun'), 'lotup 0', 'lotup 0', ...day('fun'), ...day('fun'), ...day('fun'), ...day('fun'),
  'lotto 0 gift', 'stock 0', 'stock 0', 'stock 0', 'lotto 0 snack', ...day('ride'), 'mats 3 0 0 0',
  'stock 0', 'stock 0', 'stock 0', 'stock 0', 'stock 0', ...day('ride'), ...day(), ...day('ride'),
  'lotto 0 lounge', 'stock 0', ...day('ride'), 'give 200 15000',
  'repair 3 food', 'repair 4 food', 'repair 5 food', 'pay', 'pay', 'pay', 'pay', 'fish 3 D04', 'fish 4 D04', 'fish 5 D04',
  ...[1, 2, 3, 4, 5].map((i) => `up ${i}`), ...[1, 2, 3, 4, 5].map((i) => `fish ${i} D04`), ...day('food'),
  'open', 'lot 1 snack', 'stock 1', 'stock 1', ...day('food'), 'lotup 1', 'lotup 0', ...day('food'),
  'lotto 1 gift', 'stock 1', 'stock 1', ...day('shop'), 'lotto 0 snack', 'stock 0', ...day('shop'), ...day('shop'), ...day('shop'),
  'fac booth', 'lotup 1', 'lotup 1', ...day('shop'),
];
// 員工和薪水：一個館不能請、請人和培訓到滿、薪水排在水電後面、請走不退再請回來等級留著、
// 飼育員省飼料、導覽員帶客人看別的缸（招牌缸對上沒對上都帶）、採購員只用店賣的那種材料補沒貨的店、休館不付薪水。
// 門票不夠付薪水的情形試玩版走不到，在 MuseumStaffTests 裡測。
const dayOf = (guest, ...cats) => [...cats.map((c) => 'rec ' + c), 'nextg ' + guest];
SCRIPTS['員工和薪水'] = [
  'give 200 30000', 'hire clerk', ...[1, 2, 3, 4, 5].map((i) => `repair ${i} food`), 'pay', 'pay', 'pay', 'pay',
  ...[1, 2, 3, 4, 5].map((i) => `fish ${i} D04`), ...[1, 2, 3, 4, 5].map((i) => `up ${i}`), ...[1, 2, 3, 4].map((i) => `fish ${i} D04`),
  'fish 5 V01', 'fish 5 D01', ...day('food'), 'train clerk', 'open',
  'hire clerk', 'hire clerk', ...day('food'), 'train clerk', ...day('food'), 'train clerk', 'train clerk', ...day('food'),
  'hire keeper', ...day('food'), 'train keeper', 'train keeper', 'train keeper', ...day('food'),
  'fire keeper', 'fire keeper', 'train keeper', ...day('food'), 'hire keeper', ...day('food'),
  ...dayOf('photo', 'food'), 'hire guide', ...dayOf('photo', 'food'), ...dayOf('class', 'food'), 'star 9', 'star 1', ...dayOf('photo', 'food'),
  'train guide', ...dayOf('photo', 'food'), 'train guide', ...dayOf('photo', 'food'), 'star 5', ...dayOf('class', 'food'), ...dayOf('photo', 'food'),
  ...dayOf('date', 'food'), 'nextg photo',
  'lot 0 gift', 'lot 1 snack', 'mats 0 0 0 2', 'give -136 0', 'hire buyer', ...day('shop'), ...day('food'), ...day('food'), ...day('ride'),
  'train buyer', 'mats 3 0 0 1', ...day('ride'), ...day('ride'), ...day(), 'none', 'next',
  'fire clerk', 'fire guide', 'fire buyer', ...day('food'), 'hire buyer', 'train buyer', 'train buyer', 'mats 0 0 0 4', ...day('fun'), ...day('fun'),
  'give 40 0', 'fac booth', 'fac booth', 'fac booth', 'hire clerk', ...dayOf('photo', 'fun'), 'hire guide', ...dayOf('photo', 'fun'),
];
// 後面四樣設施：飼料間（三個缸以前不能蓋、跟飼育員接著省）、導覽板（館數不夠不能蓋、招牌缸和導覽員帶的缸都多賣）、
// 表演池（每週第一個開館日才有、同一週第二個開館日不算、週中才蓋好要等下週、整週休館沒有也不補）、繁殖室（開館日才算天數、滿三隻先不生、接走再生、放不下的缸不收）。
// 第 1 天是週一，第 8、15、22……天是新的一週。
// 門票不夠扣、收起來的魚、深海館的大魚、舊存檔在 MuseumLateTests 裡測。
SCRIPTS['後面四樣設施'] = [
  'give 400 200000', 'fac pantry', 'fac board', 'fac nursery', 'fac pool', ...[1, 2, 3, 4, 5].map((i) => `repair ${i} food`), 'pay', 'pay', 'pay', 'pay',
  ...[1, 2, 3, 4, 5].map((i) => `fish ${i} D04`), ...[1, 2, 3, 4, 5].map((i) => `up ${i}`), ...[1, 2, 3, 4].map((i) => `fish ${i} D04`),
  'fish 5 V01', 'fish 5 D01', ...day('food'),
  'fac pantry', ...day('food'), 'fac pantry', 'fac pantry', 'fac pantry', ...day('food'),
  'open', 'hire keeper', ...day('food'), 'train keeper', 'train keeper', ...day('food'),
  'fac board', 'fac pool', 'fac nursery', 'late 2', 'fac pool', ...day('food'), 'next',
  'fac board', ...dayOf('photo', 'food'), 'hire guide', ...dayOf('photo', 'food'), 'fac board', 'train guide', ...dayOf('photo', 'food'),
  'fac board', 'fac board', 'train guide', ...dayOf('photo', 'food'), 'star 5', ...dayOf('photo', 'food'),
  'fac pool', 'fac booth', 'hire clerk', 'lot 0 snack', 'stock 0', ...dayOf('photo', 'food'),
  'fac nursery', ...day('food'), ...day('food'), ...day('food'), ...day('food'), ...day('food'), 'next',
  'fac pool', 'fac pool', 'next', 'fac nursery', 'fac nursery', 'fac nursery',
  ...week('food'), ...week('food'), 'repair 6 ride', 'baby 0 1', 'baby 5 6', 'baby 0 6', ...day('food'), ...day('food'), ...day('food'),
  'baby 0 6', 'baby 0 6', 'baby 0 6', 'baby 0 6', 'baby 0 0', 'baby 0 0', 'baby 0 0', ...week('food'), ...week(),
];
// 亂按：固定種子，按得成按不成都比。
function rng(a) { return () => { a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
const dice = rng(1227);
const CATS = ['food', 'ride', 'fun', 'shop', 'other'];
const REFITS = P.decor.map((d) => d[0]);
SCRIPTS['亂按'] = Array.from({ length: 520 }, (_, n) => (s) => {
  const r = (m) => Math.floor(dice() * m), x = dice();
  const site = r(s.sites.length), kind = R.KINDS[r(4)], fish = R.FISH[r(16)].id;
  if (n % 60 === 0) return `give ${r(30)} ${r(1500)}`;
  // 試玩版按過「今天沒花錢」就不能再記，規則函式本身沒擋，劇本不走那條路。
  if (x < 0.16) return s.today.noSpend ? 'next' : `rec ${CATS[r(5)]}`;
  if (x < 0.30) return 'next';
  if (x < 0.32) return 'none';
  if (x < 0.38) return 'pay';
  if (x < 0.52) return `repair ${site} ${kind}`;
  if (x < 0.72) return `fish ${site} ${fish}`;
  if (x < 0.78) return `up ${site}`;
  if (x < 0.83) return `swap ${kind}`;
  if (x < 0.86) return `refit ${REFITS[r(3)]}`;
  if (x < 0.89) return `fac ${R.FACILITIES[r(6)]}`;
  // 空地：館的編號故意會抽到還沒開的那一間。
  if (x < 0.92) return `lot ${r(2)} ${R.LOTS[r(3)]}`;
  if (x < 0.95) return `stock ${r(2)}`;
  if (x < 0.97) return `lotup ${r(2)}`;
  if (x < 0.985) return `lotto ${r(2)} ${R.LOTS[r(3)]}`;
  // 員工：一個館的時候請不到，開了第二館才請得到。
  if (x < 0.990) return `hire ${R.STAFF[r(4)]}`;
  if (x < 0.994) return `train ${R.STAFF[r(4)]}`;
  if (x < 0.996) return `fire ${R.STAFF[r(4)]}`;
  // 試玩版只有兩個館，app 有五個，開第三館之後的不在這裡比。
  return s.halls < 2 ? 'open' : 'pay';
});

const parts = Object.entries(SCRIPTS).map(([name, steps]) => [`# ${name}`, ...play(steps)]);
parts.push(['# 幾乎都花吃喝的人玩十週', ...live('food', 10)]);
parts.push(['# 各類都花的人玩十週', ...live('mixed', 10)]);
const golden = parts.map((lines) => lines.join('\n')).join('\n');
const count = golden.split('\n').filter((line) => line.includes(' > ')).length;

if (process.argv.includes('--print')) {
  console.log(golden);
  console.log(count + ' 步');
} else {
  const text = fs.readFileSync(OUT, 'utf8');
  const re = /(\/\/ GOLDEN-BEGIN[^\n]*\n)[\s\S]*?(\/\/ GOLDEN-END)/;
  assert(re.test(text), '找不到 GOLDEN-BEGIN');
  fs.writeFileSync(OUT, text.replace(re, (_, a, b) => `${a}private let goldenSteps = """\n${golden}\n"""\n${b}`));
  console.log('寫好了，' + count + ' 步');
}
