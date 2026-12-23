"""主畫面 3D 轉盤魚缸的模型，烤成 app 讀的 Tank3D.bin。格式寫在 docs/3D魚缸-程式介面-2026-12-23.md。

魚是 make_small_fish.py 的橢球模型切成方塊（切法跟 export_voxels.py 一樣，那支一 import 就會匯出，所以函式抄過來）；
佈景和角落壓暗的規則照 tank.js 搬，另外多做了六種主題物。

用法：python design/aquarium/home-3d/export_app.py
輸出：
  ios/AIFinance/Resources/Tank3D.bin
  design/aquarium/home-3d/scenes_contact.png   總覽，從剛寫好的 bin 讀回來畫的，順便驗格式

座標：x 往右（魚是往頭）、y 往上、z 往鏡頭（魚是往牠的左側）。
"""
import json
import math
import random
import struct
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE.parent))
import make_assets as A  # noqa: E402
import make_small_fish as S  # noqa: E402

OUT = HERE.parent.parent.parent / "ios" / "AIFinance" / "Resources" / "Tank3D.bin"
THIN = 0.42     # 鰭再薄也至少這麼厚（半徑，單位是一格方塊），不然會切不到
STEP = 0.5      # 魚一格方塊是原本像素的一半
U = 0.3         # 佈景一格幾個世界單位
NX, NZ = 17, 12   # 佈景左右、前後各幾格。再多一格就會穿出玻璃（缸是 ±5.5、±3.9）
TOP = 25        # 最高那一格。缸高 8
LIMIT = 2_000_000
# 整條魚（含前後各一格空的）在世界裡多長，照 tank.js
LONG = {"round": 2.9, "slim": 3.0, "tall": 2.7, "bottom": 3.0, "show": 3.0, "wrasse": 2.9, "pout": 2.8,
        "angel": 2.7, "coin": 2.7, "neon": 2.8, "sail": 3.0}
DIRS = [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]
CORNERS = [(-1, -1), (1, -1), (1, 1), (-1, 1)]


# ---------------------------------------------------------------- 方塊 → 看得到的面

def outside(solid):
    """從外面走得到的空格。封死在裡面的空洞看不到，不用出面。"""
    air = np.zeros_like(solid)
    air[0] = True
    while True:
        more = air.copy()
        for a in range(3):
            lo = [slice(None)] * 3
            hi = [slice(None)] * 3
            lo[a], hi[a] = slice(None, -1), slice(1, None)
            more[tuple(hi)] |= air[tuple(lo)]
            more[tuple(lo)] |= air[tuple(hi)]
        more &= ~solid
        if (more == air).all():
            return air
        air = more


def faces(cells, floor=False):
    """cells：(n, 4) 的 x、y、z、顏色，座標從 0 起。回傳 (m, 6) 的 UInt8。floor 是坐在缸底，朝下的底面不要。"""
    cells = np.asarray(cells, int)
    assert cells[:, :3].min() >= 0 and cells[:, :3].max() <= 255 and cells[:, 3].max() <= 255
    solid = np.zeros(cells[:, :3].max(0) + 3, bool)
    p = cells[:, :3] + 1
    solid[tuple(p.T)] = True
    air = outside(solid)
    out = []
    for d, n in enumerate(DIRS):
        a = d // 2
        q = p + n
        keep = air[tuple(q.T)]
        if floor and d == 3:
            keep &= cells[:, 1] > 0
        q, c = q[keep], cells[keep]
        ao = np.zeros(len(q), int)
        for k, (su, sw) in enumerate(CORNERS):
            du, dw = np.zeros(3, int), np.zeros(3, int)
            du[(a + 1) % 3], dw[(a + 2) % 3] = su, sw
            h1, h2, h3 = (solid[tuple((q + s).T)] for s in (du, dw, du + dw))
            ao |= np.where(h1 & h2, 3, h1.astype(int) + h2 + h3) << (2 * k)
        out.append(np.column_stack([c[:, :3], np.full(len(c), d), ao, c[:, 3]]))
    return np.concatenate(out).astype(np.uint8)


# ---------------------------------------------------------------- 魚

def common_fish():
    """對不到分類時用的那條。原本是灰階給 app 染色的，這裡直接給中性的藍綠色。"""
    md = A.small(0)
    md.pal = {"body": S.tones("6FB3B0"), "fin": S.tones("A6D3CC", 2)}
    return md


def cut(md, step=STEP):
    lo, hi = np.full(3, 1e9), np.full(3, -1e9)
    for p in md.parts:
        ext = np.sqrt(((p.R * p.r) ** 2).sum(1))
        lo, hi = np.minimum(lo, p.c - ext), np.maximum(hi, p.c + ext)
    half = np.ceil(np.maximum(abs(lo[2]), abs(hi[2])) / step)
    n = np.append(np.ceil((hi[:2] - lo[:2]) / step), 2 * half + 1).astype(int) + 2
    org = np.array([lo[0] - step / 2, lo[1] - step / 2, -(half + 1) * step])
    grid = np.stack(np.meshgrid(*[np.arange(k) for k in n], indexing="ij"), -1).reshape(-1, 3)
    pts = org + grid * step
    best, col = np.full(len(pts), -1.0), np.full(len(pts), -1)
    cols = []

    def cid(c):
        c = tuple(int(v) for v in c)
        if c not in cols:
            cols.append(c)
        return cols.index(c)

    def named(name):
        c = md.pal[name]
        return cid(c if isinstance(c[0], int) else c[1] if len(c) == 3 else c[0])

    for p in md.parts:
        r = np.maximum(p.r, THIN * step * 1.25)
        l = (pts - p.c) @ p.R
        d = ((l / r) ** 2).sum(1)
        win = (d <= 1) & (d > best)
        if p.clip is not None and win.any():
            i = np.where(win)[0]
            win[i[~p.clip(l[i])]] = False
        i = np.where(win)[0]
        if not len(i):
            continue
        best[i] = d[i]
        c = np.full(len(i), named(p.m))
        if md.pat:
            q = l[i] / r
            P = p.c0 + l[i] @ p.R0.T
            for mask, name in md.pat(p.m, P[:, 0], P[:, 1], P[:, 2], q) or []:
                c[mask] = named(name)
        col[i] = c

    solid = (col >= 0).reshape(n)
    pad = np.pad(solid, 1)
    inner = np.ones(solid.shape, bool)
    for d in DIRS:
        inner &= pad[tuple(slice(1 + v, 1 + v + k) for v, k in zip(d, solid.shape))]
    face = (solid & ~inner).reshape(-1)
    # 身上的小圖（電鰻的閃電、愛心魚的愛心）：兩側表面都蓋，原圖一點是 1 個單位
    for p, rows, dc in getattr(md, "decals", []):
        h, w = len(rows), len(rows[0])
        i = np.floor(pts[:, 0] - p[0] + w / 2).astype(int)
        j = np.floor(p[1] - pts[:, 1] + h / 2).astype(int)
        for k in np.where(face & (i >= 0) & (i < w) & (j >= 0) & (j < h) & (abs(pts[:, 2]) > 0.4))[0]:
            if rows[j[k]][i[k]] != ".":
                col[k] = cid(dc[rows[j[k]][i[k]]])
    white, black = cid((255, 255, 255)), cid(A.OUTLINE)
    for p, _, size in md.eyes:
        rad = {3: 1.75, 2: 1.35}.get(size, 0.9)
        d = pts - p
        near = face & (np.abs(d[:, 2]) < rad * 1.5) & (np.sign(pts[:, 2]) == np.sign(p[2]))
        if size > 1:
            col[near & (np.hypot(d[:, 0], d[:, 1]) < rad)] = white
        col[near & (np.hypot(d[:, 0] - 0.35 * rad, d[:, 1] + 0.1 * rad) < rad * 0.62)] = black
    s = solid.reshape(-1)
    return np.column_stack([grid[s], col[s]]), ["%02x%02x%02x" % c for c in cols], int(n[0])


def bake_fish(no):
    row = S.BY_NO.get(no)
    cells, pal, long = cut(S.build(row, 0) if row else common_fish())
    cells[:, :3] -= cells[:, :3].min(0)
    mid = cells[:, :3].max(0) / 2
    return f"fish-{no}", faces(cells), (LONG[row["fam"]] if row else 2.8) / long, mid.tolist(), pal


# ---------------------------------------------------------------- 佈景的零件
# o 是 {(x, y, z): 顏色}，後放的蓋掉先放的。x、z 以缸的正中間為 0，y 從缸底 0 起，沙面大約在 y=3。

def box(o, x0, y0, z0, x1, y1, z1, c):
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            for z in range(z0, z1 + 1):
                k = c(x, y, z) if callable(c) else c
                if k:
                    o[x, y, z] = k


def art(o, x0, top, z0, z1, rows, cols):
    """正面看的點陣圖往後拉出厚度。"""
    for j, line in enumerate(rows):
        for i, ch in enumerate(line):
            if ch != ".":
                box(o, x0 + i, top - j, z0, x0 + i, top - j, z1, cols[ch])


def js_round(v):
    return math.floor(v + 0.5)


def sand_top(x, z):
    return max(1, js_round(1.6 + math.sin(x * 0.33 + 11) * 0.9 + math.cos(z * 0.45 + x * 0.12) * 0.9))


def coral(o, x, z, h, c):
    """一根主幹往外分岔，越上面越淺。"""
    def go(x, y, z, n, dx, dz, k):
        for i in range(n):
            o[x, y, z] = c[1] if i > n - 3 else c[0]
            if k == 0 and i < n * 0.5:
                o[x + 1, y, z] = o[x, y, z + 1] = o[x + 1, y, z + 1] = c[0]
            if k < 2 and i > 1 and i % 3 == 2:
                s = 1 if i % 2 else -1
                go(x + s, y, z, n - i, s, 0, k + 1)
                if k == 0:
                    go(x, y, z - s, n - i, 0, -s, k + 1)
            if i < 3 and k:
                x, z = x + dx, z + dz
                o[x, y, z] = c[0]
            y += 1
    go(x, 3, z, h, 0, 0, 0)


def rock(o, X, Z, r, c):
    for x in range(-r, r + 1):
        for y in range(-2, r + 1):
            for z in range(-r, r + 1):
                if math.hypot(x * 0.8, y * 1.25, z) < r - 0.3 + math.sin(x * 2 + z * 3 + y) * 0.4:
                    o[X + x, 3 + y, Z + z] = "7fae7a" if y >= r * 0.45 else c


# ---------------------------------------------------------------- 主題物

def food(o, X, Z, rnd):   # 一碗飯加筷子
    for y, r in enumerate([2.2, 3.6, 4.6, 5.2, 5.6, 5.8]):
        for x in range(-6, 7):
            for z in range(-6, 7):
                d = math.hypot(x, z)
                if d <= r and (d > r - 1.5 or y < 2):
                    blue = y == 4 or (y == 2 and (x + z) % 3 == 0)
                    o[X + x, 3 + y, Z + z] = "3f6fb5" if blue else "f7f4ec"
    for y in range(4, 10):
        for x in range(-4, 5):
            for z in range(-4, 5):
                if math.hypot(x, z, (y - 5) * 0.95) <= 4.4:
                    o[X + x, 3 + y, Z + z] = "fffaf0"
    for i in range(9):
        for z in (-1, 1):
            o[X + 1 + js_round(i * 0.55), 10 + i, Z + z] = "a3472f"


def move(o, X, Z, rnd):   # 沉船
    for x in range(-9, 10):
        w = js_round(3.6 * math.sqrt(1 - (abs(x) / 10) ** 2.4))
        up = 2 if x > 6 else 1 if x < -6 else 0
        for y in range(5 + up):
            ww = max(0, w - (2 - y if y < 2 else 0))
            for z in range(-ww, ww + 1):
                if abs(z) == ww or y < 1 or y == 3:
                    c = "d9b27a" if y == 4 + up else "b98a56" if y == 3 and abs(z) < ww else \
                        "8a5a3a" if y % 2 else "7a4d31"
                    o[X + x, 3 + y + js_round(x * 0.18), Z + z] = c
    box(o, X - 1, 6, Z, X - 1, 19, Z, "6b442c")
    box(o, X, 11, Z, X + 5, 17, Z, lambda x, y, z: "e9dfca" if y % 3 else "d8566a")


def shop(o, X, Z, rnd):   # 寶箱
    def side(x, y, z):
        dx, dz = abs(x - X), abs(z - Z)
        return "e8b93a" if dz == 3 and dx in (2, 5) else "8c5230" if y % 2 else "7a4528"
    box(o, X - 5, 3, Z - 3, X + 5, 7, Z + 3, side)
    box(o, X - 5, 8, Z - 4, X + 5, 13, Z - 3,
        lambda x, y, z: "e8b93a" if abs(x - X) in (2, 5) or y == 13 else "8c5230")
    for x in range(-4, 5):
        for z in range(-2, 3):
            for y in range(js_round(2.4 - math.hypot(x * 0.5, z * 0.8) + rnd.random())):
                gold = rnd.random() < 0.8
                o[X + x, 8 + y, Z + z] = rnd.choice(["ffd84a", "ffc21e", "ffe98a"] if gold else ["ff6f91", "5ad1e6"])
    box(o, X - 1, 5, Z + 4, X + 1, 7, Z + 4, "ffd84a")


def home(o, X, Z, rnd):   # 小房子
    def wall(x, y, z):
        dx, dz = abs(x - X), abs(z - Z)
        if z == Z + 4 and dx <= 1 and y < 8:
            return "6a4234"
        if z == Z + 4 and abs(dx - 3.5) < 1 and 5 < y < 9:
            return "ffe07a"
        if dx == 5 and dz < 2 and 5 < y < 9:
            return "ffe07a"
        return "b9a48c" if y == 3 else "fff1da"
    box(o, X - 5, 3, Z - 4, X + 5, 10, Z + 4, wall)
    for i in range(6):
        box(o, X - 6, 11 + i, Z - 5 + i, X + 6, 11 + i, Z + 5 - i, "d9604c" if i % 2 else "c44f3f")
    box(o, X + 3, 13, Z - 2, X + 4, 19, Z - 1, "a7665a")


def play(o, X, Z, rnd):   # 遊戲手把，立著，正面朝鏡頭
    body = ["...bbbb.....bbbb...",
            "..wwwwwwwwwwwwwww..",
            ".wwwwwwwwwwwwwwwww.",
            ".wwwwwwwwwwwwwwwww.",
            "wwwwwwwwwwwwwwwwwww",
            "wwwwwwwwwwwwwwwwwww",
            "wwwwwwwwwwwwwwwwwww",
            "wwwwwwwwwwwwwwwwwww",
            "wwwwwww.....wwwwwww",
            "wwwwww.......wwwwww",
            "wwwww.........wwwww",
            ".www...........www."]
    x0 = X - 9
    art(o, x0, 14, Z - 1, Z + 1, body, {"w": "7a6be0", "b": "4b3fa6"})
    art(o, x0, 14, Z + 2, Z + 2, [r.replace("b", ".") for r in body], {"w": "9385f2"})
    # 十字鍵和四顆鈕凸出來一格
    box(o, x0 + 4, 8, Z + 3, x0 + 5, 13, Z + 3, "2f2a55")
    box(o, x0 + 2, 10, Z + 3, x0 + 7, 11, Z + 3, "2f2a55")
    for dx, y, c in ((13, 12, "ffd84a"), (11, 10, "57c777"), (15, 10, "ff6b6b"), (13, 8, "58c4f2")):
        box(o, x0 + dx, y, Z + 3, x0 + dx + 1, y + 1, Z + 3, c)


def body(o, X, Z, rnd):   # 啞鈴
    def plate(x0, x1, r, c, rim):
        for x in range(x0, x1 + 1):
            for y in range(-6, 7):
                for z in range(-6, 7):
                    d = math.hypot(y, z)
                    if d <= r:
                        o[X + x, 8 + y, Z + z] = rim if d > r - 1.1 else c
    box(o, X - 9, 7, Z - 1, X + 9, 9, Z + 1, lambda x, y, z: "f1f4f8" if (x - X) % 2 else "bcc6d3")
    for s in (-1, 1):
        a, b = sorted((s * 4, s * 6))
        plate(a, b, 5.4, "f2604f", "b93a2e")
        a, b = sorted((s * 7, s * 8))
        plate(a, b, 3.9, "ff8a76", "d94c3d")


def learn(o, X, Z, rnd):   # 三本書，上面放一頂學士帽
    y = 3
    for w, d, dx, c, dark in ((7, 4, 0, "3f78c9", "f4d35e"), (6, 4, -1, "e2584d", "ffe9c9"), (6, 3, 1, "3fa66b", "f4d35e")):
        def book(x, yy, z, w=w, d=d, dx=dx, y=y, c=c, dark=dark):
            if yy in (y, y + 3):
                return c
            if z == Z + d:   # 書背朝鏡頭，兩道燙金
                return dark if abs(x - X - dx) == w - 2 else c
            return "f8f1df" if abs(x - X - dx) < w and z > Z - d else None
        box(o, X + dx - w, y, Z - d, X + dx + w, y + 3, Z + d, book)
        y += 4
    box(o, X - 2, y, Z - 2, X + 4, y + 1, Z + 2, "3a3f63")
    box(o, X - 4, y + 2, Z - 4, X + 6, y + 2, Z + 4, "4d5484")
    o[X + 1, y + 3, Z] = "ffd84a"
    box(o, X + 2, y + 3, Z, X + 6, y + 3, Z, "ffd84a")
    box(o, X + 7, y - 1, Z, X + 7, y + 3, Z, "ffd84a")
    box(o, X + 7, y - 3, Z - 1, X + 7, y - 2, Z + 1, "ffc21e")


def people(o, X, Z, rnd):   # 禮物盒
    def side(x, y, z):
        return "fff3d6" if abs(x - X) <= 1 or abs(z - Z) <= 1 else "f07a9a"
    box(o, X - 5, 3, Z - 4, X + 5, 9, Z + 4, side)
    box(o, X - 6, 10, Z - 5, X + 6, 12, Z + 5,
        lambda x, y, z: "fff3d6" if abs(x - X) <= 1 or abs(z - Z) <= 1 else "e2557c")
    # 蝴蝶結
    bow = [".rrr.....rrr.",
           "r..rr...rr..r",
           "r...rrrrr...r",
           "rr..rRRRr..rr",
           ".rrrrRRRrrrr."]
    art(o, X - 6, 17, Z - 1, Z, bow, {"r": "ffd84a", "R": "f0a529"})
    art(o, X - 1, 14, Z + 1, Z + 1, ["RRR", "RRR"], {"R": "f0a529"})


def money(o, X, Z, rnd):   # 幾疊金幣，前面立一枚大的
    def stack(cx, cz, n):
        for i in range(n):
            ox = (i * 7 % 3 - 1) if i % 4 == 3 else 0
            for x in range(-3, 4):
                for z in range(-3, 4):
                    if math.hypot(x, z) <= 3.2:
                        c = "ffe98a" if i == n - 1 and math.hypot(x, z) < 2.2 else "ffcf3a" if i % 2 else "e59a1c"
                        o[cx + x + ox, 3 + i, cz + z] = c
    stack(X - 6, Z, 10)
    stack(X + 1, Z - 5, 15)
    stack(X + 7, Z - 4, 7)
    sign = ["...##...",
            ".######.",
            "##.##...",
            "##.##...",
            ".######.",
            "...##.##",
            "...##.##",
            ".######.",
            "...##..."]
    cx, cz = X + 3, Z + 3
    for x in range(-6, 7):
        for y in range(-6, 7):
            d = math.hypot(x, y)
            if d <= 6.3:
                rim = d > 5.1
                box(o, cx + x, 9 + y, cz, cx + x, 9 + y, cz + (2 if rim else 1), "f29a1f" if rim else "ffe36b")
    art(o, cx - 4, 13, cz + 2, cz + 2, sign, {"#": "a85a08"})


def month(o, X, Z, rnd):   # 燈塔
    rock(o, X, Z, 5, "8f8ea0")

    def disc(y, r, c):
        for x in range(-6, 7):
            for z in range(-6, 7):
                if math.hypot(x, z) <= r:
                    o[X + x, y, Z + z] = c(x, z) if callable(c) else c
    for y in range(4, 18):
        r = 4.3 - (y - 4) * 0.12
        disc(y, r, "f0584a" if (y - 4) // 3 % 2 else "fff8ec")
    box(o, X - 1, 7, Z + 4, X + 1, 9, Z + 4, "6a4234")
    disc(18, 4.3, "4d5484")
    for y in (19, 20, 21):
        disc(y, 2.4, "ffe25a" if y != 20 else "fff4a8")
        for sx in (-1, 1):
            for sz in (-1, 1):
                o[X + sx * 2, y, Z + sz * 2] = "4d5484"
    for y, r in ((22, 3.3), (23, 2.3), (24, 1.1)):
        disc(y, r, "d9473a")


GREEN = ["3f9d5a", "2f8a55", "57b05c"]
PINK, ORG, VIO = ("ee7f93", "ffc2cb"), ("f0964a", "ffd09a"), ("9a7bd0", "d3c0f2")
# 代號、主題物、珊瑚的顏色。單數個放右邊、雙數個放左邊，跟 tank.js 一樣輪著
SCENES = [("food", food, PINK), ("move", move, ORG), ("shop", shop, VIO), ("home", home, PINK),
          ("play", play, ORG), ("body", body, VIO), ("learn", learn, PINK), ("people", people, VIO),
          ("money", money, PINK), ("month", month, ORG)]
# 水草：幾格高、顏色。擺的位置跟著左右對調
WEEDS = [(15, GREEN[0]), (11, GREEN[1]), (9, GREEN[2]), (8, GREEN[1]), (13, GREEN[2])]
WEED_AT = [(13, -9), (11, -10), (14, -5), (-14, 8), (-14, -10)]


def bake_scene(i):
    key, prop, tint = SCENES[i]
    rnd = random.Random(f"scene-{key}")
    s = -1 if i % 2 else 1
    things = {}
    prop(things, 5 if i % 2 else -7, -3, rnd)
    coral(things, s * 9, -6, 8 + i % 3, tint)
    rock(things, s * 11, 5, 3, "8f8ea0")
    # 沙有高有低，東西底下的沙墊到剛好碰到，才不會浮著
    low = {}
    for x, y, z in things:
        low[x, z] = min(y, low.get((x, z), 99))
    o = {}
    for x in range(-NX, NX + 1):
        for z in range(-NZ, NZ + 1):
            h = sand_top(x, z)
            if low.get((x, z), 99) <= 3:
                h = max(h, low[x, z] - 1)
            for y in range(h + 1):
                o[x, y, z] = "d9b877" if rnd.random() < 0.05 else "f7e3b0" if y >= h else "ecd196"
    o.update(things)
    lost = [k for k in o if abs(k[0]) > NX or abs(k[2]) > NZ or not 0 <= k[1] <= TOP]
    for k in lost:
        del o[k]
    pal = sorted(set(o.values()))
    cells = np.array([(x + NX, y, z + NZ, pal.index(c)) for (x, y, z), c in o.items()])
    weeds = [[w, round(s * x * U, 3), round((sand_top(s * x, z) + 0.5) * U, 3), round(z * U, 3)]
             for w, (x, z) in enumerate(WEED_AT)]
    return f"scene-{key}", faces(cells, floor=True), U, [NX, -0.5, NZ], pal, weeds, len(lost)


def bake_weed(i):
    h, c = WEEDS[i]
    rnd = random.Random(f"weed-{i}")
    v, a = {}, 0
    for y in range(h):
        if rnd.random() < 0.3:
            a = max(-1, min(1, a + rnd.choice((1, -1))))
        v[a, y, 0] = c if y % 3 else "8fdc7c"
        if y < h - 2:
            v[a, y, 1] = c
        if y % 4 == 2:
            v[a + (1 if y % 8 == 2 else -1), y, 0] = "8fdc7c"
    pal = sorted(set(v.values()))
    x0 = min(k[0] for k in v)
    cells = np.array([(x - x0, y, z, pal.index(k)) for (x, y, z), k in v.items()])
    return f"weed-{i}", faces(cells), U, [-x0, -0.5, 0], pal


# ---------------------------------------------------------------- 寫檔、讀回來

def write(models, weeds):
    head, body, first = {}, [], 0
    for name, f, size, mid, pal in models:
        head[name] = {"first": first, "count": len(f), "size": round(size, 6), "mid": mid, "pal": pal}
        body.append(f)
        first += len(f)
    text = json.dumps({"models": head, "weeds": weeds}, separators=(",", ":")).encode()
    OUT.write_bytes(b"BTK1" + struct.pack("<I", len(text)) + text + np.concatenate(body).tobytes())


def read():
    raw = OUT.read_bytes()
    n = struct.unpack("<I", raw[4:8])[0]
    head = json.loads(raw[8:8 + n])
    return head, np.frombuffer(raw, np.uint8, offset=8 + n).reshape(-1, 6)


def quads(head, table, name):
    """一個模型的四邊形：(n, 4, 3) 的世界座標、(n, 3) 的面朝哪、(n, 4) 的角落、(n, 3) 的顏色。"""
    m = head["models"][name]
    f = table[m["first"]:m["first"] + m["count"]].astype(int)
    n = np.array(DIRS)[f[:, 3]]
    a = f[:, 3] // 2
    i = np.arange(len(f))
    pos = np.repeat((f[:, :3] + n * 0.5)[:, None], 4, 1)
    for k, (su, sw) in enumerate(CORNERS):
        pos[i, k, (a + 1) % 3] += su / 2
        pos[i, k, (a + 2) % 3] += sw / 2
    ao = np.stack([f[:, 4] >> (2 * k) & 3 for k in range(4)], 1)
    pal = np.array([[int(c[j:j + 2], 16) for j in (0, 2, 4)] for c in m["pal"]])
    return (pos - np.array(m["mid"])) * m["size"], n, ao, pal[f[:, 5]]


# ---------------------------------------------------------------- 總覽圖

def paint(parts, yaw, pitch, zoom, w, h, base):
    """平行投影、遠的先畫。parts 是 quads 的結果，光照抄 tank.js。"""
    R = A.rot(ax=math.degrees(pitch)) @ A.rot(ay=math.degrees(yaw))
    img = Image.new("RGB", (w * 2, h * 2), (222, 238, 243))
    d = ImageDraw.Draw(img)
    pos, nor, ao, col = (np.concatenate(v) for v in zip(*parts))
    see = (nor @ R.T)[:, 2] > 1e-6
    q, nor, ao, col = pos[see] @ R.T, nor[see], ao[see], col[see]
    light = np.array([-0.42, 0.8, 0.55]) / np.linalg.norm([-0.42, 0.8, 0.55])
    wn = nor @ A.rot(ay=math.degrees(yaw)).T
    lit = 0.70 + 0.46 * np.maximum(wn @ light, 0) + 0.10 * wn[:, 1]
    c = np.clip(col * (lit * (1 - 0.13 * ao.mean(1)))[:, None], 0, 255).astype(int)
    xy = np.stack([w + q[..., 0] * zoom * 2, base * 2 - q[..., 1] * zoom * 2], -1)
    for k in np.argsort(q[..., 2].mean(1)):
        d.polygon([tuple(v) for v in xy[k]], fill=tuple(c[k]))

    def line(a, b, tint, wide=2):
        p = [np.array(v) @ R.T for v in (a, b)]
        d.line([(w + v[0] * zoom * 2, base * 2 - v[1] * zoom * 2) for v in p], fill=tint, width=wide)
    return img, line


def draw_scene(name):
    head, table = read()
    parts = [quads(head, table, "scene-" + name)]
    for i, *at in head["weeds"][name]:
        p, *rest = quads(head, table, f"weed-{i}")
        parts.append((p + np.array(at), *rest))
    img, line = paint(parts, 0.42, 0.22, 30, 440, 330, 295)
    for y, tint in ((0, (120, 150, 165)), (8, (120, 150, 165)), (8 * 0.29, (40, 130, 200))):   # 缸的上下緣、最低水位
        c = [(-5.5, y, 3.9), (5.5, y, 3.9), (5.5, y, -3.9), (-5.5, y, -3.9)]
        for a, b in zip(c, c[1:] + c[:1]):
            line(a, b, tint)
    return img.resize((440, 330), Image.LANCZOS)


def draw_fish(name):
    head, table = read()
    return paint([quads(head, table, name)], -0.35, 0.25, 48, 170, 130, 65)[0].resize((170, 130), Image.LANCZOS)


def contact(pool, names):
    font = ImageFont.truetype("C:/Windows/Fonts/msjh.ttc", 15)
    scenes = [k for k, *_ in SCENES]
    cols, per = 5, 13
    rows = math.ceil(len(names) / per)
    img = Image.new("RGB", (440 * cols, 350 * 2 + 150 * rows), (222, 238, 243))
    d = ImageDraw.Draw(img)
    for i, (k, im) in enumerate(zip(scenes, pool.map(draw_scene, scenes))):
        x, y = i % cols * 440, i // cols * 350
        img.paste(im, (x, y + 20))
        d.text((x + 10, y + 4), "scene-" + k, (40, 50, 70), font)
    for i, (k, im) in enumerate(zip(names, pool.map(draw_fish, names))):
        x, y = i % per * 169, 700 + i // per * 150
        img.paste(im, (x, y + 20))
        row = S.BY_NO.get(int(k[5:]))
        d.text((x + 8, y + 4), f"{k} {row['cat'] if row else '共用'}", (40, 50, 70), font)
    img.save(HERE / "scenes_contact.png")


def main():
    cats = [no for no, _, _ in S.expense_list()]
    with Pool() as pool:
        fish = pool.map_async(bake_fish, [0] + sorted(cats), chunksize=2)
        scenes = pool.map(bake_scene, range(len(SCENES)))
        models = fish.get() + [s[:5] for s in scenes] + [bake_weed(i) for i in range(len(WEEDS))]
        write(models, {s[0][6:]: s[5] for s in scenes})
        head, table = read()
        contact(pool, [m for m in head["models"] if m.startswith("fish-")])
    for name, _, _, _, _, _, lost in scenes:
        if lost:
            print(f"{name} 有 {lost} 格超出缸，切掉了")
    for name in head["models"]:
        p = quads(head, table, name)[0].reshape(-1, 3)
        if not name.startswith("fish-"):
            print(name, head["models"][name]["count"], p.min(0).round(2), p.max(0).round(2))
    size = OUT.stat().st_size
    print(f"{len(head['models'])} 個模型、{len(table)} 面、{size:,} 位元組" + ("，超過 2MB" if size > LIMIT else ""))
    missing = [n for n in cats if f"fish-{n}" not in head["models"]]
    print("少了的分類：", missing or "沒有")


if __name__ == "__main__":
    main()
