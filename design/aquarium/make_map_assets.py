"""水族館地圖頁（A 版：往下潛的海）要用的像素圖素材：燈塔、小船、礁石座、岩石帶、珊瑚、海草、
波浪條、沙底條、泡泡、深海燈籠光。

風格跟 make_assets.py 的造景一致：深色外框 (0x2A,0x24,0x3A)、三階明暗、alpha 只有 0 或 255、不做平滑。
顏色跟 make_map_mock.py 的 A 版對齊（海水、沙、岩石、木頭）。

用法：python design/aquarium/make_map_assets.py
輸出：
  ios/AIFinance/Resources/Assets.xcassets/Aquarium/Map-*.imageset/   十張素材
  design/aquarium/map_assets_contact.png                             總覽圖（放大 6 倍、深藍與淺藍底各一次）
跑完會自己檢查尺寸、alpha、波浪條與沙底條左右接不接得起來。
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).parent
ROOT = HERE.parent.parent
XCASSETS = ROOT / "ios" / "AIFinance" / "Resources" / "Assets.xcassets" / "Aquarium"
OUTLINE = (0x2A, 0x24, 0x3A)

# 跟 make_map_mock.py A 版對齊的顏色
SEA = (0x6C, 0xCB, 0xDC)          # 海面下第一段海水，Map-Wave 的下半就是這個顏色
SEA_LIGHT = (0xA8, 0xE4, 0xEC)
FOAM = (0xFF, 0xFF, 0xFF)
SAND = (0xF1, 0xDC, 0xA6)         # 沙，Map-Sand 的主色
SAND_LIGHT = (0xFF, 0xF0, 0xC8)
SAND_DARK = (0xD4, 0xB7, 0x7A)
ROCK = [(0xA9, 0xA2, 0xB4), (0x8A, 0x82, 0x92), (0x6E, 0x6A, 0x86)]     # 淺海的礁石（燈塔腳下）
DEEP_ROCK = [(0x8A, 0x86, 0xA4), (0x6E, 0x6A, 0x86), (0x4E, 0x4A, 0x68)]  # 中層的岩石帶
WOOD = [(0xDC, 0xA4, 0x6C), (0xB9, 0x7A, 0x4A), (0x7E, 0x4E, 0x38)]
GREEN = [(0x7A, 0xCC, 0x7A), (0x3F, 0x9E, 0x6A), (0x2A, 0x6E, 0x55)]
RED = [(0xF2, 0x8A, 0x7C), (0xE2, 0x5C, 0x5C), (0xB0, 0x3C, 0x50)]
DEEP_BG = (0x17, 0x2F, 0x5C)      # 總覽圖的深藍底（深海段）
LIGHT_BG = SEA                    # 總覽圖的淺藍底

SIZES = {"Map-Lighthouse": (48, 64), "Map-Boat": (48, 32), "Map-Reef": (64, 40), "Map-Rock": (96, 32),
         "Map-Coral": (32, 24), "Map-Seaweed": (16, 32), "Map-Wave": (32, 8), "Map-Sand": (32, 8),
         "Map-Bubble": (8, 8), "Map-Anglerlight": (16, 16)}
TILES = ("Map-Wave", "Map-Sand")


# ---------------------------------------------------------------- 小工具

class Pal:
    """色票：加一個顏色回傳它的色號（1 起跳，0 是空的）。"""

    def __init__(self):
        self.cols = []

    def __call__(self, rgb):
        if rgb not in self.cols:
            self.cols.append(rgb)
        return self.cols.index(rgb) + 1

    def ramp(self, three):
        return [self(c) for c in three]


def canvas(w, h):
    img = Image.new("L", (w, h), 0)
    return img, ImageDraw.Draw(img)


def to_rgba(g, pal, outline=True):
    """色號格子 → RGBA；outline 開著就把緊鄰實心的空格子描成深色外框。"""
    h, w = g.shape
    solid = g > 0
    img = np.zeros((h, w, 4), np.uint8)
    img[solid, :3] = np.array(pal.cols, np.uint8)[g[solid] - 1]
    img[solid, 3] = 255
    if outline:
        pad = np.pad(solid, 1)
        near = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
        rim = near & ~solid
        img[rim, :3] = OUTLINE
        img[rim, 3] = 255
    return img


def edge_shade(g, ramp):
    """ramp=(亮, 中, 暗)：中色的區塊，左、上靠空的變亮，右、下靠空的變暗（跟 make_assets 的 autoshade 同一招）。"""
    light, mid, dark = ramp
    pad = np.pad(g, 1)
    m = g == mid
    out = g.copy()
    out[m & ((pad[1:-1, 2:] == 0) | (pad[2:, 1:-1] == 0))] = dark
    out[m & ((pad[1:-1, :-2] == 0) | (pad[:-2, 1:-1] == 0))] = light
    return out


def depth_shade(g, ramp, top=2, bottom=3, right=2):
    """大塊石頭用：頂上 top 列變亮，底下 bottom 列和右邊 right 排變暗。"""
    light, mid, dark = ramp
    h, w = g.shape
    solid = g > 0
    up = np.zeros((h, w), int)      # 上面連續有幾格實心
    down = np.zeros((h, w), int)
    rt = np.zeros((h, w), int)
    for y in range(h):
        up[y] = np.where(solid[y], (up[y - 1] + 1 if y else 1), 0)
    for y in range(h - 1, -1, -1):
        down[y] = np.where(solid[y], (down[y + 1] + 1 if y < h - 1 else 1), 0)
    for x in range(w - 1, -1, -1):
        rt[:, x] = np.where(solid[:, x], (rt[:, x + 1] + 1 if x < w - 1 else 1), 0)
    m = g == mid
    out = g.copy()
    out[m & ((down <= bottom) | (rt <= right))] = dark
    out[m & (up <= top)] = light
    return out


def blade(g, bx, base_y, h, phase, width, mid, swing=2.0, freq=0.42):
    """一片會左右扭的海草葉。"""
    hh, ww = g.shape
    for y in range(base_y, base_y - h, -1):
        t = (base_y - y) / h
        x = bx + int(round(swing * np.sin(y * freq + phase) * min(1, t * 2.5)))
        wd = width if t < 0.8 else max(1, width - 1)
        g[y, max(1, x):min(ww - 1, x + wd)] = mid


# ---------------------------------------------------------------- 十張圖

def lighthouse():  # 48x64：礁石上的紅白燈塔
    pal = Pal()
    rock = pal.ramp(ROCK)
    white, white_d = pal((0xFF, 0xFF, 0xFF)), pal((0xD0, 0xD8, 0xE8))
    red = pal.ramp(RED)
    grey_l, grey, grey_d = pal((0x96, 0x9A, 0xB8)), pal((0x66, 0x68, 0x90)), pal((0x3C, 0x2E, 0x4A))
    lamp_l, lamp, lamp_d = pal((0xFF, 0xF8, 0xC8)), pal((0xFF, 0xE9, 0x8A)), pal((0xF2, 0xC2, 0x4E))
    moss, moss_d = pal(GREEN[0]), pal(GREEN[1])
    img, d = canvas(48, 64)
    d.polygon([(2, 63), (2, 58), (6, 54), (12, 51), (19, 50), (30, 50), (37, 52), (42, 55), (45, 59), (45, 63)],
              fill=rock[1])
    g = depth_shade(np.array(img), rock, top=2, bottom=3, right=3)
    for x, y in [(6, 58), (7, 58), (8, 59), (38, 58), (39, 58), (40, 59), (10, 61), (11, 61)]:   # 石縫
        g[y, x] = rock[2]
    for x, y in [(5, 55), (6, 54), (7, 54), (8, 53), (9, 53)]:                                   # 一點青苔
        g[y, x] = moss
        g[y + 1, x] = moss_d
    for y in range(18, 54):   # 塔身：上窄下寬
        half = 6 + (y - 18) * 3.2 / 35
        x0, x1 = int(round(24 - half)), int(round(24 + half)) - 1
        band = (22 <= y <= 27) or (36 <= y <= 41)
        for x in range(x0, x1 + 1):
            dark_side = x > x1 - 4
            if band:
                g[y, x] = red[2] if dark_side else (red[0] if x <= x0 + 1 else red[1])
            else:
                g[y, x] = white_d if dark_side else white
    g[46:54, 22:26] = grey_d      # 門
    g[45, 23:25] = grey_d
    g[31:34, 23:25] = grey_d      # 窗
    g[15:18, 14:34] = grey        # 平台
    g[15, 14:34] = grey_l
    g[17, 28:34] = grey_d
    g[12:15, 14] = grey           # 欄杆
    g[12:15, 33] = grey
    g[8:15, 18:30] = lamp         # 燈室
    g[8:15, 18:20] = lamp_l
    g[8:15, 27:30] = lamp_d
    g[8:15, 23] = grey
    for y in range(2, 8):         # 屋頂
        half = 1 + (y - 2) * 1.5
        x0, x1 = int(round(24 - half)), int(round(24 + half)) - 1
        g[y, x0:x1 + 1] = red[1]
        g[y, x0:x0 + 1] = red[0]
        g[y, max(x0 + 1, x1 - 2):x1 + 1] = red[2]
    g[1, 23:25] = grey
    return to_rgba(g, pal)


def boat():  # 48x32：小木船，船上一支小旗和一盆海草
    pal = Pal()
    wood = pal.ramp(WOOD)
    red = pal.ramp(RED)
    green = pal.ramp(GREEN)
    pot_l, pot, pot_d = pal((0xF0, 0xA8, 0x70)), pal((0xD8, 0x86, 0x52)), pal((0xA8, 0x5C, 0x44))
    img, d = canvas(48, 32)
    d.polygon([(2, 20), (45, 20), (43, 25), (39, 30), (9, 30), (5, 26)], fill=wood[1])
    g = np.array(img)
    g[20:22][g[20:22] > 0] = wood[0]            # 船舷
    g[25][g[25] > 0] = wood[2]                  # 木板縫
    g[29:31][g[29:31] > 0] = wood[2]            # 船底
    for y in range(22, 29):                     # 右邊壓暗
        xs = np.where(g[y] > 0)[0]
        g[y, xs[-2:]] = wood[2]
    g[3:20, 15:17] = wood[2]                    # 桅
    g[3:20, 15] = wood[1]
    for i, y in enumerate(range(4, 11)):        # 小旗
        ln = 10 - abs(y - 7) * 3
        g[y, 17:17 + max(2, ln)] = red[1] if y < 8 else red[2]
    g[4, 17:19] = red[0]
    blade(g, 31, 13, 8, 0.4, 2, green[1], swing=1.2, freq=0.8)   # 海草
    blade(g, 34, 13, 11, 2.2, 2, green[1], swing=1.2, freq=0.8)
    blade(g, 37, 13, 7, 4.0, 2, green[1], swing=1.2, freq=0.8)
    sub = g[1:14, 27:42]
    sub[:] = edge_shade(sub, green)
    g[14:20, 30:39] = pot                       # 盆
    g[14, 29:40] = pot_l
    g[15:20, 36:39] = pot_d
    g[15:20, 30] = pot_l
    return to_rgba(g, pal)


def reef():  # 64x40：空的礁石座，上面平平的
    pal = Pal()
    rock = pal.ramp(ROCK)
    top_l = pal((0xC8, 0xC2, 0xD2))
    green = pal.ramp(GREEN)
    pink, pink_d = pal((0xF2, 0x7C, 0x8E)), pal((0xB8, 0x4C, 0x6A))
    img, d = canvas(64, 40)
    d.polygon([(5, 9), (58, 9), (61, 13), (62, 22), (60, 31), (56, 39), (7, 39), (3, 31), (1, 22), (2, 13)],
              fill=rock[1])
    g = depth_shade(np.array(img), rock, top=0, bottom=4, right=3)
    for y in range(9, 14):                      # 平台面：亮一階，最上面一列再亮
        m = g[y] > 0
        g[y, m] = top_l if y == 9 else rock[0]
    g[14][g[14] > 0] = rock[2]                  # 平台下緣的陰影線
    for x in range(4, 60, 2):                   # 陰影線打成虛線，才不會太硬
        if g[14, x]:
            g[14, x] = rock[1]
    for x0, y0, ln in [(8, 20, 6), (24, 26, 7), (40, 19, 5), (46, 30, 6), (14, 32, 5), (33, 34, 4)]:   # 石縫
        g[y0, x0:x0 + ln] = rock[2]
        g[y0 + 1, x0 + 2:x0 + ln + 2] = rock[2]
    for x0, y0 in [(12, 17), (30, 18), (50, 23), (20, 23)]:                                          # 亮點
        g[y0, x0:x0 + 3] = rock[0]
    blade(g, 5, 38, 9, 0.5, 2, green[1], swing=1.0, freq=0.9)       # 左下一小撮海草
    blade(g, 9, 38, 6, 2.5, 2, green[1], swing=1.0, freq=0.9)
    sub = g[28:39, 3:13]
    m = (sub == green[1])
    sub[m & (np.arange(10)[None, :] % 2 == 0)] = green[0]
    for x, hgt in [(51, 5), (54, 7), (57, 4)]:                      # 右下一小叢珊瑚
        g[38 - hgt:39, x:x + 2] = pink
        g[38 - hgt:39, x + 1] = pink_d
    return to_rgba(g, pal)


def rock():  # 96x32：中層的岩石帶，左右收掉可以單獨擺
    pal = Pal()
    r = pal.ramp(DEEP_ROCK)
    green = pal.ramp(GREEN)
    img, d = canvas(96, 32)
    d.polygon([(1, 22), (4, 15), (10, 11), (18, 7), (27, 8), (34, 12), (41, 9), (47, 4), (56, 3), (62, 7),
               (69, 10), (76, 6), (84, 7), (90, 12), (94, 20), (92, 26), (84, 29), (70, 30), (60, 30), (44, 28),
               (30, 30), (20, 30), (10, 29), (3, 26)], fill=r[1])
    g = depth_shade(np.array(img), r, top=2, bottom=4, right=3)
    for x0, y0, ln in [(8, 18, 6), (20, 14, 7), (30, 22, 6), (44, 13, 7), (54, 20, 8), (66, 16, 6),
                       (78, 12, 6), (82, 21, 5), (38, 19, 4), (14, 24, 5)]:   # 跟示意圖同款的兩列石縫
        g[y0, x0:x0 + ln] = r[2]
        g[y0 + 1, x0 + 2:x0 + ln + 2] = r[2]
    for x0, y0 in [(24, 11), (50, 8), (58, 12), (72, 13), (12, 15), (86, 15), (36, 16)]:   # 亮面
        g[y0, x0:x0 + 4] = r[0]
        g[y0 + 1, x0 + 1:x0 + 3] = r[0]
    for x, y in [(46, 4), (47, 3), (48, 3), (49, 2), (50, 2), (51, 2), (52, 2), (53, 3), (17, 7), (18, 6),
                 (19, 6), (20, 6), (21, 7), (76, 5), (77, 5), (78, 5), (79, 6)]:        # 頂上一點青苔
        g[y, x] = green[1]
        if g[y + 1, x]:
            g[y + 1, x] = green[2] if x % 2 else green[1]
    return to_rgba(g, pal)


def coral():  # 32x24：淺海的珊瑚叢
    pal = Pal()
    ramp = [pal((0xFF, 0xB0, 0xB8)), pal((0xF2, 0x7C, 0x8E)), pal((0xB8, 0x4C, 0x6A))]
    tip = pal((0xFF, 0xE8, 0xD0))
    img, d = canvas(32, 24)
    tips = []

    def branch(x, y, ang, ln, wd, depth):
        x2, y2 = x + ln * np.sin(np.radians(ang)), y - ln * np.cos(np.radians(ang))
        d.line((x, y, x2, y2), fill=ramp[1], width=wd)
        if depth == 0:
            tips.append((int(round(x2)), int(round(y2))))
            return
        for da in ((-34, 26) if depth % 2 else (-24, 34)):
            branch(x2, y2, ang + da, ln * 0.76, max(2, wd - 1), depth - 1)
    branch(16, 23, -3, 7, 4, 2)
    branch(11, 23, -40, 6, 3, 1)
    branch(21, 23, 42, 6, 3, 1)
    d.rectangle((9, 21, 23, 23), fill=ramp[1])     # 底座
    g = np.array(img)
    g[0] = 0
    g[:, 0] = 0
    g[:, -1] = 0
    g = edge_shade(g, ramp)
    g[23][g[23] > 0] = ramp[2]
    for x, y in tips:
        if 1 <= x <= 30 and 1 <= y <= 22 and g[y, x]:
            g[y, x] = tip
    return to_rgba(g, pal)


def seaweed():  # 16x32：一株海草
    pal = Pal()
    green = pal.ramp(GREEN)
    g = np.zeros((32, 16), np.uint8)
    blade(g, 3, 31, 30, 0.6, 3, green[1], swing=1.6, freq=0.38)      # 左邊高的一片
    blade(g, 10, 31, 20, 3.4, 3, green[1], swing=1.6, freq=0.42)     # 右邊矮的一片
    blade(g, 7, 31, 9, 5.0, 2, green[1], swing=0.8, freq=0.5)        # 中間一小片新芽
    g[0] = 0
    return to_rgba(edge_shade(g, green), pal)


WAVE_H = [3, 2, 2, 1, 1, 1, 2, 2, 3, 3, 4, 4, 4, 4, 3, 3]   # 一個浪 16 格，32 格剛好兩個


def wave():  # 32x8：海面波浪條，上面透明、下面海水色，左右可以接
    pal = Pal()
    foam, light, sea = pal(FOAM), pal(SEA_LIGHT), pal(SEA)
    g = np.zeros((8, 32), np.uint8)
    for x in range(32):
        h = WAVE_H[x % 16]
        g[h:, x] = sea
        g[h, x] = foam
        if h <= 2:
            g[h + 1, x] = light      # 浪頭底下一點亮
    for x in (11, 12, 27, 28):       # 浪谷裡一小段反光
        g[6, x] = light
    return to_rgba(g, pal, outline=False)


def sand():  # 32x8：沙底條，左右可以接
    pal = Pal()
    ink, light, mid, dark = pal(OUTLINE), pal(SAND_LIGHT), pal(SAND), pal(SAND_DARK)
    g = np.zeros((8, 32), np.uint8)
    for x in range(32):
        h = int(round(1.4 + 1.0 * np.sin(2 * np.pi * x / 32) + 0.5 * np.sin(2 * np.pi * 3 * x / 32 + 1.0)))
        h = min(3, max(0, h))
        g[h:, x] = mid
        g[h, x] = ink
        g[h + 1, x] = light
    for x, y in [(3, 6), (4, 6), (10, 5), (17, 6), (22, 5), (23, 5), (29, 6)]:   # 沙粒
        if g[y, x] == mid:
            g[y, x] = dark
    return to_rgba(g, pal, outline=False)


def bubble():  # 8x8：一顆泡泡
    pal = Pal()
    ring, hi = pal((0xBC, 0xF0, 0xFF)), pal((0xFF, 0xFF, 0xFF))
    g = np.zeros((8, 8), np.uint8)
    for y in range(8):
        for x in range(8):
            dist = np.hypot(x - 3.5, y - 3.5)
            if 2.4 < dist <= 3.6:
                g[y, x] = ring
    g[1, 2] = hi                     # 反光畫在圈上（左上），裡面留空
    g[2, 1] = hi
    return to_rgba(g, pal, outline=False)


def anglerlight():  # 16x16：深海裡的一點燈籠光
    pal = Pal()
    core, glow = pal((0xFF, 0xFF, 0xE0)), pal((0xFF, 0xF2, 0xA0))
    h1, h2, h3 = pal((0x5C, 0x9A, 0xC8)), pal((0x2E, 0x5E, 0x96)), pal((0x22, 0x44, 0x7A))
    g = np.zeros((16, 16), np.uint8)
    for y in range(16):
        for x in range(16):
            dist = np.hypot(x - 7.5, y - 7.5)
            if dist <= 0.8:
                g[y, x] = core
            elif dist <= 2.3:
                g[y, x] = glow
            elif dist <= 3.7:
                g[y, x] = h1
            elif dist <= 5.6:
                g[y, x] = h2
            elif dist <= 7.6 and (x + y) % 2 == 0:
                g[y, x] = h3         # 最外圈打棋盤格，暈開的感覺
    for x, y in [(7, 3), (8, 3), (7, 12), (8, 12), (3, 7), (3, 8), (12, 7), (12, 8)]:   # 十字光芒
        g[y, x] = h1
    return to_rgba(g, pal, outline=False)


MAKERS = {"Map-Lighthouse": lighthouse, "Map-Boat": boat, "Map-Reef": reef, "Map-Rock": rock,
          "Map-Coral": coral, "Map-Seaweed": seaweed, "Map-Wave": wave, "Map-Sand": sand,
          "Map-Bubble": bubble, "Map-Anglerlight": anglerlight}


# ---------------------------------------------------------------- 輸出

def save_imageset(name, arr):
    """Contents.json 跟 make_assets.py 的一模一樣：一張 1x，2x、3x 留空。"""
    d = XCASSETS / f"{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr, "RGBA").save(d / f"{name}.png")
    meta = {"images": [{"filename": f"{name}.png", "idiom": "universal", "scale": "1x"},
                       {"idiom": "universal", "scale": "2x"}, {"idiom": "universal", "scale": "3x"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {"preserves-vector-representation": False}}
    (d / "Contents.json").write_text(json.dumps(meta, separators=(",", ":")) + "\n", encoding="utf-8")


def contact(arts):
    """總覽圖：放大 6 倍，深藍底、淺藍底各擺一次，底下標名字。波浪條和沙底條連鋪三片看接縫。"""
    k, gap, label_h = 6, 24, 22
    rows = [["Map-Lighthouse", "Map-Boat", "Map-Reef", "Map-Rock"],
            ["Map-Coral", "Map-Seaweed", "Map-Wave", "Map-Sand", "Map-Bubble", "Map-Anglerlight"]]

    def shown(name):
        a = arts[name]
        return np.concatenate([a, a, a], axis=1) if name in TILES else a

    def row_w(row):
        return sum(shown(n).shape[1] * k + gap for n in row) + gap
    width = max(row_w(r) for r in rows)
    row_h = [max(shown(n).shape[0] for n in r) * k + label_h + gap for r in rows]
    block_h = sum(row_h) + gap
    out = Image.new("RGBA", (width, block_h * 2), (0, 0, 0, 255))
    d = ImageDraw.Draw(out)
    font = ImageFont.load_default()
    for b, bg in enumerate((DEEP_BG, LIGHT_BG)):
        d.rectangle((0, b * block_h, width, (b + 1) * block_h), fill=bg)
        y = b * block_h + gap
        for r, row in enumerate(rows):
            x = gap
            cell_h = row_h[r] - label_h - gap
            for name in row:
                a = shown(name)
                im = Image.fromarray(a, "RGBA").resize((a.shape[1] * k, a.shape[0] * k), Image.NEAREST)
                out.alpha_composite(im, (x, y + cell_h - im.height))
                text = name + (" x3" if name in TILES else "")
                d.text((x, y + cell_h + 5), text, fill=(255, 255, 255) if b == 0 else OUTLINE, font=font)
                x += im.width + gap
            y += row_h[r]
    out.convert("RGB").save(HERE / "map_assets_contact.png")


def seam_ok(a):
    """左右接不接得起來：把最右一排接回最左一排，接縫的落差不能比圖裡面相鄰兩排的落差大。"""
    solid = a[..., 3] > 0
    top = np.array([np.argmax(solid[:, x]) if solid[:, x].any() else a.shape[0] for x in range(a.shape[1])])
    inner_step = np.abs(np.diff(top)).max()
    inner_diff = max((a[:, x] != a[:, x + 1]).any(-1).sum() for x in range(a.shape[1] - 1))
    seam_step = abs(int(top[-1]) - int(top[0]))
    seam_diff = (a[:, -1] != a[:, 0]).any(-1).sum()
    return seam_step <= min(1, inner_step) and seam_diff <= inner_diff, seam_step, int(seam_diff)


def check():
    bad = []
    for name, size in SIZES.items():
        d = XCASSETS / f"{name}.imageset"
        png, meta = d / f"{name}.png", d / "Contents.json"
        if not png.exists() or not meta.exists():
            bad.append(f"{name} 缺檔")
            continue
        if json.loads(meta.read_text(encoding="utf-8"))["images"][0]["filename"] != png.name:
            bad.append(f"{name} Contents.json 檔名不對")
        im = Image.open(png)
        a = np.array(im.convert("RGBA"))
        if im.mode != "RGBA" or im.size != size:
            bad.append(f"{name} 尺寸或格式不對 {im.mode} {im.size}，應該 {size}")
        if not np.isin(a[..., 3], (0, 255)).all():
            bad.append(f"{name} 有半透明")
        if not a[..., 3].any():
            bad.append(f"{name} 整張是空的")
        if name in TILES:
            ok, step, diff = seam_ok(a)
            if not ok:
                bad.append(f"{name} 左右接不起來（接縫高低差 {step}、不同色的列數 {diff}）")
            if not (a[-1, :, 3] == 255).all() or len({tuple(p) for p in a[-1, :, :3]}) != 1:
                bad.append(f"{name} 最下面一列不是同一個實心顏色，往下接色塊會看到縫")
    wave_px = np.array(Image.open(XCASSETS / "Map-Wave.imageset" / "Map-Wave.png").convert("RGBA"))
    if tuple(wave_px[-1, 0, :3]) != SEA:
        bad.append("Map-Wave 底色不是海水色")
    if wave_px[0, :, 3].any():
        bad.append("Map-Wave 最上面一列應該全透明")
    return bad


def main():
    XCASSETS.mkdir(parents=True, exist_ok=True)
    arts = {}
    for name, fn in MAKERS.items():
        arts[name] = fn()
        h, w = arts[name].shape[:2]
        if (w, h) != SIZES[name]:
            raise SystemExit(f"{name} 畫出來是 {w}x{h}，應該 {SIZES[name]}")
        save_imageset(name, arts[name])
    contact(arts)
    bad = check()
    print(f"做了 {len(arts)} 張：" + "、".join(arts))
    print(f"Map-Wave 海水色 RGB {SEA}；Map-Sand 沙色 RGB {SAND}")
    print("檢查：" + ("全部通過" if not bad else f"{len(bad)} 個問題"))
    for line in bad:
        print("  -", line)


if __name__ == "__main__":
    main()
