"""日子類六張加兩張：D01–D06、S05 留一手、S06 潛到海底。"""
import math, re
import lib
from lib import *

def star(x, y, R, f=None, k=.52):
    """圓角星。f=None 給 sil 用"""
    a = [(x + (R if i % 2 == 0 else R*k)*math.sin(i*math.pi/5), y - (R if i % 2 == 0 else R*k)*math.cos(i*math.pi/5)) for i in range(10)]
    d = 'M' + 'L'.join(f'{u:.1f} {v:.1f}' for u, v in a) + 'Z'
    return p(d, f, f' stroke="{f}" stroke-width="{R*.3:.0f}" stroke-linejoin="round"' if f else '')
HEART = 'M0 60C-90 0 -78 -62 -36 -62C-14 -62 -4 -48 0 -36C4 -48 14 -62 36 -62C78 -62 90 0 0 60Z'
def heart(x, y, s, f=None, rot=0): return g(p(HEART, f), f'translate({x} {y}) rotate({rot}) scale({s})')
def bake(d, x, y, k, rot=0, ox=0, oy=0):
    """把縮放直接算進座標（只吃 M/C/Z），白框才不會跟著縮放變粗變細"""
    a = math.radians(rot); u, v = math.cos(a)*k, math.sin(a)*k
    def q(m):
        X, Y0 = float(m[1])-ox, float(m[2])-oy
        return f'{x+X*u-Y0*v:.1f} {y+X*v+Y0*u:.1f}'
    return p(re.sub(r'(-?[\d.]+) (-?[\d.]+)', q, d))
def fsil(x, y, w, rot=0):
    """跟 lib 的 fish_sil 同一個外形，白框固定粗細"""
    k = w/860; a = math.radians(rot); X, Y0 = -100*k, 10*k
    return ''.join(bake(d, x, y, k, rot, 510, 520) for d in (lib._TAIL, lib._DOR, lib._BEL)) + c(round(x+X*math.cos(a)-Y0*math.sin(a), 1), round(y+X*math.sin(a)+Y0*math.cos(a), 1), round(304*k, 1))
def tint(s, f): return g(s, '', f' fill="{f}"')
# 胸鰭當手：根部在 (0,0)，往上張開三瓣
HAND = 'M-20 6C-34 -34 -62 -62 -60 -92C-58 -112 -34 -114 -24 -98C-24 -124 14 -128 18 -100C30 -114 54 -106 52 -84C50 -54 26 -34 20 6C14 24 -14 24 -20 6Z'
def hand(x, y, s, rot, f=None): return g(p(HAND, f), f'translate({x} {y}) rotate({rot}) scale({s})')

# D01 集點卡：六個章，第七個是魚自己
card = r(44, 76, 424, 350, 36)
dots = [(106, 216), (206, 216), (306, 216), (406, 216), (106, 336), (206, 336)]
add('D01', card + fsil(372, 354, 216),
    r(44, 76, 424, 350, 36, W) + p('M44 150V112Q44 76 80 76H432Q468 76 468 112V150Z', T) + r(84, 102, 150, 22, 11, L)
    + ''.join(c(x, y, 41, C) + tint(fish_sil(x, y, 56), W) for x, y in dots) + fish(372, 354, 216), 'translate(3 5) rotate(-6 256 256) scale(.95)')

# D02 揮手：鰭從身體後面舉起來，外面兩道弧
def arc(R, a0, a1, x=104, y=334):
    q = lambda a: f'{x+R*math.sin(math.radians(a)):.1f} {y-R*math.cos(math.radians(a)):.1f}'
    return f'M{q(a0)}A{R} {R} 0 0 1 {q(a1)}'
arcs = [arc(144, -36, 4), arc(178, -32, 0)]
arm = 'M210 376C164 384 122 366 104 332'
add('D02', fsil(322, 290, 350, 6) + bake(HAND, 104, 334, 1, -14) + p(arm) + ''.join(p(d, None, ' stroke-linecap="round"') for d in arcs),
    line(arm, F, 40) + hand(104, 334, 1, -14, F) + fish(322, 290, 350, 6) + ''.join(line(d, B, 18) for d in arcs), 'translate(21 6) scale(.885)')

# D03 抱愛心
add('D03', fsil(290, 200, 360) + bake(HEART, 184, 364, 1.75, -6),
    fish(290, 200, 360) + heart(184, 364, 1.75, C, -6) + hand(318, 316, .95, -84, F), 'translate(5 6) scale(.96)')

# D04 年票
TICKET = 'M74 122H438Q462 122 462 146V208A48 48 0 0 0 462 304V366Q462 390 438 390H74Q50 390 50 366V304A48 48 0 0 0 50 208V146Q50 122 74 122Z'
add('D04', p(TICKET) + c(410, 370, 55),
    p(TICKET, G) + r(112, 146, 236, 220, 28, T) + fish(230, 256, 208)
    + ''.join(r(372, y, 13, 30, 6.5, O) for y in (146, 196, 246, 296)) + c(410, 370, 66, WHITE) + c(410, 370, 55, C) + heart(410, 374, .56, WHITE), 'translate(10 0) rotate(-9 256 256) scale(.95)')

# D05 滿月
stars = [(80, 304, 20), (152, 402, 17), (414, 190, 22)]
add('D05', c(256, 256, 212) + fsil(322, 330, 262, -8),
    c(256, 256, 212, T) + c(238, 220, 132, W) + c(180, 176, 26, L) + c(256, 130, 17, L) + c(150, 244, 16, L) + c(318, 176, 13, L)
    + ''.join(star(*s, Y) for s in stars) + fish(322, 330, 262, -8))

# D06 週年蛋糕
flame = 'M130 60C160 96 166 112 162 130C158 150 144 158 130 158C116 158 102 150 98 130C94 112 100 96 130 60Z'
CAKE = 'M56 316Q56 280 92 280H420Q456 280 456 316V424Q456 452 428 452H84Q56 452 56 424Z'
ICING = 'M56 316Q56 280 92 280H420Q456 280 456 316V346C456 378 408 378 408 350C408 328 366 328 366 354V366C366 398 314 398 314 366V354C314 328 268 328 268 350C268 380 216 380 216 352C216 328 168 328 168 356V372C168 402 116 402 116 372V352C116 330 104 336 100 350C94 374 56 374 56 346Z'
add('D06', p(CAKE) + r(110, 160, 40, 130, 8) + p(flame) + fsil(302, 204, 252),
    r(110, 166, 40, 130, 8, B) + p('M110 206L150 186V212L110 232ZM110 256L150 236V262L110 282Z', W) + p(flame, F) + p('M130 104C146 122 148 130 144 138C140 148 120 148 116 138C112 130 114 122 130 104Z', Y)
    + fish(302, 204, 252) + p(CAKE, C) + p(ICING, W))

# S05 瓶中信
BOTTLE = 'M84 146H288C340 146 348 206 392 206H424V306H392C348 306 340 366 288 366H84Q36 366 36 318V194Q36 146 84 146Z'
add('S05', p(BOTTLE) + r(406, 190, 44, 132, 16) + r(436, 212, 56, 88, 14),
    r(424, 212, 68, 88, 14, O) + p(BOTTLE, B) + r(406, 190, 44, 132, 16, M)
    + r(100, 208, 200, 108, 0, W) + r(76, 196, 42, 132, 21, G) + r(282, 196, 42, 132, 21, G)
    + r(140, 232, 76, 16, 8, T) + r(140, 256, 60, 16, 8, T) + r(140, 280, 76, 16, 8, T) + heart(250, 264, .42, C)
    + line('M88 172H262', L, 18), 'rotate(-38 256 256) scale(1) translate(-8 0)')

# S06 潛水頭盔
COLLAR = 'M120 356H392C436 362 466 396 470 432Q472 456 448 456H64Q40 456 42 432C46 396 76 362 120 356Z'
add('S06', c(256, 226, 172) + p(COLLAR) + r(214, 34, 84, 50, 18) + r(56, 176, 50, 100, 20) + r(406, 176, 50, 100, 20),
    r(214, 34, 84, 60, 18, O) + r(56, 176, 60, 100, 20, O) + r(396, 176, 60, 100, 20, O) + c(256, 226, 172, G) + p(COLLAR, O) + r(112, 344, 288, 40, 20, Y)
    + ''.join(c(x, 420, 15, Y) for x in (108, 207, 305, 404))
    + c(256, 220, 134, W) + c(256, 220, 112, T) + '<clipPath id="s06win">' + c(256, 220, 112) + '</clipPath>' + g(fish(278, 222, 250), '', ' clip-path="url(#s06win)"')
    + ''.join(c(256+123*math.cos(a), 220+123*math.sin(a), 8, O) for a in (math.pi/4*i for i in range(8))))

if __name__ == '__main__': build(['D01', 'D02', 'D03', 'D04', 'D05', 'D06', 'S05', 'S06'], f'{OUT}/sheet-days.png')
