import io, json
CHIP = "position: absolute; left: {l}px; top: {t}px; padding: 3px 8px; background: #FFFDF6; border: 2px solid #2A243A; border-radius: 4px; font-size: 13px; font-weight: 700; color: #2A243A; line-height: 18px; white-space: nowrap"
def chip(l, t, text, sub=None, warn=False):
    s = '<div style="' + CHIP.format(l=l, t=t) + '">' + text
    if sub:
        s += ' <span style="font-weight: 500; color: ' + ('#A3430F' if warn else '#4A4458') + '">' + sub + '</span>'
    return s + '</div>'
HUD = '''<div style="position: absolute; left: 12px; top: 12px; right: 12px; display: flex; align-items: center; gap: 8px">
<a href="#" aria-label="回明細" style="width: 44px; height: 44px; display: flex; align-items: center; justify-content: center; background: #FFFDF6; border: 2px solid #2A243A; border-radius: 22px"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="#2A243A" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M11 3 5 9l6 6"/></svg></a>
<div style="display: flex; gap: 6px; padding: 5px 10px; background: #FFFDF6; border: 2px solid #2A243A; border-radius: 6px; font-size: 13px; font-weight: 700; color: #2A243A">
<span>飼料 66</span><span style="color: #8A8494">|</span><span>珍珠 20</span><span style="color: #8A8494">|</span><span style="color: #2E6B3E">本週已對帳</span>
</div>
</div>'''
BOTTOM = '''<div style="position: absolute; left: 16px; right: 16px; bottom: 16px; display: flex; gap: 12px">
<button style="flex: 1; height: 50px; background: #FFFDF6; border: 2px solid #2A243A; border-radius: 8px; font-size: 16px; font-weight: 700; color: #2A243A; font-family: inherit">調缸</button>
<button style="flex: 2; height: 50px; background: #7A3F5E; border: 2px solid #2A243A; border-radius: 8px; font-size: 16px; font-weight: 700; color: #FFFFFF; font-family: inherit">記一筆</button>
</div>'''
def page(title, img, h, body, top=0):
    return f'''<!doctype html>
<html lang="zh-Hant">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<style>
body{{margin:0}}
a{{color:#2A243A}}a:hover{{color:#7A3F5E}}
.px{{image-rendering:pixelated}}
</style>
</helmet>
<div style="position: relative; width: 390px; height: 844px; overflow: hidden; background: #101C3A; font-family: 'PingFang TC', 'Noto Sans TC', 'Microsoft JhengHei', system-ui, sans-serif">
<img class="px" src="{img}" alt="" style="position: absolute; left: 0; top: {top}px; width: 390px; height: {h}px; display: block">
{body}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":390,"height":844}}}}'>
class Component extends DCLogic {{
renderVals() {{
return {{}};
}}
}}
</script>
</body>
</html>
'''
A = HUD + "\n" + "\n".join([
 chip(84, 100, "造景店"), chip(262, 74, "圖鑑", "11／18"), chip(270, 116, "訪客", "節制河豚"),
 chip(18, 251, "飲食", "快滿了，剩 580", warn=True), chip(222, 283, "交通", "還能花 1,240"),
 chip(14, 415, "日用", "還能花 2,060"), chip(240, 378, "娛樂", "訂預算就開"),
 chip(118, 478, "固定支出", "這個月 3 筆"),
 chip(196, 664, "存錢", "潛到 25%"), chip(150, 742, "50% 再往下", None),
]) + "\n" + BOTTOM
B = HUD + "\n" + "\n".join([
 chip(250, 96, "圖鑑", "11／18"), chip(8, 160, "造景店"),
 chip(36, 268, "飲食", "快滿了，剩 580", warn=True), chip(204, 346, "交通", "還能花 1,240"),
 chip(64, 440, "日用", "還能花 2,060"), chip(214, 524, "娛樂", "訂預算就開"),
 chip(250, 398, "訪客", "節制河豚"),
 chip(96, 628, "固定支出", "這個月 3 筆"), chip(256, 706, "存錢", "潛到 25%"),
]) + "\n" + BOTTOM
T = '''<div style="position: absolute; left: 0; top: 0; right: 0; height: 152px; background: #FFFDF6; border-bottom: 2px solid #2A243A; box-sizing: border-box; padding: 12px 16px; display: flex; flex-direction: column; gap: 10px">
<div style="display: flex; align-items: center; gap: 10px">
<a href="MapA.dc.html" aria-label="回地圖" style="width: 44px; height: 44px; display: flex; align-items: center; justify-content: center; border: 2px solid #2A243A; border-radius: 22px"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="#2A243A" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M11 3 5 9l6 6"/></svg></a>
<h1 style="margin: 0; font-size: 20px; color: #2A243A">飲食缸</h1>
<span style="margin-left: auto; padding: 3px 8px; border: 2px solid #A3430F; border-radius: 4px; font-size: 13px; font-weight: 700; color: #A3430F">快滿了</span>
</div>
<div style="display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 8px">
<div><div style="font-size: 12px; color: #4A4458">這個月預算</div><div style="font-size: 20px; font-weight: 700; color: #2A243A">8,000</div></div>
<div><div style="font-size: 12px; color: #4A4458">已經花</div><div style="font-size: 20px; font-weight: 700; color: #2A243A">7,420</div></div>
<div><div style="font-size: 12px; color: #4A4458">還能花</div><div style="font-size: 20px; font-weight: 700; color: #A3430F">580</div></div>
</div>
</div>
''' + chip(40, 392, "午餐", "180 · 12/21") + '''
<div style="position: absolute; left: 16px; right: 16px; top: 756px; font-size: 13px; color: #C9D3EA; text-align: center">點一條魚看那一筆。魚游到邊上會轉身。</div>
''' + BOTTOM 
io.open("project/MapA.dc.html","w",encoding="utf-8",newline="").write(page("A 往下潛的海","/_blob/8bc74999c835c73de9ba84768a9be59e",844,A))
io.open("project/MapB.dc.html","w",encoding="utf-8",newline="").write(page("B 俯視海灣","/_blob/3943db3825559ab468604d693724fbd1",844,B))
io.open("project/TankInside.dc.html","w",encoding="utf-8",newline="").write(page("點進一座缸","/_blob/d84824b8573dd9da9f6f63cb7f6a29fa",600,T,top=152))
canvas = {"v":3,"createdOnFiles":{"v":1,"at":"2026-12-22T05:10:00Z"},"title":"白菜水族館地圖 A／B","launch":{"view":"canvas"},"pages":[],
 "boards":{"MapA.dc.html":{"x":0,"y":0,"w":390,"h":844,"title":"A 往下潛的海"},
           "MapB.dc.html":{"x":470,"y":0,"w":390,"h":844,"title":"B 俯視海灣"},
           "TankInside.dc.html":{"x":940,"y":0,"w":390,"h":844,"title":"點進一座缸（A、B 共用）"}},
 "order":["MapA.dc.html","MapB.dc.html","TankInside.dc.html"],
 "notes":{
  "t":{"x":0,"y":-300,"text":"水族館地圖：A 和 B","kind":"title1","maxW":1330},
  "na":{"x":0,"y":920,"w":390,"text":"A：從海面往下潛。缸是側面的，在地圖上就看得到魚在游、哪一缸快滿。越往下越深，存錢存到哪亮到哪。往下捲就是下潛。","fill":"teal"},
  "nb":{"x":470,"y":920,"w":390,"text":"B：從上往下看一個海灣，每一缸是一個潟湖。比較像地圖，但魚只剩小點，看不出種類；深海只能畫成一個洞。","fill":"orange"},
  "nc":{"x":940,"y":920,"w":390,"text":"點任何一缸進來都是這一頁。魚的大小、轉身用試作的 24 方向圖。數字是示意。","fill":"gray"}},
 "designSystems":[]}
io.open("project/canvas.json","w",encoding="utf-8",newline="").write(json.dumps(canvas,ensure_ascii=False,indent=1))
