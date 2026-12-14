# 產生「常用分類」A（圖示格子、放鬆）與 B（膠囊標籤）兩張畫板。
# 用法：在 canvas 資料夾跑 python gen_cat.py
import io, json

I = {
    'sun': 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M5 19l1.5-1.5M17.5 6.5L19 5',
    'sunrise': 'M4 18h16M7 18a5 5 0 0 1 10 0M12 6v4M5.5 11.5L7 13M18.500 11.500L17 13',
    'moon': 'M20 14A8 8 0 1 1 10 4a6 6 0 0 0 10 10z',
    'cup': 'M5 8h11v6a5 5 0 0 1-5 5h-1a5 5 0 0 1-5-5V8zM16 10h2a2 2 0 0 1 0 5h-2M8 3v2M12 3v2',
    'glass': 'M7 4h10l-1.5 16h-7L7 4zM7.5 9h9',
    'cake': 'M4 13h16v7H4v-7zM6 13v-3h12v3M12 10V7M12 5h.01',
    'leaf': 'M5 19c0-8 5-13 14-14 0 9-5 14-14 14zM5 19l7-7',
    'people': 'M9 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM3 20a6 6 0 0 1 12 0M17 11a3 3 0 1 0-1-5.8M17 14a6 6 0 0 1 4 6',
    'wine': 'M8 3h8l-.5 6a3.5 3.5 0 0 1-7 0L8 3zM12 13v7M9 20h6',
    'food': 'M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M16 3c-1.7 1-2.5 3-2.5 5.5S14.5 12 16 12.5V21',
    'fuel': 'M5 20V5a1 1 0 0 1 1-1h7a1 1 0 0 1 1 1v15M4 20h11M7 8h5M14 11h2a2 2 0 0 1 2 2v3a1.5 1.5 0 0 0 3 0V9l-3-3',
    'parking': 'M5 4h14a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zM10 17V7h3a3 3 0 0 1 0 6h-3',
    'bus': 'M6 4h12a2 2 0 0 1 2 2v11H4V6a2 2 0 0 1 2-2zM4 11h16M7 17v2M17 17v2M8 14h.01M16 14h.01',
    'car': 'M5 11l1.5-4.5A2 2 0 0 1 8.4 5h7.2a2 2 0 0 1 1.9 1.5L19 11M4 11h16a1 1 0 0 1 1 1v5H3v-5a1 1 0 0 1 1-1zM6 17v2M18 17v2M7 14h.01M17 14h.01',
    'train': 'M7 3h10a2 2 0 0 1 2 2v10a3 3 0 0 1-3 3H8a3 3 0 0 1-3-3V5a2 2 0 0 1 2-2zM5 10h14M9 14h.01M15 14h.01M8 18l-2 3M16 18l2 3',
    'plane': 'M3 13l18-7-6 15-3-6-9-2z',
    'tool': 'M15 5a4 4 0 0 0-4.6 5.4L4 17l3 3 6.4-6.600A4 4 0 0 0 19 9l-3 2-2-2 2-3z',
    'key': 'M14 10a4 4 0 1 0-3.500 4L8 16.500V19h2.500v-2H13v-2.500l1.500-1.500',
    'drop': 'M12 3c3 4 6 7 6 11a6 6 0 0 1-12 0c0-4 3-7 6-11z',
    'bolt': 'M13 3L5 13h6l-1 8 8-10h-6l1-8z',
    'flame': 'M12 3c1 4 5 5 5 10a5 5 0 0 1-10 0c0-2 1-3 2-4 0 2 1 3 2 3 0-3-1-5 1-9z',
    'wifi': 'M4 9a12 12 0 0 1 16 0M7 12.500a7.500 7.500 0 0 1 10 0M10 16a3 3 0 0 1 4 0M12 19h.01',
    'phone': 'M8 3h8a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1zM11 18h2',
    'sofa': 'M5 11V8a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v3M3 12a2 2 0 0 1 4 0v3h10v-3a2 2 0 0 1 4 0v5H3v-5zM6 17v2M18 17v2',
    'bag': 'M6 8h12l1 12H5L6 8zM9 8V6a3 3 0 0 1 6 0v2',
    'shirt': 'M8 4l4 2 4-2 4 3-2 3-2-1v11H8V9L6 10 4 7l4-3z',
    'basket': 'M4 10h16l-1.500 9h-13L4 10zM8 10l3-6M16 10l-3-6M9 13v3M12 13v3M15 13v3',
    'spark': 'M12 3l2 6 6 2-6 2-2 6-2-6-6-2 6-2 2-6z',
    'check': 'M5 12.500l4.500 4.500L19 7.500',
}

GROUPS = [
    ('吃喝', '#A65F45', '#F6EAE5', [('早餐', 'sunrise', 1), ('午餐', 'sun', 1), ('晚餐', 'food', 1), ('宵夜', 'moon', 0), ('飲料', 'glass', 1),
                                    ('咖啡', 'cup', 1), ('點心', 'cake', 0), ('食材', 'leaf', 0), ('聚餐', 'people', 0), ('酒', 'wine', 0)]),
    ('交通', '#4B6C8F', '#E7EDF4', [('油錢', 'fuel', 1), ('停車', 'parking', 1), ('大眾運輸', 'bus', 1), ('計程車', 'car', 0),
                                    ('高鐵火車', 'train', 0), ('機票', 'plane', 0), ('保養維修', 'tool', 0)]),
    ('住家', '#7A6A3A', '#F0EDE2', [('房租', 'key', 1), ('水費', 'drop', 1), ('電費', 'bolt', 1), ('瓦斯', 'flame', 0),
                                    ('網路', 'wifi', 0), ('電話費', 'phone', 1), ('家具', 'sofa', 0)]),
    ('購物', '#6F5F8F', '#ECE9F3', [('日用品', 'basket', 1), ('衣服', 'shirt', 1), ('3C', 'phone', 0), ('保養', 'spark', 0), ('網購', 'bag', 0)]),
]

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
</style>
</helmet>
<div class="p" style="width: 390px; height: 844px; box-sizing: border-box; position: relative; overflow: hidden; background: #BDBBC0">
<div style="position: absolute; left: 0; right: 0; top: 54px; bottom: 0; background: #F5F5F7; border-radius: 28px 28px 0 0; overflow: hidden; display: flex; flex-direction: column">

<div style="height: 56px; flex-shrink: 0; position: relative; display: flex; align-items: center; justify-content: flex-end; padding: 0 20px">
<div style="position: absolute; left: 90px; right: 90px; text-align: center; font-size: 17px; font-weight: 600">常用分類</div>
<button style="min-width: 44px; height: 44px; font-size: 17px; font-weight: 600; color: #8B5A71">完成</button>
</div>

<div style="flex-shrink: 0; margin: 4px 20px 0; height: 36px; border-radius: 18px; background: #E5E5EA; padding: 3px; box-sizing: border-box; display: flex">
<button style="flex: 1; border-radius: 15px; background: #FFFFFF; font-size: 15px; font-weight: 600">支出</button>
<button style="flex: 1; border-radius: 15px; font-size: 15px; color: #66666D">收入</button>
</div>
<div style="flex-shrink: 0; margin: 12px 24px 4px; font-size: 13px; line-height: 18px; color: #66666D">深色的會出現在記一筆，點一下放進去或拿出來。按住可以改名字和圖示。</div>

<div style="flex: 1; min-height: 0; overflow: hidden; padding: 0 20px; display: flex; flex-direction: column; gap: @GROUPGAP@px">
'''

TAIL = '''
</div>
</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":390,"height":844}}'>
class Component extends DCLogic {
renderVals() {
return { groups: @DATA@ };
}
}
</script>
</body>
</html>
'''

GROUP_HEAD = '''<div style="display: flex; align-items: center; gap: 8px; padding: 12px 4px 8px">
<div style="width: 10px; height: 10px; border-radius: 5px; background: {{group.color}}"></div>
<div style="font-size: 15px; line-height: 20px; font-weight: 600; color: {{group.color}}">{{group.name}}</div>
<div style="font-size: 13px; line-height: 18px; color: #66666D">{{group.count}}</div>
</div>'''

# A：圖示格子。一格 72 高，列距 16，卡片內距 16。
BODY_A = '''<sc-for list="{{groups}}" as="group" hint-placeholder-count="3">
<div>
''' + GROUP_HEAD + '''
<div style="background: #FFFFFF; border-radius: 20px; padding: 16px 12px; display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 16px 8px">
<sc-for list="{{group.items}}" as="item" hint-placeholder-count="8">
<button style="display: flex; flex-direction: column; align-items: center; gap: 6px; min-height: 72px">
<span style="width: 48px; height: 48px; border-radius: 15px; background: {{item.bg}}; color: {{item.fg}}; display: flex; align-items: center; justify-content: center">
<svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{{item.d}}"/></svg>
</span>
<span style="font-size: 13px; line-height: 18px; font-weight: {{item.weight}}; white-space: nowrap">{{item.name}}</span>
</button>
</sc-for>
</div>
</div>
</sc-for>'''

# B：膠囊標籤。一顆 40 高（觸控補到 44），間距 8。
BODY_B = '''<sc-for list="{{groups}}" as="group" hint-placeholder-count="4">
<div>
''' + GROUP_HEAD + '''
<div style="background: #FFFFFF; border-radius: 20px; padding: 14px; display: flex; flex-wrap: wrap; gap: 8px">
<sc-for list="{{group.items}}" as="item" hint-placeholder-count="8">
<button style="height: 40px; border-radius: 20px; padding: 0 14px 0 10px; background: {{item.bg}}; color: {{item.fg}}; display: flex; align-items: center; gap: 6px">
<svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{{item.d}}"/></svg>
<span style="font-size: 15px; line-height: 20px; font-weight: {{item.weight}}; white-space: nowrap">{{item.name}}</span>
</button>
</sc-for>
</div>
</div>
</sc-for>'''

def data():
    out = []
    for name, color, soft, items in GROUPS:
        rows = []
        for label, icon, on in items:
            rows.append({'name': label, 'd': I[icon], 'bg': color if on else soft,
                         'fg': '#FFFFFF' if on else color, 'weight': 600 if on else 400})
        picked = sum(1 for it in items if it[2])
        out.append({'name': name, 'color': color, 'count': '放了 %d 個' % picked, 'items': rows})
    return json.dumps(out, ensure_ascii=False)

def make(name, title, body, gap):
    html = HEAD.replace('@TITLE@', title).replace('@GROUPGAP@', str(gap)) + body + TAIL.replace('@DATA@', data())
    io.open('project/' + name, 'w', encoding='utf-8', newline='\n').write(html)
    print(name, len(html))

make('CatA.dc.html', '常用分類 A：圖示格子，放鬆', BODY_A, 4)
make('CatB.dc.html', '常用分類 B：膠囊標籤', BODY_B, 4)
