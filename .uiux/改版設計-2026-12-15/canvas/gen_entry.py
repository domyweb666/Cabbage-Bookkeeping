# 產生「記一筆新版」兩張畫板：Entry（備註在上面、分類上色）與 EntryNote（打備註時跳出以前記過的）。
# 用法：在 canvas 資料夾跑 python gen_entry.py
#
# 高度（整張 844，視窗從 54 開始，下面寫的是視窗內的 top）：
#   Entry     導覽列 0–56｜白卡 64–181（68＋1＋48）｜分類那排 185–229｜分類格 229–456（227）
#             ｜日期列 468–512｜鍵盤 524–756（52×4＋8×3）｜離底 34
#   EntryNote 導覽列 0–56｜白卡 64–181｜建議膠囊 193–229｜分類那排 233–277｜分類格 277–504
#             ｜系統鍵盤 454–790（整張的 508 起，高 336）
import io, json

I = {
    'food': 'M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M16 3c-1.7 1-2.5 3-2.5 5.5S14.5 12 16 12.5V21',
    'bus': 'M6 4h12a2 2 0 0 1 2 2v11H4V6a2 2 0 0 1 2-2zM4 11h16M7 17v2M17 17v2M8 14h.01M16 14h.01',
    'bag': 'M6 8h12l1 12H5L6 8zM9 8V6a3 3 0 0 1 6 0v2',
    'basket': 'M4 10h16l-1.500 9h-13L4 10zM8 10l3-6M16 10l-3-6M9 13v3M12 13v3M15 13v3',
    'home': 'M4 11l8-7 8 7M6 10v10h12V10M10 20v-6h4v6',
    'medic': 'M5 4h14a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zM12 8v8M8 12h8',
    'music': 'M9 18V5l10-2v13M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0zM19 16a3 3 0 1 1-6 0 3 3 0 0 1 6 0z',
    'book': 'M12 6c-2-1.500-5-2-8-2v14c3 0 6 .500 8 2 2-1.500 5-2 8-2V4c-3 0-6 .500-8 2zM12 6v14',
    'plane': 'M3 13l18-7-6 15-3-6-9-2z',
    'gift': 'M4 9h16v4H4V9zM6 13v7h12v-7M12 9v11M12 9c-1.500-3-5-4-5-1.500S10 9 12 9zM12 9c1.500-3 5-4 5-1.500S14 9 12 9z',
    'dots': 'M6 12h.01M12 12h.01M18 12h.01',
    'case': 'M4 8h16v11H4V8zM9 8V6a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2M4 13h16',
    'phone': 'M8 3h8a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zM11 18h2',
}

EAT = ('#A65F45', '#F6EAE5')
MOVE = ('#4B6C8F', '#E7EDF4')
HOME = ('#7A6A3A', '#F0EDE2')
SHOP = ('#6F5F8F', '#ECE9F3')
HEAL = ('#2F7A78', '#E3F0EF')
PLAY = ('#A8506B', '#F6E8ED')
WORK = ('#4F7A45', '#E8F0E6')
ETC = ('#66666D', '#ECECEE')

CATS = [('飲食', 'food', EAT), ('交通', 'bus', MOVE), ('購物', 'bag', SHOP), ('日用', 'basket', HOME),
        ('居住', 'home', HOME), ('醫療', 'medic', HEAL), ('娛樂', 'music', PLAY), ('學習', 'book', WORK),
        ('旅行', 'plane', PLAY), ('人情', 'gift', PLAY), ('其他', 'dots', ETC), ('辦公', 'case', WORK),
        ('通訊', 'phone', HOME)]

SVG = '<svg aria-hidden="true" width="@S@" height="@S@" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="@D@"/></svg>'

def svg(d, size):
    return SVG.replace('@S@', str(size)).replace('@D@', d)

PEN = svg('M4 20l1-4L16 5l3 3L8 19l-4 1zM14 7l3 3', 20)
CLEAR = svg('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM9 9l6 6M15 9l-6 6', 20)
SCAN = svg('M4 8V5a1 1 0 0 1 1-1h3M16 4h3a1 1 0 0 1 1 1v3M20 16v3a1 1 0 0 1-1 1h-3M8 20H5a1 1 0 0 1-1-1v-3M9 9h6v6H9z', 24)
BACK = svg('M9 5h10a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H9l-6-7 6-7zM12 9.500l5 5M17 9.500l-5 5', 26)
CHECK = svg('M5 12.500l4.500 4.500L19 7.500', 16)
GLOBE = svg('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3 12h18M12 3c2.500 2.500 3.500 5.500 3.500 9s-1 6.500-3.500 9c-2.500-2.500-3.500-5.500-3.500-9s1-6.500 3.500-9z', 26)
MIC = svg('M12 3a3 3 0 0 0-3 3v5a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM6 11a6 6 0 0 0 12 0M12 17v4', 26)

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
<div class="p" style="width: 390px; height: 844px; box-sizing: border-box; position: relative; overflow: hidden; background: #BDBBC0">
<div style="position: absolute; left: 0; right: 0; top: 54px; bottom: 0; background: #F5F5F7; border-radius: 28px 28px 0 0; overflow: hidden">

<div style="position: absolute; left: 0; right: 0; top: 0; height: 56px; display: flex; align-items: center; justify-content: space-between; padding: 0 20px">
<button style="min-width: 44px; height: 44px; font-size: 17px; color: #8B5A71; text-align: left">取消</button>
<div style="position: absolute; left: 115px; top: 10px; width: 160px; height: 36px; border-radius: 18px; background: #E5E5EA; padding: 3px; box-sizing: border-box; display: flex">
<button style="flex: 1; border-radius: 15px; background: #FFFFFF; font-size: 15px; font-weight: 600">支出</button>
<button style="flex: 1; border-radius: 15px; font-size: 15px; color: #66666D">收入</button>
</div>
@NAVRIGHT@
</div>
'''

TAIL = '''
</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":390,"height":844}}'>
class Component extends DCLogic {
renderVals() {
return { @DATA@ };
}
}
</script>
</body>
</html>
'''

NAV_SCAN = '<button aria-label="掃發票" style="width: 44px; height: 44px; display: flex; align-items: center; justify-content: flex-end; color: #8B5A71">' + SCAN + '</button>'
NAV_DONE = '<button style="min-width: 44px; height: 44px; font-size: 17px; font-weight: 600; color: #8B5A71; text-align: right">完成</button>'

CARD_OPEN = '<div style="position: absolute; left: 20px; right: 20px; top: 64px; background: #FFFFFF; border-radius: 20px; padding: 0 16px">\n'

# 白卡：金額與分類一列（68）、備註一列（48）。筆放在 40 寬的格子裡，字才會跟上面的分類名稱對齊。
CARD_FILLED = CARD_OPEN + '''<div style="height: 68px; display: flex; align-items: center; gap: 12px">
<div style="width: 40px; height: 40px; border-radius: 12px; background: #A65F45; color: #FFFFFF; display: flex; align-items: center; justify-content: center; flex-shrink: 0">''' + svg(I['food'], 22) + '''</div>
<div style="flex: 1; font-size: 20px; line-height: 25px; font-weight: 600">飲食</div>
<div style="display: flex; align-items: baseline; gap: 4px">
<span style="font-size: 15px; line-height: 20px; color: #66666D">NT$</span>
<span class="num" style="font-size: 34px; line-height: 41px; font-weight: 700">156</span>
</div>
</div>
<div style="height: 48px; display: flex; align-items: center; gap: 12px; border-top: 1px solid #E5E1D8">
<div style="width: 40px; display: flex; justify-content: center; color: #8B5A71; flex-shrink: 0">''' + PEN + '''</div>
<div style="flex: 1; font-size: 17px; line-height: 22px">麥當勞</div>
<button aria-label="清掉備註" style="width: 44px; height: 44px; margin-right: -12px; display: flex; align-items: center; justify-content: center; color: #66666D">''' + CLEAR + '''</button>
</div>
</div>
'''

CARD_TYPING = CARD_OPEN + '''<div style="height: 68px; display: flex; align-items: center; gap: 12px">
<div style="width: 40px; height: 40px; border-radius: 12px; border: 1.5px dashed #66666D; box-sizing: border-box; flex-shrink: 0"></div>
<div style="flex: 1; font-size: 17px; line-height: 22px; color: #66666D">選分類</div>
<div style="display: flex; align-items: baseline; gap: 4px">
<span style="font-size: 15px; line-height: 20px; color: #66666D">NT$</span>
<span class="num" style="font-size: 34px; line-height: 41px; font-weight: 700; color: #66666D">0</span>
</div>
</div>
<div style="height: 48px; display: flex; align-items: center; gap: 12px; border-top: 1px solid #E5E1D8">
<div style="width: 40px; display: flex; justify-content: center; color: #8B5A71; flex-shrink: 0">''' + PEN + '''</div>
<div style="flex: 1; display: flex; align-items: center; gap: 2px; font-size: 17px; line-height: 22px">麥<span style="width: 2px; height: 22px; border-radius: 1px; background: #8B5A71"></span></div>
<button aria-label="清掉備註" style="width: 44px; height: 44px; margin-right: -12px; display: flex; align-items: center; justify-content: center; color: #66666D">''' + CLEAR + '''</button>
</div>
</div>
'''

# 建議膠囊：高 36，一顆 91 寬（四個字的 106），間距 8，第四顆從 332 排到 423，被右邊切掉。
CHIPS = '''
<div style="position: absolute; left: 0; right: 0; top: 193px; height: 36px; padding-left: 20px; display: flex; gap: 8px; overflow: hidden">
<sc-for list="{{hints}}" as="hint" hint-placeholder-count="4">
<button style="height: 36px; border-radius: 18px; padding: 0 16px 0 14px; background: {{hint.bg}}; color: {{hint.fg}}; display: flex; align-items: center; gap: 8px; flex-shrink: 0">
<span style="width: 8px; height: 8px; border-radius: 4px; background: {{hint.dot}}"></span>
<span style="font-size: 15px; line-height: 20px; font-weight: {{hint.weight}}; white-space: nowrap">{{hint.name}}</span>
</button>
</sc-for>
</div>
'''

# 分類格：一格 56 高（色塊 32＋6＋字 18），列距 12，卡內距 12。
# 卡片高 227＝12＋56×3＋12×2＋12＋第四列露出 11。
GRID = '''
<div style="position: absolute; left: 24px; right: 24px; top: @HEADTOP@px; height: 44px; display: flex; align-items: center; justify-content: space-between">
<div style="font-size: 15px; line-height: 20px; color: #66666D">分類</div>
<button style="min-width: 44px; height: 44px; font-size: 15px; color: #8B5A71; text-align: right">編輯</button>
</div>
<div style="position: absolute; left: 20px; right: 20px; top: @GRIDTOP@px; height: 227px; box-sizing: border-box; overflow: hidden; background: #FFFFFF; border-radius: 20px; padding: 12px; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); grid-auto-rows: 56px; align-content: start; gap: 12px 8px">
<sc-for list="{{cats}}" as="item" hint-placeholder-count="13">
<button style="height: 56px; display: flex; flex-direction: column; align-items: center; gap: 6px">
<span style="width: 48px; height: 32px; border-radius: 12px; background: {{item.bg}}; color: {{item.fg}}; display: flex; align-items: center; justify-content: center">
<svg aria-hidden="true" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{{item.d}}"/></svg>
</span>
<span style="font-size: 13px; line-height: 18px; font-weight: {{item.weight}}; white-space: nowrap">{{item.name}}</span>
</button>
</sc-for>
</div>
'''

# 日期列與數字鍵盤。左邊 6 欄格線：數字各佔 2 欄，「00」「0」各佔 3 欄。
PAD = '''
<div style="position: absolute; left: 20px; right: 20px; top: 468px; height: 44px; display: flex; align-items: center; justify-content: space-between">
<button class="num" style="height: 44px; border-radius: 22px; background: #FFFFFF; padding: 0 16px; font-size: 17px">12月15日 週二</button>
<button style="height: 44px; display: flex; align-items: center">
<span style="height: 36px; border-radius: 18px; background: #F3E6EB; color: #74485D; padding: 0 14px 0 12px; display: flex; align-items: center; gap: 6px; font-size: 15px; font-weight: 600">''' + CHECK + '''連續記帳</span>
</button>
</div>

<div style="position: absolute; left: 20px; right: 20px; top: 524px; height: 232px; display: flex; gap: 8px">
<div style="flex: 1; display: grid; grid-template-columns: repeat(6, minmax(0, 1fr)); grid-auto-rows: 52px; gap: 8px">
<sc-for list="{{keys}}" as="key" hint-placeholder-count="11">
<button class="num" style="grid-column: {{key.span}}; border-radius: 16px; background: #FFFFFF; font-size: 22px; font-weight: 500">{{key.t}}</button>
</sc-for>
</div>
<div style="width: 96px; flex-shrink: 0; display: flex; flex-direction: column; gap: 8px">
<button aria-label="刪掉一個數字" style="height: 112px; border-radius: 16px; background: #FFFFFF; display: flex; align-items: center; justify-content: center">''' + BACK + '''</button>
<button style="height: 112px; border-radius: 16px; background: #8B5A71; color: #FFFFFF; font-size: 20px; font-weight: 600">記下</button>
</div>
</div>
'''

# 系統鍵盤示意：整張的 508 起到底（高 336）。四排鍵各 44 高、排距 12，下面留給地球和麥克風。
KEYBOARD = '''
<div aria-hidden="true" style="position: absolute; left: 0; right: 0; bottom: 0; height: 336px; box-sizing: border-box; background: #D1D3D9; border-radius: 16px 16px 0 0; padding: 12px 4px 0; display: flex; flex-direction: column; gap: 12px">
<sc-for list="{{keyRows}}" as="line" hint-placeholder-count="3">
<div style="display: flex; gap: 6px">
<sc-for list="{{line.keys}}" as="k" hint-placeholder-count="10">
<div style="flex: 1; height: 44px; border-radius: 6px; background: {{k.bg}}; box-shadow: 0 1px 0 #9A9CA3"></div>
</sc-for>
</div>
</sc-for>
<div style="display: flex; gap: 6px">
<div style="width: 88px; height: 44px; border-radius: 6px; background: #ABB0BC; box-shadow: 0 1px 0 #9A9CA3"></div>
<div style="flex: 1; height: 44px; border-radius: 6px; background: #FFFFFF; box-shadow: 0 1px 0 #9A9CA3"></div>
<div style="width: 88px; height: 44px; border-radius: 6px; background: #ABB0BC; box-shadow: 0 1px 0 #9A9CA3"></div>
</div>
<div style="display: flex; justify-content: space-between; padding: 8px 24px 0; color: #50525A">''' + GLOBE + MIC + '''</div>
</div>
'''

def cats(picked):
    rows = []
    for name, icon, (color, soft) in CATS:
        on = name == picked
        rows.append({'name': name, 'd': I[icon], 'bg': color if on else soft,
                     'fg': '#FFFFFF' if on else color, 'weight': 600 if on else 400})
    return 'cats: ' + json.dumps(rows, ensure_ascii=False)

def keys():
    rows = [{'t': str(n), 'span': 'span 2'} for n in range(1, 10)]
    rows += [{'t': '00', 'span': 'span 3'}, {'t': '0', 'span': 'span 3'}]
    return 'keys: ' + json.dumps(rows, ensure_ascii=False)

def hints():
    # 麥香紅茶是在超市買的，所以記在日用；其他三個都是吃喝。
    src = [('麥當勞', EAT[0], True), ('麥味登', EAT[0], False), ('麥香紅茶', HOME[0], False), ('蕎麥麵', EAT[0], False)]
    rows = [{'name': n, 'dot': c, 'bg': '#F3E6EB' if top else '#FFFFFF',
             'fg': '#74485D' if top else '#1D1D1F', 'weight': 600 if top else 400} for n, c, top in src]
    return 'hints: ' + json.dumps(rows, ensure_ascii=False)

def key_rows():
    line = {'keys': [{'bg': '#FFFFFF'}] * 10}
    return 'keyRows: ' + json.dumps([line, line, line])

def grid(head_top):
    return GRID.replace('@HEADTOP@', str(head_top)).replace('@GRIDTOP@', str(head_top + 44))

def make(name, title, nav_right, body, data):
    html = HEAD.replace('@TITLE@', title).replace('@NAVRIGHT@', nav_right) + body + TAIL.replace('@DATA@', ',\n'.join(data))
    io.open('project/' + name, 'w', encoding='utf-8', newline='\n').write(html)
    print(name, len(html))

make('Entry.dc.html', '記一筆新版：備註在上面、分類上色', NAV_SCAN,
     CARD_FILLED + grid(185) + PAD, [cats('飲食'), keys()])
make('EntryNote.dc.html', '記一筆：打備註時跳出以前記過的', NAV_DONE,
     CARD_TYPING + CHIPS + grid(233) + KEYBOARD, [cats(None), hints(), key_rows()])
