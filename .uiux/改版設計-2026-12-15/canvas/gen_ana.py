# 產生「分析頁新版」畫板：AnaTop（上半）、AnaMore（往下捲）、AnaEnd（捲到底，多畫的一張）。
# 用法：在 canvas 資料夾跑 python gen_ana.py
#
# 高度（整張 844；分頁列 752–816；底下的淡出從 694 開始）：
#   AnaTop   月份 70–114｜卡 1 126–313（187）｜卡 2 325–686（361）｜卡 3 698 起，只露標題
#   AnaMore  卡 3 70–419（349）｜卡 4 431–652（221）｜卡 5 664–883（219），圖表被分頁列蓋住
#   AnaEnd   同一疊卡片往上推 167：卡 3 -97–252｜卡 4 264–485｜卡 5 497–716
import io

I = {
    'food': 'M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M16 3c-1.7 1-2.5 3-2.5 5.5S14.5 12 16 12.5V21',
    'bag': 'M6 8h12l1 12H5L6 8zM9 8V6a3 3 0 0 1 6 0v2',
    'basket': 'M4 10h16l-1.500 9h-13L4 10zM8 10l3-6M16 10l-3-6M9 13v3M12 13v3M15 13v3',
    'case': 'M4 8h16v11H4V8zM9 8V6a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M4 13h16',
    'shirt': 'M8 4l4 2 4-2 4 3-2 3-2-1v11H8V9L6 10 4 7l4-3z',
    'tool': 'M15 5a4 4 0 0 0-4.6 5.4L4 17l3 3 6.4-6.600A4 4 0 0 0 19 9l-3 2-2-2 2-3z',
    'list': 'M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01',
    'chart': 'M5 20V10M12 20V4M19 20v-7',
    'gear': 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M5.6 18.4l2.1-2.1M16.3 7.7l2.1-2.1',
}

SVG = '<svg aria-hidden="true" width="@S@" height="@S@" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="@W@" stroke-linecap="round" stroke-linejoin="round"><path d="@D@"/></svg>'

def svg(d, size, width='2'):
    return SVG.replace('@S@', str(size)).replace('@W@', width).replace('@D@', d)

HEAD = '''<!doctype html>
<html lang="zh-Hant">
<head>
<meta charset="utf-8">
<title>@TITLE@</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<style>
body{margin:0}
.p{font-family:-apple-system,"PingFang TC","Noto Sans TC","Microsoft JhengHei",system-ui,sans-serif;color:#1D1D1F;-webkit-font-smoothing:antialiased}
.p button{font:inherit;color:inherit;background:none;border:0;padding:0;margin:0;cursor:pointer}
.num{font-variant-numeric:tabular-nums}
</style>
</helmet>
<div class="p" style="width: 390px; height: 844px; box-sizing: border-box; position: relative; overflow: hidden; background: #F5F5F7">
'''

TAB_STYLE = 'flex: 1; height: 54px; border-radius: 27px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 2px'
TAB_TEXT = 'font-size: 11px; line-height: 13px; font-weight: 600'

# 底下的淡出與懸浮分頁列（高 64，內距 4，一格 54）。
BOTTOM = '''
<div style="position: absolute; left: 0; right: 0; bottom: 0; height: 150px; background: linear-gradient(to bottom, rgba(245,245,247,0), #F5F5F7 50%)"></div>
<div style="position: absolute; left: 20px; right: 20px; bottom: 28px; height: 64px; border-radius: 32px; padding: 4px; box-sizing: border-box; display: flex; gap: 4px; background: rgba(255,255,255,0.92); border: 1px solid #E5E1D8; box-shadow: 0 8px 24px rgba(25,22,20,0.10)">
<button style="''' + TAB_STYLE + '''">''' + svg(I['gear'], 24) + '''<span style="''' + TAB_TEXT + '''">設定</span></button>
<button style="''' + TAB_STYLE + '''">
<span style="width: 28px; height: 28px; border-radius: 14px; background: #8B5A71; color: #FFFFFF; display: flex; align-items: center; justify-content: center">''' + svg('M12 5v14M5 12h14', 16, '2.5') + '''</span>
<span style="''' + TAB_TEXT + '''">記一筆</span>
</button>
<button style="''' + TAB_STYLE + '''">''' + svg(I['list'], 24) + '''<span style="''' + TAB_TEXT + '''">明細</span></button>
<button style="''' + TAB_STYLE + '''; background: #F3E6EB; color: #74485D">''' + svg(I['chart'], 24) + '''<span style="''' + TAB_TEXT + '''">分析</span></button>
</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":390,"height":844}}'>
class Component extends DCLogic {
renderVals() {
@JS@
}
}
</script>
</body>
</html>
'''

CARD3_TITLE = '''<div style="display: flex; justify-content: space-between; align-items: baseline">
<div style="font-size: 20px; line-height: 25px; font-weight: 600">哪幾天花最多</div>
<div class="num" style="font-size: 13px; line-height: 18px; color: #66666D">12/6 花了 9,870</div>
</div>'''

# ---------- AnaTop ----------
# 卡 1：16＋(20＋4＋41)＋12＋8＋12＋18＋12＋44＝187
# 卡 2：16＋25＋4＋68×4＋44＝361
TOP = '''
<div style="position: absolute; left: 12px; right: 12px; top: 70px; height: 44px; display: flex; align-items: center; justify-content: space-between">
<button aria-label="上個月" style="width: 44px; height: 44px; display: flex; align-items: center; justify-content: center; color: #8B5A71">''' + svg('M15 6l-6 6 6 6', 24, '2.5') + '''</button>
<div class="num" style="font-size: 17px; line-height: 22px; font-weight: 600">2026 年 12 月</div>
<button aria-label="下個月" aria-disabled="true" style="width: 44px; height: 44px; display: flex; align-items: center; justify-content: center; color: #C9C7CC">''' + svg('M9 6l6 6-6 6', 24, '2.5') + '''</button>
</div>

<div style="position: absolute; left: 20px; right: 20px; top: 126px; background: #FFFFFF; border-radius: 20px; padding: 16px 16px 0">
<div style="display: flex; justify-content: space-between; align-items: flex-end">
<div style="display: flex; flex-direction: column; gap: 4px">
<div style="font-size: 15px; line-height: 20px; color: #C4372C">超出預算</div>
<div class="num" style="font-size: 34px; line-height: 41px; font-weight: 700; color: #C4372C">NT$18,259</div>
</div>
<div class="num" style="font-size: 13px; line-height: 18px; color: #66666D; padding-bottom: 8px">預算 20,000</div>
</div>
<div style="height: 8px; border-radius: 4px; background: #EFEBE3; overflow: hidden; margin-top: 12px"><div style="width: 100%; height: 100%; background: #C4372C; border-radius: 4px"></div></div>
<div class="num" style="font-size: 13px; line-height: 18px; color: #66666D; margin-top: 12px">花了 38,259。還有 17 天。</div>
<button style="width: 100%; height: 44px; margin-top: 12px; border-top: 1px solid #E5E1D8; font-size: 15px; color: #8B5A71; text-align: left">改預算 ›</button>
</div>

<div style="position: absolute; left: 20px; right: 20px; top: 325px; background: #FFFFFF; border-radius: 20px; padding: 16px 16px 0">
<div style="display: flex; justify-content: space-between; align-items: baseline; margin-bottom: 4px">
<div style="font-size: 20px; line-height: 25px; font-weight: 600">錢花去哪</div>
<div style="font-size: 13px; line-height: 18px; color: #66666D">最多的是購物</div>
</div>
<sc-for list="{{rows}}" as="row" hint-placeholder-count="4">
<div style="height: 68px; box-sizing: border-box; display: flex; align-items: center; gap: 12px; border-top: {{row.line}}">
<div style="width: 40px; height: 40px; border-radius: 12px; background: {{row.color}}; color: #FFFFFF; display: flex; align-items: center; justify-content: center; flex-shrink: 0">
<svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{{row.d}}"/></svg>
</div>
<div style="flex: 1; min-width: 0">
<div style="display: flex; justify-content: space-between; align-items: baseline">
<span style="font-size: 17px; line-height: 22px; font-weight: 600">{{row.name}}</span>
<span class="num" style="font-size: 15px; line-height: 20px; color: {{row.tone}}">{{row.left}}</span>
</div>
<sc-if value="{{row.hasBar}}" hint-placeholder-val="{{true}}">
<div style="height: 6px; border-radius: 3px; background: #EFEBE3; overflow: hidden; margin-top: 6px"><div style="width: {{row.pct}}; height: 100%; background: {{row.fill}}; border-radius: 3px"></div></div>
</sc-if>
<div class="num" style="font-size: 13px; line-height: 18px; color: #66666D; margin-top: 4px">{{row.sub}}</div>
</div>
</div>
</sc-for>
<button style="width: 100%; height: 44px; border-top: 1px solid #E5E1D8; font-size: 15px; color: #8B5A71; text-align: left">看全部 9 類 ›</button>
</div>

<div style="position: absolute; left: 20px; right: 20px; top: 698px; height: 160px; box-sizing: border-box; background: #FFFFFF; border-radius: 20px; padding: 16px">
''' + CARD3_TITLE + '''
</div>
'''

TOP_JS = '''const line = '1px solid #E5E1D8';
return {
rows: [
{ name: '購物', d: '@bag@', color: '#6F5F8F', left: '超出 3,323', tone: '#C4372C', hasBar: true, pct: '100%', fill: '#C4372C', sub: '13,323／10,000', line: '0 solid transparent' },
{ name: '飲食', d: '@food@', color: '#A65F45', left: '還剩 437', tone: '#1D1D1F', hasBar: true, pct: '96%', fill: '#A65F45', sub: '11,563／12,000', line: line },
{ name: '日用', d: '@basket@', color: '#7A6A3A', left: '還剩 632', tone: '#1D1D1F', hasBar: true, pct: '92%', fill: '#7A6A3A', sub: '7,368／8,000', line: line },
{ name: '辦公', d: '@case@', color: '#4F7A45', left: '沒訂', tone: '#66666D', hasBar: false, pct: '0%', fill: '#4F7A45', sub: '3,943', line: line }
]
};'''

# ---------- AnaMore／AnaEnd ----------
# 卡 3：16＋25＋12＋表頭 18＋8＋(40×5＋6×4)＋12＋圖例 18＋16＝349
# 卡 4：16＋25＋4＋56×3＋8＝221
# 卡 5：16＋25＋12＋150＋16＝219；圖表 150＝金額 18＋4＋直條最高 104＋6＋月份 18
WEEK = ''.join('<div style="text-align: center; font-size: 13px; line-height: 18px; color: #66666D">%s</div>\n' % w for w in '日一二三四五六')
GRID7 = 'display: grid; grid-template-columns: repeat(7, 40px); justify-content: space-between'
SWATCH = ''.join('<span style="width: 12px; height: 12px; border-radius: 3px; background: %s"></span>' % c for c in ('#F3E6EB', '#E3C5D2', '#C08CA5', '#8B5A71'))

MORE = '''
<div style="position: absolute; left: 20px; right: 20px; top: @TOP@px; display: flex; flex-direction: column; gap: 12px">

<div style="background: #FFFFFF; border-radius: 20px; padding: 16px">
''' + CARD3_TITLE + '''
<div style="''' + GRID7 + '''; margin-top: 12px">
''' + WEEK + '''</div>
<div style="''' + GRID7 + '''; row-gap: 6px; margin-top: 8px">
<sc-for list="{{days}}" as="day" hint-placeholder-count="35">
<div class="num" style="width: 40px; height: 40px; box-sizing: border-box; border-radius: 10px; background: {{day.bg}}; color: {{day.fg}}; border: {{day.border}}; display: flex; align-items: center; justify-content: center; font-size: 13px; line-height: 18px; font-weight: {{day.weight}}">{{day.d}}</div>
</sc-for>
</div>
<div style="display: flex; align-items: center; gap: 6px; margin-top: 12px; font-size: 13px; line-height: 18px; color: #66666D">少''' + SWATCH + '''多</div>
</div>

<div style="background: #FFFFFF; border-radius: 20px; padding: 16px 16px 8px">
<div style="font-size: 20px; line-height: 25px; font-weight: 600; margin-bottom: 4px">最大的幾筆</div>
<sc-for list="{{tops}}" as="row" hint-placeholder-count="3">
<div style="height: 56px; box-sizing: border-box; display: flex; align-items: center; gap: 12px; border-top: {{row.line}}">
<div style="width: 40px; height: 40px; border-radius: 12px; background: {{row.color}}; color: #FFFFFF; display: flex; align-items: center; justify-content: center; flex-shrink: 0">
<svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{{row.d}}"/></svg>
</div>
<div style="flex: 1; min-width: 0">
<div style="font-size: 17px; line-height: 22px">{{row.name}}</div>
<div class="num" style="font-size: 13px; line-height: 18px; color: #66666D">{{row.date}}</div>
</div>
<div class="num" style="font-size: 17px; line-height: 22px; font-weight: 600">{{row.amount}}</div>
</div>
</sc-for>
</div>

<div style="background: #FFFFFF; border-radius: 20px; padding: 16px">
<div style="display: flex; justify-content: space-between; align-items: baseline">
<div style="font-size: 20px; line-height: 25px; font-weight: 600">跟前幾個月比</div>
<div class="num" style="font-size: 13px; line-height: 18px; color: #66666D">比 11 月多 6,120</div>
</div>
<div style="height: 150px; margin-top: 12px; display: flex; align-items: flex-end; gap: 8px">
<sc-for list="{{months}}" as="bar" hint-placeholder-count="6">
<div style="flex: 1; display: flex; flex-direction: column; align-items: center">
<div class="num" style="font-size: 13px; line-height: 18px; font-weight: {{bar.weight}}; color: {{bar.fg}}; white-space: nowrap">{{bar.v}}</div>
<div style="width: 28px; height: {{bar.h}}; margin: 4px 0 6px; border-radius: 6px 6px 2px 2px; background: {{bar.bg}}"></div>
<div class="num" style="font-size: 13px; line-height: 18px; color: #66666D; white-space: nowrap">{{bar.m}}</div>
</div>
</sc-for>
</div>
</div>

</div>
'''

# 捲到底那張：上面的卡片滑進狀態列底下，用一段淡出蓋掉最上面 54。
TOP_FADE = '''
<div style="position: absolute; left: 0; right: 0; top: 0; height: 96px; background: linear-gradient(to bottom, #F5F5F7 56%, rgba(245,245,247,0))"></div>
'''

MORE_JS = '''// 12 月 1 號是週二，前面空兩格。level：0 沒記、1 到 4 由少到多。
const level = { 1: 1, 2: 2, 3: 3, 4: 1, 5: 2, 6: 4, 7: 0, 8: 3, 9: 1, 10: 2, 11: 0, 12: 3, 13: 2, 14: 1, 15: 1 };
const shade = ['#FFFFFF', '#F3E6EB', '#E3C5D2', '#C08CA5', '#8B5A71'];
const today = 15;
const none = '0 solid transparent';
const days = Array.from({ length: 35 }, (_, i) => {
const d = i - 1;
if (1 > d || d > 31) return { d: '', bg: 'transparent', fg: '#66666D', border: none, weight: 400 };
if (d > today) return { d: String(d), bg: 'transparent', fg: '#66666D', border: none, weight: 400 };
const lv = level[d];
return {
d: String(d),
bg: shade[lv],
fg: lv === 4 ? '#FFFFFF' : lv === 0 ? '#66666D' : '#1D1D1F',
border: d === today ? '1.5px solid #1D1D1F' : lv === 0 ? '1px solid #E5E1D8' : none,
weight: d === today ? 600 : 400
};
});
const line = '1px solid #E5E1D8';
const tops = [
{ name: 'Uniqlo 外套', date: '12/6', amount: '2,990', color: '#6F5F8F', d: '@shirt@', line: none },
{ name: '家樂福', date: '12/8', amount: '2,340', color: '#7A6A3A', d: '@basket@', line: line },
{ name: '機車保養', date: '12/3', amount: '1,800', color: '#4B6C8F', d: '@tool@', line: line }
];
// 直條最高 104（3.8 萬），其他照比例。
const months = [['7 月', 2.6], ['8 月', 2.9], ['9 月', 2.4], ['10 月', 3.1], ['11 月', 3.2], ['12 月', 3.8]].map(([m, n], i) => ({
m: m,
v: n.toFixed(1) + ' 萬',
h: Math.round(n / 3.8 * 104) + 'px',
bg: i === 5 ? '#8B5A71' : '#C9C7CC',
fg: i === 5 ? '#74485D' : '#1D1D1F',
weight: i === 5 ? 600 : 400
}));
return { days: days, tops: tops, months: months };'''

def js(text):
    for key, d in I.items():
        text = text.replace('@' + key + '@', d)
    return text

def make(name, title, body, script):
    html = HEAD.replace('@TITLE@', title) + body + BOTTOM.replace('@JS@', js(script))
    io.open('project/' + name, 'w', encoding='utf-8', newline='\n').write(html)
    print(name, len(html))

make('AnaTop.dc.html', '分析頁新版（上半）', TOP, TOP_JS)
make('AnaMore.dc.html', '分析頁新版（往下捲）', MORE.replace('@TOP@', '70'), MORE_JS)
make('AnaEnd.dc.html', '分析頁新版（捲到底）', MORE.replace('@TOP@', '-97') + TOP_FADE, MORE_JS)
