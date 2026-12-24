"""成就貼紙定稿的共用零件。畫布 512×512。多米 2026-12-24 選甲（平面貼紙），魚照定案 logo 的造型加笑臉。
每張貼紙登記一次：add('R02', sil, art, t)。
  sil = 外形（一串沒有填色的 path/rect/circle），白框和灰色虛線都從它長出來，要包住整個 art
  art = 有顏色的圖；t = 整張的 transform（讓白框留在 512 裡）
產出 Achievement-<id>.png（拿到）和 Achievement-<id>-locked.png（沒拿到，灰，從同一張圖自動做）。"""
import io, os, subprocess, sys
import numpy as np
from PIL import Image, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = f'{HERE}/final'
CH = 'C:/Program Files/Google/Chrome/Application/chrome.exe'
# 色票：只用這些。T 深藍綠 M 中藍綠 B 水藍 L 淺水 / G 金 O 暗金 Y 亮金 / F 橘鰭 D 深橘 / W 米白 K 墨 C 珊瑚紅
T, M, B, L = '#1C7583', '#2F8F96', '#6CC6CF', '#CFEFF1'
G, O, Y = '#F2A516', '#D99A12', '#FFC83A'
F, D = '#FF7A2F', '#D9541A'
W, K, C = '#FFF9EA', '#0A2C38', '#E9694B'
WHITE = '#FFFFFF'

def p(d, f=None, x=''): return f'<path d="{d}"' + (f' fill="{f}"' if f else '') + f'{x}/>'
def c(x, y, r, f=None): return f'<circle cx="{x}" cy="{y}" r="{r}"' + (f' fill="{f}"' if f else '') + '/>'
def r(x, y, w, h, q, f=None): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{q}"' + (f' fill="{f}"' if f else '') + '/>'
def g(s, t='', x=''): return '<g' + (f' transform="{t}"' if t else '') + f'{x}>{s}</g>'
def line(d, col, w): return p(d, 'none', f' stroke="{col}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"')

# logo 的魚，原稿是 1024 座標，中心約 (510,520)，寬 860 高 790，臉朝左
_TAIL = 'M650 530C745 470 775 330 885 292C945 272 974 318 954 372C934 428 898 478 898 530C898 582 934 632 954 688C974 742 945 788 885 768C775 730 745 590 650 530Z'
_DOR = 'M270 330C300 190 440 104 590 126C644 134 656 172 632 212C606 256 606 300 640 370Z'
_BEL = 'M440 800C470 860 530 912 590 906C626 902 632 872 616 842C600 812 596 790 604 752Z'
def _at(s, x, y, w, rot, flip):
    k = w/860
    return g(s, f'translate({x} {y}) rotate({rot}) scale({-k if flip else k} {k}) translate(-510 -520)')
def fish(x, y, w, rot=0, flip=False, slot=True, smile=True, pal=None):
    """中心 (x,y)、寬 w 的 logo 魚。flip=True 臉朝右。小於 150 寬請 slot=False。pal 換色：(邊, 身, 鰭, 深鰭)"""
    a, b, fin, dk = pal or (G, Y, F, D)
    s = p(_TAIL, fin) + p('M700 545C790 552 850 548 898 530C898 582 934 632 954 688C974 742 945 788 885 768C775 730 755 610 700 545Z', dk)
    s += p(_DOR, fin) + p(_BEL, dk) + c(410, 530, 304, a) + c(410, 530, 237, b)
    if slot: s += r(440, 372, 132, 316, 50, a) + r(482, 414, 48, 232, 24, K)
    s += c(286, 478, 44, K) + c(273, 463, 14, WHITE)
    if smile: s += line('M206 588C222 626 276 634 298 606', K, 24)
    return _at(s, x, y, w, rot, flip)
def fish_sil(x, y, w, rot=0, flip=False):
    """同一條魚的外形，給 sil 用"""
    return _at(p(_TAIL) + p(_DOR) + p(_BEL) + c(410, 530, 304), x, y, w, rot, flip)
def coin(x, y, q, slot=True):
    return c(x, y, q, G) + c(x, y, q*.78, Y) + (r(x-q*.1, y-q*.42, q*.2, q*.84, q*.1, G) if slot else '')

S = {}
def add(id_, sil, art, t=''): S[id_] = (sil, art, t)
def svg(s): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">{s}</svg>'
EVEN = '<style>.e *{vector-effect:non-scaling-stroke}</style>'   # 縮小過的外形，白框和虛線也要一樣粗
def full(id_):
    sil, art, t = S[id_]
    ring = lambda col, w, dy=0: g(sil, f'translate(0 {dy})' if dy else '', f' fill="{col}" stroke="{col}" stroke-width="{w}" stroke-linejoin="round" class="e"')
    return svg(EVEN + g(ring('#C9D3D6', 50, 5) + ring(WHITE, 42) + art, t))
def _shots(items, z=512):
    """一次開一頁拍好幾張：items = [svg]，回傳 [RGBA]"""
    n = len(items); f = f'{OUT}/_t{os.getpid()}.html'; q = f + '.png'
    io.open(f, 'w', encoding='utf-8').write(f'<style>*{{margin:0}}svg{{display:block;width:{z}px;height:{z}px}}</style>' + ''.join(items))
    subprocess.run([CH, '--headless=new', '--hide-scrollbars', '--force-device-scale-factor=1', '--default-background-color=00000000', f'--window-size={z},{z*n}', f'--screenshot={q}', 'file:///' + f.replace(os.sep, '/')], stderr=subprocess.DEVNULL, timeout=90)
    im = Image.open(q).convert('RGBA'); im.load(); os.remove(f); os.remove(q)
    return [im.crop((0, z*i, z, z*(i+1))) for i in range(n)]
def _grey(art, dash, fill):
    """深的地方濃、淺的地方淡，都是同一個灰，外面一圈虛線"""
    a = np.asarray(art).astype(float); lum = (a[..., 0]*.299 + a[..., 1]*.587 + a[..., 2]*.114)/255
    d = np.asarray(dash).astype(float)[..., 3]/255
    d[np.asarray(fill.getchannel('A').filter(ImageFilter.MinFilter(13))) > 128] = 0   # 外形由好幾塊拼成時，裡面的虛線不要
    al = np.maximum(a[..., 3]/255*(.18 + .62*(1-lum)), d*.95)
    o = np.zeros_like(a); o[..., :3] = (0x87, 0x94, 0xA0); o[..., 3] = al*255
    return Image.fromarray(o.round().astype('uint8'), 'RGBA')
def build(ids=None, sheet=None, _fit=False):
    again = False
    ids = ids or list(S); os.makedirs(OUT, exist_ok=True); todo = []
    for i in ids:
        sil, art, t = S[i]
        todo += [full(i), svg(g(art, t)), svg(EVEN + g(g(sil, '', ' class="e" fill="none" stroke="#8794A0" stroke-width="10" stroke-dasharray="26 18" stroke-linecap="round" stroke-linejoin="round"'), t)), svg(g(sil, t))]
    im = []
    for k in range(0, len(todo), 12): im += _shots(todo[k:k+12])
    done = {}
    for n, i in enumerate(ids):
        a, b, d, e = im[n*4:n*4+4]; b = _grey(b, d, e)
        box = a.getbbox()
        if box[0] < 3 or box[1] < 3 or box[2] > 509 or box[3] > 509:
            if _fit: print('!! 縮過還是碰到畫布邊', i, box)
            else: S[i] = (S[i][0], S[i][1], 'translate(256 256) scale(.95) translate(-256 -256) ' + S[i][2]); print('自動縮小', i); again = True
        io.open(f'{OUT}/{i}.svg', 'w', encoding='utf-8').write(full(i))
        a.resize((432, 432), Image.LANCZOS).save(f'{OUT}/Achievement-{i}.png', optimize=True)
        b.resize((432, 432), Image.LANCZOS).save(f'{OUT}/Achievement-{i}-locked.png', optimize=True)
        done[i] = (a, b)
    if again: return build(ids, sheet, True)
    # 對照圖：每個一塊，左淺底右深底；上排拿到 144/72/44，下排沒拿到
    cols = 3; cw, ch = 580, 330; rows = -(-len(ids)//cols)
    sh = Image.new('RGB', (cols*cw, rows*ch), '#EDEFF1')
    from PIL import ImageDraw; dr = ImageDraw.Draw(sh)
    for n, i in enumerate(ids):
        X, Y0 = n % cols*cw, n//cols*ch; dr.text((X+8, Y0+4), i, fill='#000')
        for q, bgc in ((0, '#FFFFFF'), (1, '#1C1C1E')):
            x0 = X+8+q*284; dr.rectangle((x0, Y0+18, x0+280, Y0+ch-6), fill=bgc)
            for row, pic in enumerate(done[i]):
                x = x0+6
                for z in (144, 72, 44):
                    zz = z if row == 0 else round(z*.78)
                    q2 = pic.resize((zz, zz), Image.LANCZOS); sh.paste(q2, (x, Y0+22+row*150), q2); x += z+4
    sheet = sheet or f'{OUT}/sheet.png'; sh.save(sheet); print(sheet, sh.size)
