"""每週喊價專用的 13 種魚（B01–B13）。立體橢球、算圖、外框都借 make_assets.py，這裡只放造型。

用法：python design/aquarium/make_bid_fish.py [B01 B05 ...]   （不給代號就全部重算）
輸出：design/aquarium/bid_fish/<代號>.png（24 格 x 2 列）與 contact.png（總覽，放大 4 倍）
座標與轉身順序同 make_assets.py。大的魚格子比較大（32／48／64／96），像素大小不變。
"""
import os
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image

import make_assets as ma
from make_assets import OUTLINE, SS, TURNS, WATER, Model, render, rot

OUT = Path(__file__).parent / "bid_fish"
_stamp_small = ma.stamp_eyes


def stamp_eyes(md, V, depth, px, w_id, k_id):
    """3 號以下照原本的畫法；4、5 號是大魚用的大眼睛，同樣白底、瞳孔靠前下方。"""
    cell, hx, eyes = md.cell, V[0, 0], md.eyes
    md.eyes = [e for e in eyes if e[2] <= 3]
    _stamp_small(md, V, depth, px, w_id, k_id)
    md.eyes = eyes
    for p, nrm, size in eyes:
        if size <= 3:
            continue
        s, nz = V @ p, (V @ nrm)[2]
        ix, iy = int((s[0] + cell / 2) * SS), int((cell / 2 - s[1]) * SS)
        if nz < 0.15 or depth[iy, ix] > s[2] + 2.5:
            continue
        cx, cy = int(np.floor(s[0] + cell / 2)), int(np.floor(cell / 2 - s[1]))
        front = abs(hx) < 0.35
        face = (1 if s[0] < 0 else -1) if front else (1 if hx > 0 else -1)
        wide = nz > 0.6 and not front
        w, pw = (size, size - 2) if wide else (size - 1, size - 3 + (size == 4))
        x0, y0 = cx - w // 2, cy - size // 2
        for j in range(size):
            for i in range(w):
                back = i if face > 0 else w - 1 - i     # 0 是靠尾巴那邊
                if wide and j in (0, size - 1) and back in (0, w - 1) and size == 5:
                    continue                            # 大眼睛切掉四個角
                pupil = back >= w - pw and j >= 1
                if size == 5 and wide:
                    pupil = 2 <= back <= 4 and 1 <= j <= 3 and not (back == 2 and j == 1)
                x, y = x0 + i, y0 + j
                if 1 < x < cell - 2 and 1 < y < cell - 2 and px[y, x] >= 0:
                    px[y, x] = k_id if pupil else w_id


ma.stamp_eyes = stamp_eyes


def fin(md, a, b, r0, r1, m, n=(0, 0, 1), z=0.8, **kw):
    """一片由寬到窄的鰭：從 a 長到 b，n 是鰭面朝的方向。轉到側面也不會消失。"""
    a, b, n = (np.array(v, float) for v in (a, b, n))
    d = (b - a) / np.linalg.norm(b - a)
    n = n - d * (n @ d)
    n /= np.linalg.norm(n)
    R = np.stack([d, np.cross(n, d), n], 1)
    k = max(3, int(np.ceil(np.linalg.norm(b - a) / (0.6 * min(r0, r1)))) + 1)
    for t in np.linspace(0, 1, k):
        r = r0 + (r1 - r0) * t
        md.E(a + (b - a) * t, (r, r, z), m, R=R, **kw)


def flap(md, w, pivot, deg, span, up=0.0):
    """鯨豚的尾巴上下擺（魚是左右擺）。"""
    a = deg if w else up
    for p in md.parts:
        if p.wag and p.c[0] < pivot:
            rb = rot(az=a * min(1.0, (pivot - p.c[0]) / span))
            piv = np.array([pivot, 0, 0])
            p.c, p.R = rb @ (p.c - piv) + piv, rb @ p.R


def lattice(u, v, du, dv, r):
    """交錯排列的圓點。"""
    row = np.round(v / dv)
    uu = u + (row % 2) * du / 2
    return (uu - np.round(uu / du) * du) ** 2 + (v - row * dv) ** 2 < r * r


# ---------------------------------------------------------------- 吃喝

def b01(w):  # 鯖魚
    pal = {"body": ((0x5E, 0xE0, 0xC0), (0x22, 0xA8, 0xA4), (0x1A, 0x78, 0x8C)),
           "belly": ((0xFF, 0xFF, 0xFF), (0xDC, 0xE8, 0xF0), (0xA6, 0xBC, 0xD4)),
           "stripe": (0x1C, 0x3C, 0x6C), "fin": ((0x5E, 0xE0, 0xC0), (0x22, 0xA8, 0xA4), (0x1A, 0x78, 0x8C))}

    def pat(m, x, y, z, q):
        if m == "body":
            st = (np.sin(x * 1.75 + 0.9 * np.sin(y * 1.6)) > 0.25) & (y > 0.5) & (x < 7.5)
            return [(y < 0.2, "belly"), (st, "stripe")]
    md = Model(pal, pat, bend=(-3, 34, 6), weight={"stripe": 1.2})
    body = ((2.6, 0, 0), (11.2, 5.0, 4.2))
    md.E(*body, "body")
    md.E((-6.5, 0, 0), (4.6, 2.5, 1.9), "body")
    for s in (1, -1):
        fin(md, (-10.0, 0.3 * s, 0), (-13.2, 5.2 * s, 0), 1.3, 0.8, "fin", g=1)
    fin(md, (4.5, 4.2, 0), (2.4, 7.4, 0), 1.7, 0.8, "fin", g=2, wag=False)
    fin(md, (-3.0, 3.0, 0), (-5.0, 4.8, 0), 1.3, 0.8, "fin", g=2)
    fin(md, (-3.0, -3.0, 0), (-5.0, -4.8, 0), 1.3, 0.8, "fin", g=2)
    md.E((5.0, -1.2, 4.1), (2.3, 1.1, 0.6), "fin", R=rot(ay=30, az=-15), g=3, mirror=True)
    md.eye(9.8, 0.9, body)
    return md


def b02(w):  # 石斑魚
    pal = {"body": ((0xF6, 0xB8, 0x62), (0xD0, 0x7E, 0x38), (0x96, 0x4E, 0x34)),
           "belly": ((0xFF, 0xEE, 0xC8), (0xEC, 0xC8, 0x92), (0xBC, 0x8C, 0x68)),
           "spot": (0x7A, 0x34, 0x2C), "lip": ((0xFF, 0xD8, 0xA0), (0xE4, 0x9C, 0x68)),
           "fin": ((0xF6, 0xB8, 0x62), (0xD0, 0x7E, 0x38), (0x96, 0x4E, 0x34)),
           "edge": (0xFF, 0xE0, 0x80), "mouth": (0x5A, 0x24, 0x34)}

    def pat(m, x, y, z, q):
        if m in ("body", "stock"):
            return [(y < -5.5 - 0.1 * (x - 4), "belly"), (lattice(x, y + 0.4 * x, 5.2, 3.9, 1.25) & (y > -4.5) & (x < 15), "spot")]
        if m == "fin":
            return [((x < -20.0) | (y > 12.6), "edge"), (lattice(x, y, 4, 3, 0.9), "spot")]
    md = Model(pal, pat, bend=(-7, 34, 8), weight={"spot": 1.2})
    body = ((3, 0, 0), (15, 10.6, 8.2))
    md.E(*body, "body")
    head = ((10, -1.0, 0), (9.6, 8.2, 7.4))
    md.E(*head, "body")
    md.E((-10.5, 0, 0), (6.5, 5.0, 3.6), "body")
    md.E((-17.6, 0, 0), (4.4, 7.4, 0.9), "fin", g=1)
    for i in range(7):                                      # 前段硬棘、後段圓鰭
        bx = 8 - 2.6 * i
        fin(md, (bx, 7.0, 0), (bx - 1.6, 12.0 + (1.2 if i in (1, 2, 5) else 0), 0), 1.7, 0.9, "fin", g=2, wag=False)
    fin(md, (-4.5, -7.4, 0), (-8.0, -11.6, 0), 2.8, 1.7, "fin", g=2, wag=False)
    fin(md, (6.0, -8.0, 3.0), (2.5, -12.8, 4.0), 1.8, 1.0, "fin", g=3, mirror=True, wag=False)
    md.E((3.6, -2.6, 8.3), (4.0, 3.3, 0.8), "fin", R=rot(ay=32, az=-20), g=4, mirror=True)
    md.E((18.0, -1.0, 0), (2.6, 1.4, 4.2), "lip", g=5)      # 上唇
    md.E((16.6, -2.8, 0), (3.4, 1.0, 4.9), "mouth", g=5)
    md.E((17.8, -4.8, 0), (3.2, 1.6, 4.6), "lip", g=5)      # 下巴比上唇突出
    md.eye(12.0, 3.0, head, size=4)
    return md


def b03(w):  # 黑鮪魚
    navy = ((0x5C, 0x86, 0xDC), (0x2C, 0x46, 0x9C), (0x1C, 0x2A, 0x68))
    pal = {"body": navy, "fin": navy,
           "side": ((0xD8, 0xF0, 0xFF), (0x94, 0xBC, 0xE4), (0x60, 0x86, 0xBC)),
           "belly": ((0xFF, 0xFF, 0xFF), (0xDC, 0xE6, 0xF2), (0xA4, 0xB4, 0xD0)),
           "yellow": ((0xFF, 0xEC, 0x6A), (0xF8, 0xBE, 0x30), (0xC4, 0x84, 0x2C)), "line": (0x1C, 0x2A, 0x68)}

    def pat(m, x, y, z, q):
        if m == "body":
            lim = 1.2 + 0.05 * (x - 3)
            gill = (np.abs(np.hypot((x - 21) / 1.0, y / 1.1) - 9.0) < 0.55) & (x < 16) & (np.abs(y) < 6)
            return [(y < lim, "side"), (y < lim - 3.4, "belly"), (gill, "line"),
                    ((np.abs(y + 2.6 - 0.10 * (28 - x)) < 0.5) & (x > 22.5), "line")]
    md = Model(pal, pat, bend=(-9, 30, 14))
    body = ((4.5, 0, 0), (24.2, 11.8, 9.8))
    md.E(*body, "body")
    md.E((-12.5, 0, 0), (11, 6.0, 4.4), "body")
    md.E((-20.5, 0, 0), (5, 2.2, 2.0), "body")
    for s in (1, -1):                                       # 彎月尾
        md.chain([(-23.0, 0, 0), (-25.2, 6.5 * s, 0), (-28.4, 13.0 * s, 0)], [2.4, 1.9, 0.9], "fin", zs=0.6, g=1)
        fin(md, (-4.0, 9.0 * s, 0), (-10.0, 17.5 * s, 0), 2.8, 0.9, "yellow", g=2, wag=False)
        for i in range(4):
            bx = -11.0 - 2.9 * i
            yy = (6.4 - 1.15 * i) * s
            fin(md, (bx, yy, 0), (bx - 1.4, yy + 1.5 * s, 0), 1.1, 0.8, "yellow", g=3)
    fin(md, (8.0, 10.0, 0), (3.0, 16.0, 0), 3.2, 1.0, "fin", g=2, wag=False)
    fin(md, (3.5, 9.8, 0), (0.0, 12.6, 0), 2.4, 1.0, "fin", g=2, wag=False)
    fin(md, (11.0, -2.0, 9.4), (-1.0, -4.6, 13.2), 2.4, 1.0, "fin", n=(0.3, 0.3, 1), g=4, mirror=True, wag=False)
    md.eye(21.2, 2.2, body, size=5)
    return md


# ---------------------------------------------------------------- 交通

def b04(w):  # 沙丁魚
    pal = {"body": ((0x7A, 0xB4, 0xFF), (0x3A, 0x6C, 0xDC), (0x28, 0x46, 0x9C)),
           "silver": ((0xFF, 0xFF, 0xFF), (0xD4, 0xE2, 0xF2), (0x9C, 0xB0, 0xD4)),
           "gold": (0xFF, 0xD8, 0x5A), "dot": (0x28, 0x2E, 0x5C),
           "fin": ((0xB4, 0xD0, 0xF8), (0x7A, 0x9E, 0xDC))}

    def pat(m, x, y, z, q):
        if m == "body":
            dots = (np.abs((x % 4.0) - 2.0) < 1.0) & (np.abs(y + 1.0) < 1.0) & (x < 6.2) & (x > -7)
            return [(y < 1.4, "silver"), ((y < 1.7) & (y > 0.8) & (x < 7), "gold"), (dots, "dot")]
    md = Model(pal, pat, bend=(-3, 34, 6), weight={"dot": 1.5, "gold": 1.3})
    body = ((3.0, 0, 0), (10.0, 4.0, 3.1))
    md.E(*body, "body")
    md.E((-6.0, 0, 0), (4.6, 2.2, 1.6), "body")
    md.E((11.6, -0.8, 0), (1.9, 1.5, 1.6), "silver")        # 往前翹的下巴
    for s in (1, -1):
        fin(md, (-9.4, 0.3 * s, 0), (-12.8, 4.2 * s, 0), 1.3, 0.8, "fin", g=1)
    fin(md, (1.8, 3.4, 0), (-0.6, 6.0, 0), 1.6, 0.8, "fin", g=2, wag=False)
    fin(md, (-1.5, -3.2, 0), (-3.2, -5.0, 0), 1.2, 0.8, "fin", g=2, wag=False)
    md.eye(9.2, 0.8, body)
    return md


def b05(w):  # 旗魚
    blue = ((0x62, 0xA8, 0xF8), (0x2C, 0x5C, 0xCC), (0x20, 0x38, 0x88))
    pal = {"body": blue, "fin": blue,
           "belly": ((0xFF, 0xFF, 0xFF), (0xD8, 0xE4, 0xF2), (0xA0, 0xB2, 0xD4)),
           "sail": ((0x8E, 0x7C, 0xFF), (0x5A, 0x4C, 0xDC), (0x3C, 0x30, 0x9C)), "dot": (0x2A, 0x20, 0x6C),
           "bar": (0x7C, 0xD8, 0xFF), "bill": ((0x9C, 0xB4, 0xDC), (0x5C, 0x74, 0xB0))}

    def pat(m, x, y, z, q):
        if m == "body":
            return [(y < -5.6, "belly"), ((np.sin(x * 1.45) > 0.55) & (y > -5.2) & (y < -1.6) & (x < 6), "bar")]
        if m == "sail":
            return [(lattice(x + 0.3 * y, y, 4.2, 3.2, 1.0) & (y > 2.4), "dot")]
    md = Model(pal, pat, bend=(-6, 32, 7), weight={"dot": 1.3})
    y0 = -5.0
    body = ((1.0, y0, 0), (12.0, 4.8, 4.0))
    md.E(*body, "body")
    md.E((-9.5, y0, 0), (5.6, 2.6, 2.0), "body")
    md.seg((11.0, y0 + 0.4, 0), (21.0, y0 + 2.0, 0), 1.7, 0.75, "bill")
    md.seg((10.6, y0 - 1.4, 0), (14.0, y0 - 1.2, 0), 1.3, 0.8, "bill")
    for s in (1, -1):
        fin(md, (-14.2, y0, 0), (-19.6, y0 + 8.6 * s, 0), 1.7, 0.85, "fin", g=1)
    hs = [6.5, 12.5, 15.0, 15.8, 15.8, 15.2, 13.8, 12.0, 9.4, 6.0]
    for i, h in enumerate(hs):                              # 一整面背帆
        bx = 7.8 - 1.85 * i
        fin(md, (bx, y0 + 3.2, 0), (bx - 3.2, y0 + 3.2 + h, 0), 1.5, 1.2, "sail", g=2, wag=False)
    md.seg((5.0, y0 - 3.8, 1.2), (-1.5, y0 - 9.0, 2.0), 0.85, 0.75, "fin", g=3, mirror=True, wag=False)
    fin(md, (5.0, y0 - 1.8, 3.6), (-0.5, y0 - 4.2, 6.6), 1.5, 0.8, "fin", n=(0, 0.4, 1), g=4, mirror=True, wag=False)
    fin(md, (-6.0, y0 - 2.4, 0), (-8.6, y0 - 5.8, 0), 1.5, 0.8, "fin", g=3, wag=False)
    md.eye(8.8, y0 + 1.2, body, size=3)
    return md


def b06(w):  # 鯨鯊
    skin = ((0x74, 0xA4, 0xD4), (0x3E, 0x6C, 0xA8), (0x2A, 0x48, 0x7C))
    pal = {"body": skin, "fin": skin, "dot": (0xF4, 0xFA, 0xFF),
           "belly": ((0xFF, 0xFF, 0xFF), (0xDC, 0xE6, 0xF0), (0xA8, 0xB8, 0xD0)),
           "mouth": (0x24, 0x26, 0x4C), "gill": (0x2A, 0x48, 0x7C)}

    def pat(m, x, y, z, q):
        if m == "body":
            back = y > -3.6
            arc = np.arctan2(y, np.abs(z) + 1e-6) * 9
            small = lattice(x, arc, 4.0, 3.4, 0.85) & (x > 15) & ~((np.abs(x - 20.6) < 4) & (np.abs(y) < 3.4))
            big = lattice(x, arc, 6.4, 4.6, 1.3) & (x <= 13) & (x > -21)
            gill = (np.abs(((x - 7) % 2.6) - 1.3) < 0.45) & (x > 7) & (x < 14.8) & (y > -3.2) & (y < 2.6)
            return [(~back, "belly"), (back & (small | big) & ~((x > 6.6) & (x < 15) & (y < 3)), "dot"),
                    (gill, "gill"), ((np.abs(y + 1.6) < 0.95) & (x > 24.0), "mouth")]
        if m == "fin":
            return [(lattice(x, y, 7, 5.0, 1.1) & (x > -14) & (y > 8), "dot")]
    md = Model(pal, pat, bend=(-8, 28, 14), pitch=8, weight={"dot": 1.35})
    md.E((5, 0, 0), (20, 9.6, 9.6), "body")
    head = ((16.5, -0.2, 0), (12.0, 7.6, 11.0))
    md.E(*head, "body")
    md.E((-11, 0.8, 0), (13, 6.0, 5.0), "body")
    md.E((-20, 1.4, 0), (5.5, 2.9, 2.4), "body")
    md.chain([(-22.5, 2.0, 0), (-25.6, 8.0, 0), (-28.0, 15.0, 0)], [2.9, 2.3, 1.0], "fin", zs=0.55, g=1)
    fin(md, (-23.0, 0.8, 0), (-26.6, -7.0, 0), 2.3, 1.0, "fin", z=1.0, g=1)
    fin(md, (-1.5, 8.0, 0), (-7.0, 16.0, 0), 4.0, 1.1, "fin", z=1.1, g=2, wag=False)
    fin(md, (-13.5, 5.4, 0), (-16.8, 9.4, 0), 2.2, 0.9, "fin", z=0.9, g=2)
    fin(md, (6.5, -4.5, 8.0), (-3.0, -11.0, 17.0), 3.6, 1.2, "fin", n=(0, 1, 0.5), z=1.0, g=3, mirror=True, wag=False)
    fin(md, (-12.0, -3.4, 2.0), (-15.6, -7.6, 4.0), 1.8, 0.9, "fin", g=3, mirror=True)
    md.eye(20.6, 0.0, head, size=4)
    return md


# ---------------------------------------------------------------- 玩樂

def b07(w):  # 水母
    pal = {"bell": ((0xFF, 0xD4, 0xF4), (0xF0, 0x8C, 0xDC), (0xB4, 0x5C, 0xC4)),
           "spot": (0xFF, 0xF4, 0xFF), "rim": ((0xFF, 0xF0, 0xB4), (0xFF, 0xC4, 0x70)),
           "arm": ((0xFF, 0xF0, 0xFC), (0xE4, 0xB4, 0xF0)), "tent": ((0xD8, 0x90, 0xF4), (0x9C, 0x60, 0xD4))}

    def pat(m, x, y, z, q):
        if m == "bell":
            a = np.arctan2(z, x)
            return [(((np.abs((a * 6 / np.pi) % 2 - 1) < 0.34) & (np.abs(q[:, 1] - 0.62) < 0.13)), "spot")]
    md = Model(pal, pat, pitch=8, weight={"spot": 1.3})
    r, h, cy = (10.2, 10.6, 3.0) if w else (11.6, 9.6, 3.4)
    bell = ((0, cy, 0), (r, h, r))
    md.E(*bell, "bell", clip=lambda l: l[:, 1] > -3.2)
    k = np.sqrt(1 - (3.0 / h) ** 2)
    for i in range(12):
        a = np.radians(30 * i + 15)
        md.E(((r * k - 1.0) * np.cos(a), cy - 3.2, (r * k - 1.0) * np.sin(a)), (2.6, 1.7, 2.6), "rim", g=1)
    s = 1.8 if w else -1.2
    for i in range(6):                                      # 外圈細觸手
        a = np.radians(60 * i + 30)
        c, d = np.cos(a), np.sin(a)
        end = -9.6 if i % 2 else -11.6
        md.chain([(8.0 * c, 0, 8.0 * d), (7.6 * c + s, -5, 7.6 * d), (8.2 * c - s, end, 8.2 * d)],
                 [1.0, 0.9, 0.8], "tent", g=2 + i % 2)
    for i in range(3):                                      # 中間的花邊口腕
        a = np.radians(120 * i)
        c, d = 2.8 * np.cos(a), 2.8 * np.sin(a)
        for j in range(6):
            md.E((c + (1.0 if (j + w) % 2 else -1.0), -1.5 - 1.8 * j, d), (1.7 - 0.12 * j, 1.4, 1.5), "arm", g=5 + i)
    md.eye(8.8, 3.4, bell, fwd=0)
    return md


def b08(w):  # 章魚
    pal = {"body": ((0xFF, 0x9C, 0x78), (0xF0, 0x58, 0x48), (0xB4, 0x34, 0x50)),
           "spot": (0xFF, 0xC8, 0x90), "arm": ((0xFF, 0x9C, 0x78), (0xF0, 0x58, 0x48), (0xB4, 0x34, 0x50)),
           "sucker": ((0xFF, 0xF0, 0xDC), (0xFF, 0xC4, 0xB4)), "mouth": (0x7C, 0x20, 0x44)}

    def pat(m, x, y, z, q):
        if m == "top":
            v = np.arctan2(z, x + 3) * 11
            return [(lattice(v, y, 8.6, 5.0, 1.3) & (y > 5), "spot")]
        if m == "arm":
            return [(q[:, 1] < -0.45, "sucker")]
    pal["top"] = pal["body"]
    md = Model(pal, pat, pitch=10, weight={"spot": 1.3})
    md.E((-2.5, 8.0, 0), (12.0, 11.5, 11.5), "top")
    head = ((0.8, -1.5, 0), (10.0, 7.4, 9.2))
    md.E(*head, "body")
    for i in range(8):
        a = np.radians(45 * i + 22.5)
        c, d = np.cos(a), np.sin(a)
        up = (1 if (i + w) % 2 else 0)
        pts = [(5 * c, -5.5, 5 * d), (11 * c, -11.0, 11 * d), (15.5 * c, -14.6 + up, 15.5 * d),
               (18.6 * c, -13.0 + 2.5 * up, 18.6 * d), (19.2 * c, -9.6 + 3.5 * up, 19.2 * d)]
        md.chain(pts, [3.4, 2.9, 2.2, 1.6, 1.1], "arm", g=2 + i)
    md.E((10.2, -3.6, 0), (1.8, 1.7, 1.9), "mouth", g=1)
    md.eye(6.2, 0.6, head, size=5)
    return md


def b09(w):  # 海豚
    skin = ((0x9C, 0xD4, 0xFF), (0x4C, 0x94, 0xDC), (0x30, 0x62, 0xAC))
    pal = {"body": skin, "fin": skin,
           "belly": ((0xFF, 0xFF, 0xFF), (0xE2, 0xEE, 0xF8), (0xAE, 0xC4, 0xE0)), "smile": (0x24, 0x3C, 0x78)}

    def pat(m, x, y, z, q):
        if m == "body":
            lip = -2.6 + 0.07 * np.clip(21 - x, 0, 9) ** 2
            return [(y < -1.6 - 0.02 * (x - 6), "belly"), ((x > 19) & (y < lip), "belly"),
                    ((np.abs(y - lip) < 0.7) & (x > 14.6), "smile")]
    md = Model(pal, pat, pitch=8, weight={"smile": 1.4})
    md.E((3.0, 0, 0), (19.0, 9.4, 8.6), "body")
    head = ((14.5, 0.8, 0), (10.0, 8.0, 7.4))
    md.E(*head, "body")
    md.seg((21.0, -2.0, 0), (27.4, -2.6, 0), 3.4, 2.0, "body")
    md.E((-11.0, 0.2, 0), (11.0, 5.8, 4.8), "body")
    md.E((-19.0, 0.4, 0), (6.0, 3.0, 2.6), "body")
    fin(md, (-22.0, 0.4, 0), (-27.2, 0.8, 9.6), 2.8, 1.2, "fin", n=(0.35, 1, 0), z=1.0, g=1, mirror=True)
    md.chain([(-1.0, 7.4, 0), (-4.6, 12.0, 0), (-9.4, 15.0, 0)], [3.6, 2.4, 1.0], "fin", zs=0.4, g=2, wag=False)
    fin(md, (8.5, -4.8, 6.4), (0.5, -13.0, 11.0), 2.8, 1.1, "fin", n=(0.3, 0.4, 1), z=1.0, g=3, mirror=True, wag=False)
    flap(md, w, -2, -14, 18, up=16)
    md.eye(17.2, 2.4, head, size=5)
    return md


# ---------------------------------------------------------------- 購物

def b10(w):  # 箱魨
    yel = ((0xFF, 0xF2, 0x78), (0xFF, 0xCC, 0x2E), (0xD2, 0x8E, 0x28))
    pal = {k: yel for k in ("side", "front", "top", "edge", "body")}
    pal |= {"dot": (0x34, 0x2C, 0x4C), "lip": ((0xFF, 0xB0, 0x8C), (0xE4, 0x78, 0x64)),
            "fin": ((0xFF, 0xE2, 0xA0), (0xF4, 0xA4, 0x4C))}
    X, Y, Z, x0 = 7.6, 6.6, 6.2, 2.0
    SPOTS = ((-3, 4.8), (1, 4.8), (5, 4.8), (-1, 1.7), (4, 1.7), (-3, -3.4), (6, -3.4))   # 對齊像素，側面才會是整齊的方點

    def pat(m, x, y, z, q):
        if m == "side":
            return [(sum((np.abs(x - u) < 1) & (np.abs(y - v) < 1.03) for u, v in SPOTS) > 0, "dot")]
        if m == "top":
            return [(lattice(x - 0.5, z, 6.0, 4.4, 1.3), "dot")]
        if m == "front":
            return [(lattice(z, y - 0.5, 6.0, 4.0, 1.25) & (x < 0), "dot")]
    md = Model(pal, pat, bend=(-6, 38, 4), pitch=14, weight={"dot": 1.5})

    def face(c, a, b, m, R):                                # 平的面：大圓盤切成方形
        md.E(c, (a * 2.2, b * 2.2, 0.7), m, R=R, clip=lambda l: (np.abs(l[:, 0]) < a) & (np.abs(l[:, 1]) < b), wag=False)
    for s in (1, -1):
        face((x0, 0, Z * s), X, Y, "side", np.eye(3))
        face((x0, Y * s, 0), X, Z, "top", rot(ax=90))
        face((x0 + X * s, 0, 0), Z, Y, "front", rot(ay=90))
    e = 0.9
    for sy in (1, -1):                                      # 圓角的稜線
        for sz in (1, -1):
            md.seg((x0 - X, Y * sy, Z * sz), (x0 + X, Y * sy, Z * sz), e, e, "edge", wag=False)
        for sx in (1, -1):
            md.seg((x0 + X * sx, Y * sy, -Z), (x0 + X * sx, Y * sy, Z), e, e, "edge", wag=False)
    for sx in (1, -1):
        for sz in (1, -1):
            md.seg((x0 + X * sx, -Y, Z * sz), (x0 + X * sx, Y, Z * sz), e, e, "edge", wag=False)
    md.E((x0 + X + 1.4, -3.2, 0), (2.0, 1.8, 2.6), "lip", g=4)
    md.E((-7.4, -0.6, 0), (3.4, 2.2, 2.0), "body")
    md.E((-11.0, -0.6, 0), (2.9, 5.0, 0.8), "fin", g=1)
    fin(md, (-2.6, Y, 0), (-4.6, Y + 3.4, 0), 1.6, 1.1, "fin", g=2, wag=False)
    fin(md, (-2.6, -Y, 0), (-4.6, -Y - 2.6, 0), 1.4, 1.0, "fin", g=2, wag=False)
    md.E((1.6, -2.6, Z + 1.3), (2.3, 1.7, 0.6), "fin", R=rot(ay=35, az=-20 + 30 * w), g=3, mirror=True)
    md.eye_at((x0 + X - 0.9, 2.6, Z - 0.2), (0.7, 0, 0.72), 3)
    return md


def b11(w):  # 龍蝦
    red = ((0xFF, 0x86, 0x54), (0xE2, 0x3C, 0x34), (0x9C, 0x22, 0x40))
    pal = {"red": red, "claw": red, "pale": ((0xFF, 0xDC, 0xA0), (0xF0, 0xA4, 0x68)), "dot": (0xFF, 0xC0, 0x7C),
           "feel": ((0xFF, 0xA0, 0x6C), (0xE2, 0x3C, 0x34))}

    def pat(m, x, y, z, q):
        if m == "red":
            return [(q[:, 1] < -0.45, "pale")]
        if m == "claw":
            return [(lattice(x, z, 4.2, 3.2, 0.8) & (q[:, 1] > 0.3), "dot")]
    md = Model(pal, pat, pitch=26, weight={"dot": 1.2})
    y0 = -2.0
    md.E((2.0, y0 + 1.0, 0), (8.6, 4.8, 5.0), "red", g=1)
    md.E((8.6, y0 + 1.8, 0), (3.6, 2.2, 2.4), "red", g=1)
    curl = 0.55 if w else 0.0
    for i in range(6):                                      # 一節一節的尾巴
        t = i / 5
        c = (-6.0 - 2.0 * i + curl * i * 0.4, y0 + 0.6 - 2.2 * t * t - curl * i * 0.8, 0)
        md.E(c, (2.3, 3.9 - 1.5 * t, 4.7 - 1.6 * t), "red", g=2 + i % 2)
    tx, ty = c[0] - 1.0, c[1]
    for a in (-58, -29, 0, 29, 58):                         # 尾扇
        d = np.array([-np.cos(np.radians(a)), -0.15 - curl * 0.7, np.sin(np.radians(a))])
        fin(md, (tx, ty, 0), np.array([tx, ty, 0]) + d * 3.6, 1.3, 1.9, "red", n=(0, 1, 0), z=0.9, g=4 + (a // 29) % 2)
    o = 0.8 if w else 0.0
    md.chain([(6.0, y0 - 0.6, 4.0), (8.0, y0 - 0.8, 8.6), (11.0, y0 - 0.2, 9.6)], [1.5, 1.5, 1.7], "claw", g=6, mirror=True)
    md.E((12.6, y0 - 0.4, 9.0), (3.8, 3.7, 3.0), "claw", g=7, mirror=True)
    md.chain([(14.6, y0 + 1.4, 9.0), (17.2, y0 + 3.4 + o, 8.4), (19.2, y0 + 2.6 + o, 7.6)], [2.3, 1.9, 0.9], "claw", g=7, mirror=True)
    md.chain([(14.8, y0 - 2.2, 8.6), (17.2, y0 - 2.8 - o, 8.0), (18.8, y0 - 1.6 - o, 7.4)], [1.7, 1.4, 0.9], "claw", g=8, mirror=True)
    for i in range(4):
        sw = (1.2 if i % 2 else -1.2) * (1 if w else -0.4)
        bx = 5.0 - 2.7 * i
        md.chain([(bx, y0 - 1.5, 3.4), (bx - 0.4 + sw * .5, y0 - 0.8, 7.8), (bx - 1.2 + sw, y0 - 6.0, 10.2)], [1.0, 0.95, 0.8], "feel",
                 g=8 + i % 2, mirror=True)
    s = 1.3 if w else 0
    md.chain([(11.0, y0 + 1.6, 0.8), (13.0, y0 + 9.0, 1.6), (7.0, y0 + 14.0 - s, 5.4), (-1.0, y0 + 15.5 - s, 7.4), (-8, y0 + 14.0 - s, 9)],
             [0.9, 0.8, 0.8, 0.75, 0.75], "feel", g=10, mirror=True)
    md.E((9.0, y0 + 3.4, 3.0), (1.7, 1.7, 1.5), "red", g=1, mirror=True)      # 眼柄
    md.eye_at((9.8, y0 + 4.2, 4.2), (0.65, 0.25, 0.7), 3)
    return md


def b12(w):  # 大王烏賊
    skin = ((0xFF, 0x8E, 0xB0), (0xD4, 0x3C, 0x7C), (0x8C, 0x28, 0x68))
    pal = {"body": skin, "fin": skin, "arm": skin, "spot": (0x8C, 0x28, 0x68),
           "club": ((0xFF, 0xF0, 0xF4), (0xFF, 0xC4, 0xD6), (0xD8, 0x8C, 0xB0))}

    def pat(m, x, y, z, q):
        if m == "body":
            return [(lattice(x, y, 5.6, 4.0, 1.0) & (x < -1) & (x > -11), "spot")]
    md = Model(pal, pat, weight={"spot": 1.2})
    # 外套膜：長圓錐，前緣一圈突出，比頭寬
    md.chain([(1.0, 0, 0), (-5.0, 0, 0), (-14.0, 0, 0), (-28.3, 0, 0)], [6.4, 6.8, 5.0, 0.9], "body")
    # 尾端的菱形鰭：鰭面斜著擺，側面看一片在上、一片在下
    a = np.radians(50 if w else 66)
    for s in (1, -1):
        d = np.array([0, np.sin(a), -np.cos(a)]) * s
        for bx in np.arange(-11.5, -25.6, -0.8):
            h = np.interp(bx, [-26, -18.5, -11.5], [1.6, 13.0, 4.5])
            fin(md, np.array([bx, 0, 0]) + d, np.array([bx, 0, 0]) + d * h, 1.1, 1.1, "fin",
                n=(0, np.cos(a), np.sin(a)), z=0.8, g=1)
    head = ((9.0, 0, 0), (4.4, 4.5, 4.6))
    md.E(*head, "body", g=2)
    md.E((9.6, 0.4, 3.4), (2.7, 2.7, 2.2), "body", g=2, mirror=True)
    sw = 1.2 if w else 0.0
    # 八隻短腕（左右各四），越往前越張開，中間露出水色
    for i, (y0, z0, y1, z1, x1) in enumerate(((3.0, 1.4, 12.5, 3.5, 19.0), (1.6, 2.8, 6.0, 8.5, 21.0),
                                              (-1.6, 2.8, -6.0, 8.5, 21.0), (-3.0, 1.4, -12.5, 3.5, 19.0))):
        pts = []
        for t in np.linspace(0, 1, 7):
            e = t ** 0.75
            pts.append((11.5 + (x1 - 11.5) * t, y0 + (y1 - y0) * e + sw * np.sin(3 * t) * (1 if i % 2 else -1), z0 + (z1 - z0) * e))
        md.chain(pts, np.linspace(1.35, 0.8, 7), "arm", g=3 + i, mirror=True)
    # 兩條長觸腕，並排往前，到末端才分開，末端是槳
    for s in (1, -1):
        y1 = 4.2 * s - sw * 0.6
        md.chain([(12, 0, 0.8 * s), (20, 0, 1.6 * s), (23.0, y1 * 0.55, 2.4 * s)], [1.1, 0.9, 0.9], "arm", g=8)
        md.E((25.8, y1, 2.8 * s), (3.3, 1.9, 1.4), "club", tilt=24 * s, g=9)
    md.eye_at((9.8, 0.4, 5.6), (0.45, 0, 0.9), 5)
    return md


# ---------------------------------------------------------------- 一個月守住 3 週

def b13(w):  # 藍鯨
    skin = ((0x84, 0xBC, 0xF4), (0x3E, 0x78, 0xC8), (0x2A, 0x4E, 0x94))
    pal = {"body": skin, "fin": skin, "fleck": (0x62, 0x9C, 0xE4),
           "belly": ((0xF8, 0xFC, 0xFF), (0xCC, 0xE0, 0xF4), (0x94, 0xB0, 0xD8)),
           "groove": (0x6C, 0x90, 0xC8), "lip": (0x20, 0x30, 0x64)}

    def pat(m, x, y, z, q):
        if m != "body":
            return None
        lip = 0.8 - 0.012 * np.clip(43 - x, 0, 40) ** 2 * 0.55
        jaw = x > 17.5
        low = np.where(jaw, y < lip, y < -4.6 - 0.10 * (17 - x) * (x < 0))
        ang = np.degrees(np.arctan2(-(y - 2), np.abs(z) + 1e-6))
        grv = low & (x > -12) & (np.abs((ang / 11.5) % 1 - 0.5) < 0.17)
        fl = lattice(x + 2 * np.sin(y), y, 7.5, 4.2, 1.15) & ~low & (x < 14)
        return [(low, "belly"), (grv, "groove"), (fl, "fleck"), (jaw & (np.abs(y - lip) < 0.6), "lip")]
    md = Model(pal, pat, pitch=8, weight={"groove": 1.35, "lip": 1.4})
    md.E((10.0, 0, 0), (31.0, 14.4, 13.6), "body")
    head = ((22.0, 0.0, 0), (22.0, 12.4, 12.8))
    md.E(*head, "body")
    md.E((-14.0, 0.8, 0), (21.0, 9.4, 8.2), "body")
    md.E((-25.0, 1.2, 0), (13.0, 5.4, 4.6), "body")
    md.E((-34.0, 1.6, 0), (6.5, 2.9, 2.6), "body")
    fin(md, (-36.5, 1.6, 0), (-41.4, 7.0, 13.0), 4.0, 1.5, "fin", n=(0.5, 1, -0.3), z=1.2, g=1, mirror=True)
    md.chain([(-20.0, 7.6, 0), (-23.0, 10.6, 0), (-26.0, 12.0, 0)], [2.6, 1.8, 1.0], "fin", zs=0.5, g=2)
    fin(md, (9.0, -7.0, 10.6), (-6.0, -17.0, 18.0), 4.0, 1.4, "fin", n=(0.3, 0.6, 1), z=1.2, g=3, mirror=True, wag=False)
    md.E((20.0, 12.2, 0), (3.2, 1.4, 2.0), "body")           # 噴氣孔的小隆起
    flap(md, w, -8, -20, 28, up=4)
    md.eye(27.0, 2.2, head, size=5, fwd=0.7)
    return md


FISH = {"B01": b01, "B02": b02, "B03": b03, "B04": b04, "B05": b05, "B06": b06, "B07": b07, "B08": b08,
        "B09": b09, "B10": b10, "B11": b11, "B12": b12, "B13": b13}
CELL = dict(zip(FISH, (32, 48, 64, 32, 48, 64, 32, 48, 64, 32, 48, 64, 96)))


def make_sheet(key):
    cell = CELL[key]
    sheet = np.zeros((cell * 2, cell * TURNS, 4), np.uint8)
    for w in (0, 1):
        for t in range(TURNS):
            md = FISH[key](w)
            md.cell = cell
            sheet[w * cell:(w + 1) * cell, t * cell:(t + 1) * cell] = render(md.finish(w), 2 * np.pi * t / TURNS)[0]
    Image.fromarray(sheet, "RGBA").save(OUT / f"{key}.png")


def check(key):
    """尺寸、透明度、每格不是空的、每格最外圈沒有像素；回報側面佔多寬。"""
    cell, bad = CELL[key], []
    im = Image.open(OUT / f"{key}.png")
    a = np.array(im)[..., 3]
    if im.mode != "RGBA" or im.size != (cell * TURNS, cell * 2):
        return [f"尺寸不對 {im.mode} {im.size}"], ""
    if not np.isin(a, (0, 255)).all():
        bad.append("有半透明")
    for w in (0, 1):
        for t in range(TURNS):
            c = a[w * cell:(w + 1) * cell, t * cell:(t + 1) * cell] > 0
            if not c.any():
                bad.append(f"第 {w} 列第 {t} 格是空的")
            for name, line in (("上", c[0]), ("下", c[-1]), ("左", c[:, 0]), ("右", c[:, -1])):
                if line.any():
                    bad.append(f"第 {w} 列第 {t} 格碰到{name}邊")
    ys, xs = np.where(a[:cell, :cell] > 0)
    return bad, f"側面 {np.ptp(xs) + 1}x{np.ptp(ys) + 1} / {cell}"


def contact():
    zoom, gap, picks = 4, 8, range(0, TURNS, 3)
    out = Image.new("RGBA", (max(CELL.values()) * len(picks) * zoom, sum(c * zoom + gap for c in CELL.values())), WATER)
    y = 0
    for key, cell in CELL.items():
        sheet, u = Image.open(OUT / f"{key}.png"), cell * zoom
        for i, t in enumerate(picks):
            c = sheet.crop((t * cell, 0, (t + 1) * cell, cell)).resize((u, u), Image.NEAREST)
            out.alpha_composite(c, (i * u, y))
        y += u + gap
    out.save(OUT / "contact.png")


def main():
    OUT.mkdir(exist_ok=True)
    keys = sys.argv[1:] or list(FISH)
    with Pool(min(8, os.cpu_count() or 1)) as pool:
        pool.map(make_sheet, keys, chunksize=1)
    ok = True
    for key in FISH:
        bad, note = check(key)
        ok &= not bad
        print(key, note, "；".join(bad[:6]) or "通過", f"（共 {len(bad)} 個問題）" if bad else "")
    contact()
    print("檢查：" + ("全部通過" if ok else "有問題"))


if __name__ == "__main__":
    main()
