# 產生「記一筆怎麼更顯眼」的 A、C 兩張畫板。兩張上半部（明細頁）一樣，只有底部不同。
# 用法：在 canvas 資料夾跑 python gen_nav.py
import io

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

<div style="position: absolute; left: 20px; right: 20px; top: 70px; display: flex; flex-direction: column; gap: 12px">
<button style="align-self: flex-start; min-height: 44px; display: flex; align-items: baseline; gap: 8px">
<span style="font-size: 34px; line-height: 41px; font-weight: 700">12 月</span>
<span class="num" style="font-size: 15px; color: #66666D">2026</span>
<svg aria-hidden="true" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#8B5A71" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg>
</button>

<button style="background: #FFFFFF; border-radius: 20px; padding: 16px; display: flex; flex-direction: column; gap: 10px; text-align: left">
<div style="display: flex; justify-content: space-between; font-size: 15px; line-height: 20px; color: #66666D"><span>本月支出</span><span>還能花</span></div>
<div style="display: flex; justify-content: space-between; align-items: baseline">
<span class="num" style="font-size: 28px; line-height: 34px; font-weight: 700">NT$18,420</span>
<span class="num" style="font-size: 20px; line-height: 25px; font-weight: 600; color: #74485D">11,580</span>
</div>
<div style="height: 6px; border-radius: 3px; background: #EFEBE3; overflow: hidden"><div style="width: 61%; height: 100%; background: #8B5A71; border-radius: 3px"></div></div>
<div style="display: flex; justify-content: space-between; font-size: 13px; line-height: 18px">
<span class="num" style="color: #66666D">預算 NT$30,000</span><span style="color: #8B5A71; font-size: 15px">改預算 ›</span>
</div>
</button>

<div style="display: flex; justify-content: space-between; align-items: baseline; padding: 8px 16px 0">
<div><span style="font-size: 20px; font-weight: 600">今天</span><span class="num" style="font-size: 13px; color: #66666D; margin-left: 8px">12/15 週二</span></div>
<div class="num" style="font-size: 15px; color: #66666D">共 195</div>
</div>
<div style="background: #FFFFFF; border-radius: 20px; padding: 0 16px; margin-top: -4px">
<sc-for list="{{today}}" as="row" hint-placeholder-count="2">
<div style="display: flex; align-items: center; gap: 12px; height: 64px; border-top: {{row.line}}">
<div style="width: 40px; height: 40px; border-radius: 12px; background: #A65F45; display: flex; align-items: center; justify-content: center; flex-shrink: 0">
<svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M16 3c-1.7 1-2.5 3-2.5 5.5S14.5 12 16 12.5V21"/></svg>
</div>
<div style="flex: 1; min-width: 0">
<div style="font-size: 17px; line-height: 22px; font-weight: 600">{{row.note}}</div>
<div style="font-size: 13px; line-height: 18px; color: #66666D">飲食</div>
</div>
<div class="num" style="font-size: 17px; font-weight: 600">{{row.amount}}</div>
</div>
</sc-for>
</div>

<div style="display: flex; justify-content: space-between; align-items: baseline; padding: 8px 16px 0">
<div><span style="font-size: 20px; font-weight: 600">昨天</span><span class="num" style="font-size: 13px; color: #66666D; margin-left: 8px">12/14 週一</span></div>
<div class="num" style="font-size: 15px; color: #66666D">共 381</div>
</div>
<div style="background: #FFFFFF; border-radius: 20px; padding: 0 16px; margin-top: -4px">
<sc-for list="{{yesterday}}" as="row" hint-placeholder-count="3">
<div style="display: flex; align-items: center; gap: 12px; height: 64px; border-top: {{row.line}}">
<div style="width: 40px; height: 40px; border-radius: 12px; background: #A65F45; display: flex; align-items: center; justify-content: center; flex-shrink: 0">
<svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M16 3c-1.7 1-2.5 3-2.5 5.5S14.5 12 16 12.5V21"/></svg>
</div>
<div style="flex: 1; min-width: 0">
<div style="font-size: 17px; line-height: 22px; font-weight: 600">{{row.note}}</div>
<div style="font-size: 13px; line-height: 18px; color: #66666D">飲食</div>
</div>
<div class="num" style="font-size: 17px; font-weight: 600">{{row.amount}}</div>
</div>
</sc-for>
</div>
</div>

<div style="position: absolute; left: 0; right: 0; bottom: 0; height: @FADE@px; background: linear-gradient(to bottom, rgba(245,245,247,0), #F5F5F7 40%)"></div>
'''

TAIL = '''
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":390,"height":844}}'>
class Component extends DCLogic {
renderVals() {
const mark = (rows) => rows.map((r, i) => ({ ...r, line: i === 0 ? '0 solid transparent' : '1px solid #E5E1D8' }));
return {
today: mark([{ note: '50 嵐', amount: '65' }, { note: '東道主', amount: '130' }]),
yesterday: mark([{ note: '林三', amount: '60' }, { note: '雞腿飯', amount: '165' }, { note: '麥當勞', amount: '156' }]),
tabs: @TABS@
};
}
}
</script>
</body>
</html>
'''

ICON = {
    'list': 'M8 6h12M8 12h12M8 18h12M4 6h.01M4 12h.01M4 18h.01',
    'chart': 'M5 20V10M12 20V4M19 20v-7',
    'gear': 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M5.6 18.4l2.1-2.1M16.3 7.7l2.1-2.1',
    'trophy': 'M8 4h8v5a4 4 0 0 1-8 0V4zM8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M8 20h8',
}

TAB = '''<button style="flex: 1; height: 56px; border-radius: 28px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 2px; background: {{tab.bg}}; color: {{tab.color}}">
<svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{{tab.d}}"/></svg>
<span style="font-size: 11px; line-height: 13px; font-weight: 600">{{tab.label}}</span>
</button>'''

BAR_STYLE = 'background: rgba(255,255,255,0.92); border: 1px solid #E5E1D8; box-shadow: 0 8px 24px rgba(25,22,20,0.10)'

# C：系統分頁列照舊三格，上面多一條記一筆。
BOTTOM_C = '''
<button style="position: absolute; left: 20px; right: 20px; bottom: 104px; height: 56px; border-radius: 28px; background: #8B5A71; color: #FFFFFF; font-size: 19px; font-weight: 600; display: flex; align-items: center; justify-content: center; gap: 8px; box-shadow: 0 8px 20px rgba(116,72,93,0.28)">
<svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg>
記一筆
</button>
<div style="position: absolute; left: 20px; right: 20px; bottom: 28px; height: 64px; border-radius: 32px; padding: 4px; box-sizing: border-box; display: flex; gap: 4px; ''' + BAR_STYLE + '''">
<sc-for list="{{tabs}}" as="tab" hint-placeholder-count="3">
''' + TAB + '''
</sc-for>
</div>
'''

# A：分頁列中間一顆凸出來的大圓鈕，兩邊各兩格。
BOTTOM_A = '''
<div style="position: absolute; left: 20px; right: 20px; bottom: 28px; height: 64px; border-radius: 32px; padding: 4px; box-sizing: border-box; display: flex; gap: 4px; ''' + BAR_STYLE + '''">
<sc-for list="{{tabs}}" as="tab" hint-placeholder-count="5">
<sc-if value="{{tab.gap}}" hint-placeholder-val="{{false}}"><div style="width: 76px; flex-shrink: 0"></div></sc-if>
<sc-if value="{{tab.real}}" hint-placeholder-val="{{true}}">
''' + TAB + '''
</sc-if>
</sc-for>
</div>
<button aria-label="記一筆" style="position: absolute; left: 157px; bottom: 44px; width: 76px; height: 76px; border-radius: 38px; background: #8B5A71; border: 4px solid #F5F5F7; box-sizing: border-box; display: flex; flex-direction: column; align-items: center; justify-content: center; box-shadow: 0 8px 20px rgba(116,72,93,0.32)">
<svg aria-hidden="true" width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="#FFFFFF" stroke-width="2.5" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg>
</button>
'''

def tabs(items):
    out = []
    for label, icon, on in items:
        if label is None:
            out.append("{ gap: true, real: false }")
            continue
        bg = "'#F3E6EB'" if on else "'transparent'"
        color = "'#74485D'" if on else "'#1D1D1F'"
        out.append("{ real: true, gap: false, label: '%s', d: '%s', bg: %s, color: %s }" % (label, ICON[icon], bg, color))
    return '[' + ', '.join(out) + ']'

def make(name, title, bottom, tab_items, fade):
    html = HEAD.replace('@TITLE@', title).replace('@FADE@', str(fade)) + bottom + TAIL.replace('@TABS@', tabs(tab_items))
    io.open('project/' + name, 'w', encoding='utf-8', newline='\n').write(html)
    print(name, len(html))

make('NavC.dc.html', '記一筆 C：分頁列上面多一條記一筆', BOTTOM_C,
     [('明細', 'list', True), ('分析', 'chart', False), ('設定', 'gear', False)], 230)
make('NavA.dc.html', '記一筆 A：分頁列中間一顆大圓鈕', BOTTOM_A,
     [('明細', 'list', True), ('分析', 'chart', False), (None, None, False), ('成就', 'trophy', False), ('設定', 'gear', False)], 170)
