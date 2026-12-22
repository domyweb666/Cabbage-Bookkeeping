"""記帳小魚 67 個品種：每個支出分類一種，全彩、16x16 一格的轉身圖。

做法跟 make_assets.py 一樣（橢球拼立體、正交投影、三階明暗、深色外框），直接共用它的函式。
格式跟 FishSheet-Small 完全一樣：384x32，兩列各 24 格；第 0 格頭朝右、6 朝鏡頭、12 朝左、18 背對；
第 0 列尾巴居中、第 1 列尾巴擺一邊。差別只在這些自己帶顏色，app 不用再染色。

分類清單照 ios/Packages/FinanceCore/Sources/FinanceCore/Categories.swift 的 .expense（1–12、101–155）。
每個分組一種「家族體型」（FAMILY），組內用下面 ROWS 那張表的配色、花紋、小特徵區分；
只有霓虹燈魚和旗魚是另外寫的。

用法：python design/aquarium/make_small_fish.py
輸出：
  ios/AIFinance/Resources/Assets.xcassets/Aquarium/FishSheet-Small-<編號>.imageset        384x32
  ios/AIFinance/Resources/Assets.xcassets/Aquarium/Fish-Small-<編號>.imageset             16x16 側面（頭朝右）
  ios/AIFinance/Resources/Assets.xcassets/Aquarium/FishSheet-Small-<編號>-Rare.imageset   稀有色，格式同上
  ios/AIFinance/Resources/Assets.xcassets/Aquarium/Fish-Small-<編號>-Rare.imageset        稀有色側面
  design/aquarium/small_fish_species.json                                                 編號、分類、魚名
  design/aquarium/small_fish_contact_<n>.png                                              總覽（淺藍底、放大 6 倍）
  design/aquarium/small_fish_rare_contact.png                                             一般色、稀有色並排
跑完會自己檢查：268 個 imageset 都在、尺寸、alpha、魚名不重複、有沒有碰到格子邊、稀有色跟原色有沒有分開。
"""
import json
import os
import re
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from make_assets import HERE, OUTLINE, ROOT, TURNS, XCASSETS, Model, fan, render, rot, save_imageset, view

CELL = 16
BG = (0xBF, 0xE3, 0xF2, 255)
SWIFT = ROOT / "ios" / "Packages" / "FinanceCore" / "Sources" / "FinanceCore" / "Categories.swift"
GROUPS = ["吃喝", "交通", "住家", "購物", "玩樂", "身體", "家人與人情", "學習與工作", "錢"]
HATCH_NAMES = {"孔雀魚", "小丑魚", "蝴蝶魚", "海龜", "清潔蝦", "鸚哥魚", "魟魚", "藍倒吊", "神仙魚", "雀鯛", "獅子魚",
               "飛魚", "海葵", "寄居蟹", "海星", "燈籠魚", "鮟鱇魚", "皇帶魚", "河豚", "海馬", "翻車魚"}


# ---------------------------------------------------------------- 顏色

def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def tones(h, n=3):
    """一個主色 → 亮、中、暗三階（暗的偏冷一點）。"""
    c = rgb(h)
    lum = 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]
    if lum > 232:
        hi, lo = (255, 255, 255), (int(c[0] * 0.80), int(c[1] * 0.84), int(c[2] * 0.92))
        c = mix(c, (255, 255, 255), 0.0)
    elif lum < 70:
        hi, lo = mix(c, (255, 255, 255), 0.26), (int(c[0] * 0.80), int(c[1] * 0.78), int(c[2] * 0.86))
    else:
        hi, lo = mix(c, (255, 255, 255), 0.42), (int(c[0] * 0.78), int(c[1] * 0.70), int(c[2] * 0.80))
    return (hi, c, lo) if n == 3 else (c, lo)


class SModel(Model):
    """整隻魚可以平移（off），好把牠擺在格子正中間；花紋用沒平移前的座標算。"""

    def __init__(self, pal, off):
        super().__init__(pal, cell=CELL)
        self.off = np.array([off[0], off[1], 0.0])
        self.frame = (0, 0, 1, 1)
        self.tx = self.ty = 0.0
        self.decals = []

    def _add(self, c, r, m, R, g, clip, wag):
        super()._add(np.array(c, float) + self.off, r, m, R, g, clip, wag)

    def eye_at(self, p, n, size=3):
        super().eye_at(np.array(p, float) + self.off, n, size)

    def decal(self, x, y, z, rows, cols):
        """身體兩側各貼一張小點陣圖（rows 是字串，字元對 cols 的顏色，'.' 不畫）。"""
        self.decals.append((np.array([x, y, z], float) + self.off, rows, cols))


def stamp_decals(md, yaw, img):
    """側面朝鏡頭時把貼圖蓋上去：只蓋在魚身上、不蓋外框和眼睛。"""
    V = view(yaw, md.pitch)
    cell = md.cell
    for p, rows, cols in md.decals:
        for sg in (1, -1):
            q = p * [1, 1, sg]
            if (V @ np.array([0, 0, float(sg)]))[2] < 0.8:
                continue
            s = V @ q
            cx, cy = int(np.floor(s[0] + cell / 2)), int(np.floor(cell / 2 - s[1]))
            h, wd = len(rows), len(rows[0])
            for j, line in enumerate(rows):
                for i, ch in enumerate(line if V[0, 0] > 0 else line[::-1]):
                    x, y = cx - wd // 2 + i, cy - h // 2 + j
                    if ch == "." or not (0 < x < cell - 1 and 0 < y < cell - 1):
                        continue
                    if img[y, x, 3] == 0 or tuple(img[y, x, :3]) == OUTLINE:
                        continue
                    img[y, x, :3] = cols[ch]
    return img


# ---------------------------------------------------------------- 花紋

def make_pat(md, rules, trules):
    """rules 畫在身體上：u 是沿身長（頭 +1、尾 -1），v 是上下（背 +1、肚 -1）。trules 畫在尾鰭上。"""
    def pat(m, x, y, z, q):
        x, y = x - md.off[0], y - md.off[1]
        out = []
        if m == "body":
            cx, cy, rx, ry = md.frame
            u, v = (x - cx) / rx, (y - cy) / ry
            for rule in rules:
                kind, col, a = rule[0], rule[1], rule[2:]
                if kind == "belly":
                    k = v < a[0]
                elif kind == "back":
                    k = v > a[0]
                elif kind == "rear":
                    k = u < a[0]
                elif kind == "front":
                    k = u > a[0]
                elif kind == "bars":
                    k = np.zeros(len(u), bool)
                    for ui in a[0]:
                        k |= np.abs(u - ui) < a[1]
                elif kind == "saddles":
                    k = np.zeros(len(u), bool)
                    for ui in a[0]:
                        k |= np.abs(u - ui) < a[1]
                    k &= v > a[2]
                elif kind == "stripes":
                    k = np.zeros(len(u), bool)
                    for vi in a[0]:
                        k |= np.abs(v - vi) < a[1]
                elif kind == "spots":
                    k = np.zeros(len(u), bool)
                    for su, sv in a[0]:
                        k |= ((u - su) * rx) ** 2 + ((v - sv) * ry) ** 2 < a[1] ** 2
                elif kind == "patch":
                    k = ((u - a[0]) / a[2]) ** 2 + ((v - a[1]) / a[3]) ** 2 < 1
                elif kind == "line":
                    k = (np.abs(v - a[0]) < a[1]) & (u > a[2])
                elif kind == "wedge":
                    k = np.abs(v - 0.05) < 0.2 + 0.16 * (1 - u)
                elif kind == "heart":
                    px, py = (u - a[0]) * rx, (v - a[1]) * ry
                    s = a[2]
                    k = ((np.abs(px) - s * 0.5) ** 2 + (py - s * 0.4) ** 2 < (s * 0.62) ** 2) | \
                        ((py < s * 0.5) & (py > -s * 1.1) & (np.abs(px) < (py + s * 1.1) * 0.75))
                else:
                    raise ValueError(kind)
                out.append((k, col))
        elif m == "tail":
            d, yy = md.tx - x, y - md.ty
            for rule in trules:
                kind, col, a = rule[0], rule[1], rule[2:]
                if kind == "tip":
                    k = d > a[0]
                elif kind == "base":
                    k = d < a[0]
                elif kind == "mid":
                    k = np.abs(yy) < a[0]
                elif kind == "edge":
                    k = np.abs(yy) > a[0]
                elif kind == "dots":
                    k = np.sin(d * 2.6 + 0.9) * np.sin(yy * 2.1 + 0.6) > 0.45
                else:
                    raise ValueError(kind)
                out.append((k, col))
        return out
    return pat


# ---------------------------------------------------------------- 零件

def tail(md, P, x0, y0, default, k0):
    kind, k = P.get("tail", default), P.get("tk", 1.0) * k0
    md.tx, md.ty = x0, y0
    if kind in ("fan", "fork", "sword", "lyre"):
        kk = k * (0.78 if kind in ("sword", "lyre") else 1.0)
        rx, h = 2.0 * kk, 4.3 * kk
        clip = fan(rx, 0.8, 1.3, 1.3 * kk, 2.0 * kk) if kind == "fork" else fan(rx, 0.8, 1.3)
        md.E((x0 - rx * 0.9, y0, 0), (rx, h, 0.7), "tail", clip=clip, g=1)
        if kind == "sword":
            md.seg((x0 + 0.6, y0 - 1.0, 0), (x0 - 3.7 * k / 0.75, y0 - 2.0, 0), 0.85, 0.7, "c3", g=1)
        if kind == "lyre":
            for sg in (1, -1):
                md.seg((x0, y0 + sg * 1.2, 0), (x0 - 3.9 * k, y0 + sg * 3.1 * k, 0), 0.8, 0.65, "tail", g=1)
    elif kind == "round":
        md.E((x0 - 1.4 * k, y0, 0), (1.9 * k, 2.5 * k, 0.7), "tail", g=1)
    elif kind == "stub":
        md.E((x0 - 0.8 * k, y0, 0), (1.2 * k, 1.9 * k, 0.6), "tail", g=1)
    elif kind == "veil":
        rx, h = 2.7 * k, 5.0 * k
        md.E((x0 - rx * 0.9, y0 - 0.6, 0), (rx, h, 0.7), "tail", clip=fan(rx, 1.0, 1.6), g=1)
    elif kind == "moon":
        for sg in (1, -1):
            md.E((x0 - 1.0 * k, y0 + sg * 1.5 * k, 0), (2.0 * k, 0.8, 0.5), "tail", tilt=-sg * 58, g=1)
    elif kind == "spade":
        md.E((x0 - 1.7 * k, y0, 0), (2.3 * k, 1.5 * k, 0.6), "tail", g=1)
    elif kind != "none":
        raise ValueError(kind)


# ---------------------------------------------------------------- 家族體型

def fam_round(md, P, w):
    """吃喝：圓胖金魚系。"""
    if P.get("carrot"):   # 蘿蔔：頭寬、往尾巴收尖，葉子長在頭頂，沒有尾鰭
        c, r = (2.6, -0.6, 0), (3.2, 3.3, 3.0)
        md.E(c, r, "body")
        md.chain([(1.4, -0.6, 0), (-1.8, -0.8, 0), (-4.8, -1.0, 0)], [3.0, 1.9, 0.9], "body")
        md.frame = (-0.2, -0.6, 6.0, 3.3)
        md.tx, md.ty = -5.6, -1.0
        for x, y, tilt in ((3.6, 3.2, -32), (2.3, 3.9, 0), (1.0, 3.3, 32)):
            md.E((x, y, 0), (0.95, 2.1, 0.5), "fin", tilt=tilt, g=2, wag=False)
        md.eye(4.3, 0.1, (c, r), size=2)
        md.bend = (-0.6, 30, 3)
        return
    s, hh = P.get("s", 1.0), P.get("h", 1.0)
    c, r = (1.9, 0, 0), (3.9 * s, 3.9 * s * hh, 3.5 * s)
    md.E(c, r, "body")
    md.frame = (c[0], c[1], r[0], r[1])
    xr = c[0] - r[0]
    md.E((xr, 0, 0), (1.8, 1.6, 1.2), "body")
    tail(md, P, xr - 0.4, 0, "fork", 1.1)
    d = P.get("dorsal", 1)
    if d == 1:
        md.E((c[0] - 0.7, r[1], 0), (2.1, 1.4, 0.6), "fin", g=2, wag=False)
    elif d == 2:
        md.E((c[0] - 0.6, r[1] + 0.7, 0), (1.7, 2.5, 0.6), "fin", tilt=-12, g=2, wag=False)
    if P.get("cap"):
        k = float(P["cap"])   # 1 是原本的小肉瘤，大於 1 會鼓出頭頂
        md.E((c[0] + 1.2 * s, r[1] * (0.52 + 0.5 * (k - 1)), 0), (2.4 * s * k, 1.9 * s * k, 2.7 * s * k), "c3")
    if P.get("bubble"):
        md.E((c[0] + 2.7 * s, -1.5, 2.2 * s), (1.6, 1.6, 1.6), "c3", g=3, mirror=True)
    if P.get("bug"):
        md.E((c[0] + 2.3 * s, 1.0, 2.9 * s), (1.5, 1.5, 1.5), "body", g=3, mirror=True)
        md.eye_at((c[0] + 2.5 * s, 1.0, 2.9 * s + 1.4), (0.3, 0, 1), 2)
    else:
        md.eye(c[0] + 2.2 * s, 0.9, (c, r), size=2)
    md.bend = (xr + 0.1, 40, 2)


def fam_slim(md, P, w):
    """交通：細長流線系。"""
    L, H = P.get("len", 4.4), P.get("h", 2.0)
    c, r = (2.0, 0.4, 0), (L, H, 1.6)
    md.E(c, r, "body")
    md.frame = (c[0], c[1], L, H)
    xr = c[0] - L
    md.E((xr + 0.2, 0.4, 0), (1.8, H * 0.65, 1.0), "body")
    tail(md, P, xr - 0.8, 0.4, "fork", 0.75)
    d = P.get("dorsal", 1)
    if d == 1:
        md.E((c[0] - 1.2, 0.4 + H + 0.2, 0), (1.5, 0.9, 0.5), "fin", g=2, wag=False)
    elif d == 2:
        md.E((c[0] - 1.0, 0.4 + H + 0.8, 0), (1.3, 1.9, 0.5), "fin", tilt=-18, g=2, wag=False)
    elif d == 3:   # 帆鰭
        md.E((c[0] - 0.9, 0.4 + H + 1.0, 0), (2.5, 2.3, 0.5), "dfin", tilt=-10, g=2, wag=False)
    if P.get("anal"):
        md.E((c[0] - 1.6, 0.4 - H - 0.1, 0), (1.4, 0.8, 0.5), "fin", g=2, wag=False)
    if P.get("wings"):
        R = rot(ax=(-18 if w else -42), ay=-24)
        md.E(np.array([c[0] + 0.6, 0.7, 1.2]) + R @ [0, 0, 3.3], (1.8, 0.5, 3.3), "fin", R=R, g=3, mirror=True,
             wag=False)
    if P.get("bill"):
        md.seg((c[0] + L - 0.9, 0.3, 0), (c[0] + L + P["bill"], 0.3, 0), 0.75, 0.6, "body")
    md.eye(c[0] + L * P.get("eyex", 0.62), 0.4 + H * 0.25, (c, r), size=2)
    md.bend = (xr + 0.6, 36, 2)


def fam_bottom(md, P, w):
    """住家：貼底的鼠魚、鯰魚系。"""
    shape = P.get("shape", "cory")
    if shape == "cory":
        hs = P.get("hs", 1.0)
        head = ((2.6, -2.2, 0), (3.4 * hs, 3.1 * hs, 3.2 * hs))
        md.E(*head, "body")
        md.E((-0.4, -2.9, 0), (3.6, 2.2, 2.6), "body")
        md.E((-3.2, -3.0, 0), (1.9, 1.4, 1.1), "body")
        tail(md, P, -3.6, -2.8, "fork", 0.78)
        md.frame = (0.5, -2.5, 5.4, 2.9)
        eye, base, mouth = (4.2, -1.2), (0.6, 0.2), (5.0, -4.0)
        md.E((1.0, -5.2, 2.4), (1.7, 0.7, 1.0), "fin", R=rot(ay=25), g=4, mirror=True, wag=False)
        md.bend = (-2.0, 36, 2)
    elif shape == "slender":
        head = ((3.0, -1.6, 0), (2.7, 2.3, 2.0))
        md.E(*head, "body")
        md.E((-0.4, -1.8, 0), (4.2, 1.9, 1.5), "body")
        md.E((-3.8, -1.8, 0), (1.6, 1.1, 0.8), "body")
        tail(md, P, -4.3, -1.8, "fork", 0.78)
        md.frame = (0.4, -1.7, 5.2, 2.3)
        eye, base, mouth = (4.1, -0.9), (0.2, 0.0), (4.8, -2.9)
        md.E((-1.0, -3.6, 0), (3.0, 0.9, 0.5), "fin", g=2, wag=False)
        md.bend = (-2.6, 36, 2)
    else:   # eel：長長一條，身體微微起伏、尾巴尖尖往上翹
        head = ((4.1, 0.3, 0), (2.6, 2.3, 2.0))
        md.E(*head, "body")
        a = 0.55 if w else 1.0
        xs = [2.8, 1.2, -0.4, -2.0, -3.6, -5.2, -6.5]
        ys = [0.1, -0.3, -0.5, -0.3, 0.0, 0.5, 1.3]
        pts = [(x, 0.1 + (y - 0.1) * (a if i else 1.0), 0) for i, (x, y) in enumerate(zip(xs, ys))]
        md.chain(pts, [2.0, 2.0, 1.95, 1.8, 1.5, 1.05, 0.65], "body", zs=0.8, wag=False)
        md.seg(pts[-2], pts[-1], 0.95, 0.65, "fin", zs=0.9, wag=False)
        if P.get("bolt"):   # 身上一道閃電折線
            md.decal(-1.0, pts[2][1] + 0.3, 1.4, ["a...a...a", ".a.a.a.a.", "..a...a.."], {"a": rgb(P["bolt"])})
        md.tx, md.ty = -6.6, 2.0
        md.frame = (-0.8, 0.2, 7.0, 3.0)
        eye, base, mouth = (5.2, 1.1), (0.0, -0.6), (5.6, -1.2)
    d = P.get("dorsal", 1)
    bx, by = base
    if d == 1:
        md.E((bx, by + 0.8, 0), (1.4, 2.4, 0.5), "dfin", tilt=-22, g=2, wag=False)
    elif d == 2:
        md.E((bx - 0.4, by + 1.4, 0), (2.5, 3.2, 0.5), "dfin", tilt=-8, g=2, wag=False)
    elif d == 3:
        md.E((bx - 1.2, by - 0.2, 0), (3.4, 1.0, 0.5), "dfin", g=2, wag=False)
    n = P.get("whisk", 1)
    mx, my = mouth
    if n >= 1:
        md.seg((mx, my, 1.0), (mx + 1.4, my - 1.6, 1.6), 0.7, 0.62, "wk", g=3, mirror=True, wag=False)
    if n >= 2:
        md.seg((mx - 0.9, my - 0.4, 1.3), (mx - 0.3, my - 2.4, 2.4), 0.68, 0.6, "wk", g=3, mirror=True, wag=False)
    if n >= 3:
        md.seg((mx + 0.3, my + 1.6, 1.4), (mx + 1.7, my + 3.4, 2.6), 0.68, 0.6, "wk", g=3, mirror=True, wag=False)
    md.eye(*eye, head, size=2)


def fam_tall(md, P, w):
    """購物：高身、尖嘴的蝶魚系。"""
    c, r = (0.6, 0, 0), (3.9, 4.4, 2.4)
    md.E(c, r, "body")
    md.frame = (c[0], c[1], r[0], r[1])
    sn = P.get("snout", 0.0)
    md.E((4.5 + sn * 0.5, -0.6, 0), (1.5 + sn * 0.5, 0.9, 0.8), "snout", g=3)
    md.E((-3.3, 0, 0), (1.2, 1.3, 0.8), "body")
    tail(md, P, -3.9, 0, "round", 0.72)
    md.E((-0.8, 4.3, 0), (2.9, 1.3, 0.6), "fin", g=2, wag=False)
    md.E((-1.0, -4.3, 0), (2.5, 1.2, 0.6), "fin", g=2, wag=False)
    md.eye(2.9, 1.0, (c, r), size=2)
    md.bend = (-2.8, 38, 1.5)


def fam_show(md, P, w):
    """玩樂：大鰭的鬥魚、孔雀魚系。"""
    hh = P.get("h", 1.0)
    c, r = (3.2, 0.3, 0), (3.3, 2.4 * hh, 2.0)
    md.E(c, r, "body")
    md.frame = (c[0], c[1], r[0], r[1])
    md.E((0.1, 0.3, 0), (2.0, 1.5, 1.2), "body")
    tail(md, P, -0.6, 0.3, "fan", 1.35)
    d, a = P.get("dorsal", 1), P.get("anal", 0)
    if d == 1:
        md.E((1.6, 0.3 + r[1] + 0.2, 0), (1.8, 1.0, 0.6), "fin", tilt=-15, g=2, wag=False)
    elif d == 2:
        md.E((1.4, 0.3 + r[1] + 1.0, 0), (2.0, 1.8, 0.6), "fin", tilt=-30, g=2, wag=False)
    if a == 1:
        md.E((1.8, 0.3 - r[1] - 0.2, 0), (1.6, 0.9, 0.6), "fin", g=2, wag=False)
    elif a == 2:
        md.E((1.6, 0.3 - r[1] - 0.9, 0), (2.4, 1.9, 0.6), "fin", tilt=25, g=2, wag=False)
    if P.get("threads"):
        md.seg((3.8, -1.6, 0.8), (0.8, -5.8, 1.4), 0.68, 0.6, "c3", g=3, mirror=True, wag=False)
    md.eye(5.0, 0.9, (c, r), size=2)
    md.bend = (0.0, 40, 3)


def fam_wrasse(md, P, w):
    """身體：清潔魚、隆頭魚系。"""
    L, hh = P.get("len", 1.0), P.get("h", 1.0)
    c, r = (1.5, 0, 0), (5.0 * L, 2.3 * hh, 1.7)
    md.E(c, r, "body")
    md.frame = (c[0], c[1], r[0], r[1])
    xr = c[0] - r[0]
    md.E((xr + 0.5, 0, 0), (1.9, 1.6 * hh, 1.1), "body")
    tail(md, P, xr - 0.3, 0, "fan", 0.72)
    if P.get("ridge"):
        md.E((c[0] - 0.6, r[1] + 0.1, 0), (3.2, 0.9, 0.5), "fin", g=2, wag=False)
    if P.get("hump"):
        md.E((c[0] + r[0] * 0.5, r[1] * 0.8, 0), (2.0, 1.9, 1.6), "body")
    if P.get("lips"):
        for sg in (1, -1):
            md.E((c[0] + r[0] - 0.2, -0.7 + sg * 0.75, 0), (1.2, 0.8, 1.1), "lip", g=3)
    if P.get("crest"):
        md.chain([(c[0] + r[0] * 0.36, r[1] - 0.3, 0), (2.4, r[1] + 1.9, 0), (0.6, r[1] + 3.4, 0)],
                 [0.95, 0.78, 0.66], "c3", g=2, wag=False)
    md.eye(c[0] + r[0] * 0.62, r[1] * 0.45, (c, r), size=2)
    md.bend = (xr + 1.3, 36, 2)


def fam_pout(md, P, w):
    """家人與人情：嘟嘴圓臉系。"""
    s, hh, L = P.get("s", 1.0), P.get("h", 1.0), P.get("len", 1.0)
    c, r = (0.9, 0, 0), (4.2 * s * L, 3.3 * s * hh, 2.5 * s)
    md.E(c, r, "body")
    md.frame = (c[0], c[1], r[0], r[1])
    xf, xr = c[0] + r[0], c[0] - r[0]
    for sg in (1, -1):
        md.E((xf + 0.2, sg * 1.0 * s, 0), (1.5 * s, 1.0 * s, 1.2 * s), "lip", g=3)
    md.E((xr + 0.1, 0, 0), (1.6, 1.4, 1.0), "body")
    tail(md, P, xr - 0.5, 0, "fork", 0.7)
    if P.get("dorsal", 1):
        md.E((c[0] - 1.1, r[1], 0), (2.8 * s, 1.0, 0.5), "fin", g=2, wag=False)
    if P.get("anal", 1):
        md.E((c[0] - 1.3, -r[1], 0), (2.6 * s, 1.0, 0.5), "fin", g=2, wag=False)
    if P.get("heart"):
        hc = P["heart"]
        md.decal(c[0] - 0.9, -0.2, r[2], [".a.a.", "aaaaa", ".aaa.", "..a.."], {"a": rgb(hc)})
    md.eye(c[0] + r[0] * 0.5, r[1] * 0.36, (c, r), size=P.get("eye", 2))
    md.bend = (xr + 1.3, 38, 2)


def fam_angel(md, P, w):
    """學習與工作：高高的三角形。"""
    c, r = (0.6, -1.4, 0), (3.7, 4.1, 2.3)
    md.E(c, r, "body")
    md.E((1.0, 2.0, 0), (2.0, 2.2, 1.0), "body")
    md.frame = (c[0], c[1], r[0], r[1])
    md.E((4.6, -2.4, 0), (1.5, 0.9, 0.8), "snout", g=3)
    md.E((-3.4, -1.4, 0), (1.2, 1.2, 0.8), "body")
    tail(md, P, -3.9, -1.4, "fan", 0.6)
    if P.get("ribbon"):
        md.chain([(0.6, 3.6, 0), (-1.6, 5.6, 0), (-4.6, 6.2, 0)], [0.95, 0.75, 0.65], "c3", g=2, wag=False)
    else:
        md.E((-0.9, 3.7, 0), (1.6, 2.7, 0.6), "fin", tilt=30, g=2, wag=False)
    if P.get("anal", 0):
        md.E((-1.3, -5.2, 0), (1.5, 1.9, 0.6), "fin", tilt=-30, g=2, wag=False)
    else:
        md.E((-1.0, -5.2, 0), (1.8, 1.2, 0.6), "fin", tilt=30, g=2, wag=False)
    md.eye(3.5, -0.6, (c, r), size=2)
    md.bend = (-2.6, 38, 1.5)


def fam_coin(md, P, w):
    """錢：銀板魚那種圓盤。"""
    c, r = (0.9, 0, 0), (4.1, 4.5, 1.8)
    md.E(c, r, "body")
    md.frame = (c[0], c[1], r[0], r[1])
    md.E((-3.3, 0, 0), (1.0, 1.1, 0.7), "body")
    tail(md, P, -3.6, 0, "fork", 0.72)
    sw = P.get("sweep", 0)
    for sg in (1, -1):
        fm = "dfin" if sg > 0 else "fin"   # 背鰭可以另外給色（dfin），沒給就跟臀鰭同色
        if sw == 0:
            md.E((-1.4, sg * 4.3, 0), (1.8, 1.1, 0.5), fm, tilt=sg * 22, g=2, wag=False)
        elif sw == 1:
            md.seg((-0.4, sg * 3.9, 0), (-3.2, sg * 6.0, 0), 1.2, 0.65, fm, g=2, wag=False)
        else:
            md.chain([(-0.2, sg * 4.1, 0), (-2.2, sg * 5.5, 0), (-4.8, sg * 5.8, 0)], [1.0, 0.75, 0.62], fm, g=2,
                     wag=False)
    if P.get("jaw"):
        md.E((4.5, -1.9, 0), (1.1, 0.9, 1.0), "c2", g=3)
    md.eye(P.get("eyex", 3.3), 1.2, (c, r), size=2)
    md.bend = (-2.8, 38, 1.5)


def neon(w, off, rare=False):  # 訂閱：霓虹燈魚（深色背、一條亮藍線、後半身紅、銀肚）
    pal = {"back": ((0x4E, 0x80, 0xA4), (0x2C, 0x4C, 0x78)), "neon": (0x2C, 0xF0, 0xFF),
           "silver": ((0xFF, 0xFF, 0xFF), (0xD4, 0xE0, 0xEC)), "red": ((0xFF, 0x4A, 0x4A), (0xD0, 0x20, 0x40)),
           "fin": ((0xF0, 0xFA, 0xFF), (0xBC, 0xD6, 0xE8))}
    if rare:   # 黑金燈：紫黑背、金線、後半身紫紅
        pal = {"back": ((0x5A, 0x48, 0x8C), (0x34, 0x28, 0x5C)), "neon": (0xFF, 0xE2, 0x3C),
               "silver": ((0xFF, 0xF4, 0xFA), (0xE8, 0xC8, 0xE0)), "red": ((0xF0, 0x50, 0xC8), (0xB0, 0x28, 0x98)),
               "fin": ((0xFF, 0xE8, 0x9C), (0xE8, 0xB8, 0x4A))}
    md = SModel(pal, off)

    def pat(m, x, y, z, q):
        x, y = x - md.off[0], y - md.off[1]
        if m == "back":
            line = (np.abs(y - 0.7) < 0.55) & (x > -3.2)
            return [(y < 0.2, "silver"), ((y < 0.2) & (x < 0.8), "red"), (line, "neon")]
    md.pat, md.weight = pat, {"neon": 1.8, "red": 1.2}
    body = ((1.6, 0, 0), (3.9, 2.7, 1.8))
    md.E(*body, "back")
    md.E((-2.4, 0, 0), (1.7, 1.25, 0.9), "back")
    md.E((-4.6, 0, 0), (1.9, 3.1, 0.6), "fin", clip=fan(1.9, 0.6, 1.3, 1.2, 1.8), g=1)
    md.E((0.6, 2.7, 0), (1.3, 1.0, 0.5), "fin", g=2, wag=False)
    md.eye(4.0, 0.8, body, size=2)
    md.bend = (-1.8, 38, 2)
    return md


def sailfish(w, off, rare=False):  # 旅行：旗魚（長嘴、背上一面大帆、青色、彎月尾）
    pal = {"body": ((0x8C, 0xF4, 0xEC), (0x20, 0xC4, 0xCC), (0x14, 0x88, 0xA4)),
           "belly": ((0xFF, 0xFF, 0xFF), (0xD0, 0xE8, 0xF0)),
           "sail": ((0x5C, 0x78, 0xF0), (0x30, 0x40, 0xB4)), "dot": (0x1C, 0x22, 0x70), "bill": (0x14, 0x88, 0xA4)}
    if rare:   # 金身、桃紅帆
        pal = {"body": ((0xFF, 0xEC, 0x9C), (0xF2, 0xB4, 0x1A), (0xB8, 0x70, 0x1A)),
               "belly": ((0xFF, 0xFF, 0xFF), (0xF4, 0xE4, 0xC8)),
               "sail": ((0xF4, 0x58, 0x98), (0xB0, 0x28, 0x70)), "dot": (0x6C, 0x10, 0x40),
               "bill": (0xB8, 0x70, 0x1A)}
    md = SModel(pal, off)

    def pat(m, x, y, z, q):
        x, y = x - md.off[0], y - md.off[1]
        if m == "body":
            return [(y < -1.5, "belly")]
        if m == "sail":
            return [((np.sin(x * 2.4 + 0.5) > 0.6) & (y > 1.6) & (y < 3.4), "dot")]

    def sail(l):
        return (l[:, 1] > -1.4) & (l[:, 0] < 3.0 - 0.25 * (l[:, 1] + 1.4))
    md.pat, md.weight = pat, {"bill": 1.6}
    body = ((0.0, -1.2, 0), (4.0, 1.9, 1.5))
    md.E(*body, "body")
    md.E((-3.4, -1.2, 0), (1.6, 1.0, 0.8), "body")
    md.seg((3.2, -1.1, 0), (6.6, -0.9, 0), 0.8, 0.62, "bill", g=3)
    md.E((-0.4, 1.4, 0), (3.4, 3.8, 0.55), "sail", clip=sail, g=2, wag=False)
    md.E((-5.2, 0.2, 0), (1.9, 0.75, 0.5), "sail", tilt=-58, g=1)
    md.E((-5.2, -2.6, 0), (1.9, 0.75, 0.5), "sail", tilt=58, g=1)
    md.eye(2.6, -0.6, body, size=2)
    md.bend = (-2.4, 34, 2)
    return md


FAMILY = {"round": fam_round, "slim": fam_slim, "bottom": fam_bottom, "tall": fam_tall, "show": fam_show,
          "wrasse": fam_wrasse, "pout": fam_pout, "angel": fam_angel, "coin": fam_coin,
          "neon": neon, "sail": sailfish}


# ---------------------------------------------------------------- 參數表
# 編號、分類、魚名、家族、主色、其他參數：
#   fin／tailc／c2／c3／lip／snoutc／dfin／wk 是顏色；rules 是身上的花紋；trules 是尾鰭的花紋；
#   tail／tk 是尾型和大小；dorsal、whisk、cap、bug、bubble、wings、ribbon… 是各家族的小特徵。

def R(no, cat, name, fam, main="FFFFFF", **kw):
    return dict(no=no, cat=cat, name=name, fam=fam, main=main, **kw)


ROWS = [
    # 吃喝：圓胖金魚系
    R(1, "飲食", "金魚", "round", "F46224", c2="FFE6B0", fin="FFB44A", rules=[("belly", "c2", -0.42)]),
    R(101, "早餐", "蛋黃魚", "round", "FBF6EA", c2="FFC21E", fin="FFE9A0", tail="round", dorsal=0,
      rules=[("patch", "c2", -0.05, 0.05, 0.55, 0.6)]),
    R(102, "午餐", "獅頭魚", "round", "FFD02A", c3="E8382A", fin="FF9A2E", cap=1.3, dorsal=0, tk=0.85),
    R(103, "晚餐", "琉金", "round", "FBF2EA", rare="night", c2="E8402E", fin="FFD0C8", h=1.12, dorsal=2,
      rules=[("front", "c2", 0.05)]),
    R(104, "宵夜", "出目金", "round", "28327A", c2="FFD23C", fin="4658B8", bug=True, weight={"c2": 1.5},
      rules=[("spots", "c2", [(-0.5, 0.4), (0.0, -0.35), (-0.55, -0.45), (0.25, 0.55)], 0.62)]),
    R(105, "飲料", "珍珠魚", "round", "22B8A8", c2="FFFFFF", fin="A8F0E0", tail="stub", h=1.05, weight={"c2": 1.5},
      rules=[("spots", "c2", [(-0.6, 0.3), (-0.1, 0.5), (-0.35, -0.3), (0.2, -0.1), (-0.75, -0.2), (0.1, -0.6)],
              0.6)]),
    R(106, "咖啡", "茶金", "round", "8A5638", c2="F4E0C4", fin="C09468", rules=[("belly", "c2", -0.3)]),
    R(107, "點心", "水泡眼", "round", "FFBCD0", c2="E83058", c3="FFF4C4", fin="FFE0EA", bubble=True, dorsal=0,
      tk=0.9, rules=[("patch", "c2", 0.1, 0.85, 0.32, 0.3)]),
    R(108, "食材", "蘿蔔金魚", "round", "FF8A1E", c2="D85A0E", fin="4CB83C", carrot=True,
      rules=[("saddles", "c2", [-0.5, -0.15, 0.2], 0.07, 0.0)]),
    R(109, "聚餐", "三色金魚", "round", "FBF6EE", c2="F4702A", c3="2A243A", fin="FFD8B0", weight={"c3": 1.4},
      rules=[("patch", "c2", 0.35, 0.45, 0.5, 0.55), ("patch", "c2", -0.55, -0.25, 0.4, 0.5),
             ("spots", "c3", [(-0.15, 0.3), (0.45, -0.45), (-0.7, 0.45)], 0.6)]),
    R(110, "酒", "土佐金", "round", "8E1C3C", fin="D8607E", tailc="C8486A", tail="veil", s=0.92,
      trules=[("tip", "c2", 3.4)], c2="F8D0DA"),
    # 交通：細長流線系
    R(2, "交通", "劍尾魚", "slim", "E8382A", c2="FFD8C0", c3="FFC420", fin="FFC420", tailc="FF8A3A", tail="sword",
      len=3.8, h=2.1, eyex=0.5, weight={"c3": 1.6}, rules=[("belly", "c2", -0.5)]),
    R(111, "油錢", "黑瑪麗", "slim", "44445E", fin="5A5A7A", dfin="FFB01E", tailc="5A5A7A", c2="FFB01E",
      tail="fan", tk=1.2, dorsal=3, h=2.6, len=3.5, eyex=0.5, trules=[("tip", "c2", 2.2)]),
    R(112, "停車", "藍眼燈", "slim", "2A64E0", c2="FFFFFF", fin="FFFFFF", len=3.5, h=2.2, tk=0.9,
      rules=[("bars", "c2", [-0.15], 0.22)]),
    R(113, "大眾運輸", "鯖魚", "slim", "F4F8FA", c2="2478D0", c3="14306C", fin="2478D0", tail="moon", tk=1.3,
      len=4.4, h=2.6, eyex=0.55, weight={"c3": 1.5}, rare="gold",
      rules=[("back", "c2", -0.1), ("saddles", "c3", [-0.62, -0.26, 0.1, 0.46], 0.1, 0.1)]),
    R(114, "計程車", "小黃魚", "slim", "FFD21E", c3="2A243A", fin="FFF0A0", weight={"c3": 1.3},
      rules=[("spots", "c3", [(-0.6, 0.0), (-0.15, 0.0), (0.3, 0.0)], 0.55)]),
    R(115, "高鐵火車", "秋刀魚", "slim", "F6F8FC", c2="F47A1E", fin="C8D4E4", len=4.9, h=1.55, tk=0.8, dorsal=0,
      bill=0.9, rules=[("line", "c2", 0.1, 0.3, -2.0)]),
    R(116, "機票", "藍翼魚", "slim", "FFFFFF", c2="3C8CF0", fin="8CC4FF", tailc="3C8CF0", wings=True, dorsal=0,
      len=4.1, rules=[("back", "c2", 0.3)]),
    R(117, "保養維修", "鐵甲魚", "slim", "8C98AC", c2="485068", fin="E8402E", tail="fan", tk=0.95, dorsal=2,
      h=2.4, len=4.0, rules=[("bars", "c2", [-0.55, -0.1, 0.35], 0.15)]),
    # 住家：貼底的鼠魚、鯰魚系
    R(4, "日用", "斑馬鰍", "bottom", "2C58D0", c2="FFFFFF", fin="FFD84A", wk="FFD84A",
      rules=[("stripes", "c2", [0.45, -0.3], 0.19)]),
    R(5, "居住", "鼠魚", "bottom", "C89058", c2="FFF4DC", c3="6A4234", fin="E0B078", dfin="6A4234",
      rules=[("belly", "c2", -0.3), ("bars", "c3", [-0.72], 0.14)]),
    R(118, "房租", "黃金鼠魚", "bottom", "F6B416", c2="FFF4C8", c3="2A8C68", fin="FFD860", wk="B87A10",
      rules=[("belly", "c2", -0.45), ("patch", "c3", 0.12, 0.5, 0.3, 0.5)]),
    R(119, "水費", "玻璃貓", "bottom", "BCEAFA", c2="FFFFFF", c3="3C9CE0", fin="E4F6FC", wk="3C9CE0",
      shape="slender", dorsal=0, whisk=2, tk=0.85, rules=[("belly", "c2", -0.4), ("line", "c3", 0.2, 0.16, -2.0)]),
    R(120, "電費", "電鰻", "bottom", "5A6494", fin="FFDE1A", shape="eel", dorsal=0, whisk=0, bolt="FFDE1A"),
    R(121, "瓦斯", "紅尾鯰", "bottom", "3A3A4E", c2="FFFFFF", fin="5A5A70", tailc="FF5A1E", dfin="FF9A1E",
      wk="5A5A70", whisk=2, tk=1.1, rules=[("belly", "c2", -0.2)]),
    R(122, "網路", "網紋鼠", "bottom", "F6E4B0", c3="4A3A40", fin="F09A4A", dfin="F09A4A", wk="8A6A50",
      weight={"c3": 1.3},
      rules=[("spots", "c3", [(-0.7, 0.3), (-0.25, 0.3), (0.2, 0.3), (-0.48, -0.25), (-0.03, -0.25),
                              (0.42, -0.25)], 0.55)]),
    R(123, "電話費", "熊貓鼠", "bottom", "FBF6EE", c3="2A243A", fin="2A243A", tailc="FBF6EE", dfin="2A243A",
      wk="2A243A", rules=[("bars", "c3", [0.68], 0.17), ("bars", "c3", [-0.74], 0.16)]),
    R(124, "管理費", "琵琶鼠", "bottom", "5A4634", c2="C8A070", fin="7A6048", dorsal=2, whisk=0, hs=1.08,
      tail="fan", weight={"c2": 1.2},
      rules=[("spots", "c2", [(-0.6, 0.2), (-0.2, 0.45), (0.2, 0.1), (-0.4, -0.3), (0.5, 0.5), (0.0, -0.45)],
              0.5)]),
    R(125, "家具", "土虱", "bottom", "7C3C2C", c2="EACAA8", fin="9A5A44", wk="4A2420", dorsal=3, whisk=3,
      tail="round", rules=[("belly", "c2", -0.4)]),
    R(126, "家電", "白鼠魚", "bottom", "FFC4D0", c2="FFF4F4", fin="FF8AA0", wk="FF8AA0",
      rules=[("belly", "c2", -0.2)]),
    R(127, "修繕", "老虎鯰", "bottom", "F58A1E", c2="FFF0D0", c3="2A243A", fin="FFB45A", wk="2A243A", whisk=2,
      rules=[("belly", "c2", -0.55), ("bars", "c3", [-0.62, -0.2, 0.22], 0.11)]),
    # 購物：高身尖嘴的蝶魚系
    R(3, "購物", "人字蝶", "tall", "FFFFFF", c2="FFD21E", c3="2A243A", fin="FFD21E", snoutc="FFFFFF",
      rules=[("rear", "c2", -0.15), ("bars", "c3", [0.6], 0.14)]),
    R(128, "衣服", "黃火箭", "tall", "FFFFFF", c2="F5821E", fin="FFE0B0", snoutc="F5821E", snout=1.0,
      rules=[("bars", "c2", [-0.6, -0.1, 0.4], 0.13)]),
    R(129, "鞋包", "咖啡蝶", "tall", "965E34", c2="F2DCB4", fin="6A3E24", tailc="F2DCB4", snoutc="965E34",
      rules=[("rear", "c2", -0.5), ("belly", "c2", -0.6)]),
    R(130, "美妝", "胭脂蝶", "tall", "FFC0D6", c2="A050D0", c3="E8204A", fin="C890F0", tailc="A050D0",
      snoutc="E8204A", rules=[("back", "c2", 0.45), ("patch", "c3", 0.15, -0.25, 0.22, 0.2)]),
    R(131, "3C", "藍線蝶", "tall", "2C3250", c2="30E0F0", fin="3C6CE0", tailc="30E0F0", snoutc="2C3250",
      weight={"c2": 1.3}, rules=[("stripes", "c2", [0.42, -0.08, -0.56], 0.11)]),
    # 玩樂：大鰭的鬥魚、孔雀魚系
    R(6, "娛樂", "鬥魚", "show", "2C50D8", fin="F0305A", c2="FFB4C8", dorsal=1, anal=2, tail="veil", tk=0.85, h=1.1,
      weight={"body": 1.5}, trules=[("tip", "c2", 3.4)]),
    R(9, "訂閱", "霓虹燈魚", "neon"),
    R(10, "旅行", "旗魚", "sail"),
    R(132, "住宿", "月光魚", "show", "FFF0B0", c2="3A3E8C", fin="FFF8D8", tailc="3A3E8C", tail="round", tk=1.0,
      dorsal=2, h=1.15, rules=[("rear", "c2", -0.55)]),
    R(133, "電影", "黑禮服", "show", "EEF0F6", c2="24242E", fin="24242E", dorsal=2, rules=[("rear", "c2", -0.1)]),
    R(134, "遊戲", "馬賽克魚", "show", "38C068", c3="2A243A", fin="FFFFFF", weight={"c3": 1.3},
      trules=[("dots", "c3")]),
    R(135, "運動", "琴尾魚", "show", "B4E03A", c2="F4702A", fin="F4702A", tail="lyre", tk=0.95,
      rules=[("line", "c2", 0.0, 0.2, -2.0)]),
    R(136, "音樂", "藍曼龍", "show", "78C0F4", c3="FFA82E", fin="A8DCFF", tail="round", tk=0.95, h=1.25,
      threads=True, anal=1, weight={"k": 1.4}, rules=[("spots", "k", [(-0.1, 0.0), (-0.95, 0.0)], 0.7)]),
    R(137, "興趣", "彩虹魚", "show", "3C74E8", c2="FFA01E", fin="FFE04A", tailc="FFA01E", tail="fork", tk=0.8,
      dorsal=2, anal=2, rules=[("rear", "c2", 0.0)]),
    # 身體：清潔魚、隆頭魚系
    R(7, "醫療", "清潔魚", "wrasse", "FFFFFF", rare="gold", c2="3CA8F4", fin="3CA8F4", tailc="3CA8F4", weight={"k": 1.1},
      len=0.86, tk=1.0, rules=[("rear", "c2", -0.25), ("line", "k", 0.05, 0.24, -2.0)],
      trules=[("mid", "k", 0.6)]),
    R(138, "藥品", "雙色龍", "wrasse", "E8323C", rare="jade", c2="FFFFFF", fin="FFFFFF", tailc="FFFFFF", tail="round",
      tk=0.8, len=0.84, h=1.2, rules=[("rear", "c2", 0.0)]),
    R(139, "保健", "青衣魚", "wrasse", "58C43A", c2="FFE85A", fin="2E8C3A", ridge=True, h=1.1,
      rules=[("belly", "c2", -0.25)]),
    R(140, "美髮", "鳳頭魚", "wrasse", "F066AE", c2="7A48D8", c3="FFD21E", fin="F066AE", tailc="7A48D8",
      crest=True, tail="lyre", len=0.9, rules=[("rear", "c2", -0.45)]),
    R(141, "健身", "蘇眉魚", "wrasse", "2E9CCC", c2="8CE4EC", fin="1A5C9C", tailc="D8E84A", lip="F4A0B0",
      hump=True, ridge=True, lips=True, h=1.4, len=0.78, tail="fan", tk=1.15, rules=[("front", "c2", 0.5)]),
    # 家人與人情：嘟嘴圓臉系
    R(11, "人情", "接吻魚", "pout", "FFA8C4", fin="FFC4D6", lip="FF4864"),
    R(142, "孝親", "血鸚鵡", "pout", "E62E1C", fin="F0603A", lip="FFC09A", h=1.2, len=0.9, tail="fan", tk=1.1),
    R(143, "孩子", "金波羅", "pout", "FFD82A", c2="FF7A1E", fin="FF9A2E", lip="FF8A2E", s=0.86, eye=3,
      rules=[("spots", "c2", [(-0.5, 0.3), (-0.15, -0.3), (-0.75, -0.2)], 0.55)]),
    R(144, "寵物", "狗頭魚", "pout", "C48E56", c2="FFFFFF", c3="4A3428", fin="E8C49A", lip="F4D0A8", h=1.12,
      tail="stub", tk=1.2, dorsal=0, anal=0, weight={"c3": 1.3},
      rules=[("belly", "c2", -0.1), ("spots", "c3", [(-0.5, 0.5), (0.0, 0.62), (-0.2, 0.15), (0.35, 0.3)], 0.6)]),
    R(145, "禮物", "氣球魚", "pout", "30C4E8", c2="FFFFFF", fin="FFE44A", lip="FF6A8A", h=1.32, len=0.86,
      tail="stub", tk=1.2, rules=[("belly", "c2", -0.3)]),
    R(146, "捐款", "愛心魚", "pout", "FFF2F0", fin="FF9CB0", tailc="E8203C", lip="E8203C", h=1.15, len=0.92,
      tail="fork", tk=1.25, heart="E8203C"),
    # 學習與工作：高高的三角形
    R(8, "學習", "角蝶魚", "angel", "FFFFFF", c2="FFD21E", c3="FFFFFF", fin="FFFFFF", tailc="2A243A",
      snoutc="F08028", ribbon=True, rules=[("rear", "c2", -0.68), ("bars", "k", [0.33, -0.36], 0.15)]),
    R(147, "書", "燕魚", "angel", "7A4830", c2="F4E4C4", fin="54301E", tailc="F4E4C4", snoutc="7A4830", anal=1,
      rules=[("bars", "c2", [-0.05], 0.22)]),
    R(148, "課程", "黑天使", "angel", "F6F6FA", c3="FFC81E", fin="F6F6FA", tailc="2A243A", snoutc="F6F6FA",
      ribbon=True, weight={"c3": 1.4}, rules=[("back", "k", 0.0)]),
    R(149, "文具", "金鼓魚", "angel", "FFD21E", c2="FF8AA8", fin="FFE87A", tailc="FF8AA8", snoutc="3A3A44",
      weight={"k": 1.3}, rules=[("rear", "c2", -0.6),
                                ("spots", "k", [(-0.3, 0.35), (0.1, -0.1), (-0.35, -0.5), (0.3, 0.6)], 0.55)]),
    R(150, "辦公", "皇后仙", "angel", "24408C", c2="FFFFFF", fin="3C64C8", tailc="FFD21E", snoutc="24408C",
      anal=1, rules=[("bars", "c2", [0.3], 0.15)]),
    # 錢：銀板魚那種圓盤
    R(12, "其他", "銀板魚", "coin", "B4C0D4", c2="5A6680", fin="E8402E", dfin="8A96AC", tailc="8A96AC",
      rules=[("spots", "c2", [(0.3, 0.35)], 1.0)]),
    R(151, "保險", "月亮魚", "coin", "EEF4FA", c2="3C6CE0", fin="FFD21E", tailc="FFD21E", sweep=2,
      rules=[("back", "c2", 0.5)]),
    R(152, "稅", "白鯧", "coin", "FAFCFE", fin="566078", tailc="566078", sweep=2, tk=1.3, eyex=2.8),
    R(153, "手續費", "金鯧", "coin", "F4BE22", c2="FFF2A8", fin="F0861E", sweep=1, rules=[("belly", "c2", -0.4)]),
    R(154, "貸款利息", "食人魚", "coin", "8C98AC", c2="E8322A", c3="4A5268", fin="E8322A", jaw=True,
      rules=[("belly", "c2", -0.05), ("spots", "c3", [(-0.4, 0.5), (0.0, 0.3), (-0.6, 0.15)], 0.5)]),
    R(155, "罰款", "虎皮魚", "coin", "FF9A2A", fin="E8322A", weight={"k": 1.0},
      rules=[("bars", "k", [-0.55, -0.1, 0.35], 0.12)]),
]
BY_NO = {r["no"]: r for r in ROWS}


# ---------------------------------------------------------------- 稀有色
# 同一個體型換一套比較珍貴的配色，外框不變。五套輪著用；跟原色太像的自動跳下一套，
# 要指定就在 ROWS 那筆加 rare="gold" 之類。霓虹燈魚、旗魚的稀有色寫在牠們自己的函式裡。

RARE = {
    "gold": dict(main="F2B41A", c2="FFF6C8", c3="B04A14", fin="FFE27A", tailc="FF8A1E", lip="E8502A",
                 snoutc="FF8A1E", dfin="FF8A1E", wk="B04A14"),                       # 金
    "plat": dict(main="EEF2F8", c2="A8BEDC", c3="F2B41A", fin="B4DCFF", tailc="7CB0F0", lip="F2B41A",
                 snoutc="A8BEDC", dfin="7CB0F0", wk="7C90B4"),                       # 白金
    "rose": dict(main="FF9CC4", c2="FFF0F6", c3="B03088", fin="E4C8FF", tailc="B088F0", lip="E83C7A",
                 snoutc="E83C7A", dfin="B088F0", wk="B03088"),                       # 粉晶
    "night": dict(main="3A4CB4", c2="4CE4F4", c3="FFE25A", fin="6C98F8", tailc="4CE4F4", lip="4CE4F4",
                  snoutc="6C98F8", dfin="4CE4F4", wk="4CE4F4"),                      # 夜藍帶亮點
    "jade": dict(main="24B890", c2="E4FFF2", c3="0C6C60", fin="A4F4D4", tailc="FFD84A", lip="FFD84A",
                 snoutc="0C6C60", dfin="FFD84A", wk="0C6C60"),                       # 翡翠
}
THEMES = list(RARE)
RARE_NAMES = {"gold": "金", "plat": "白金", "rose": "粉晶", "night": "夜藍", "jade": "翡翠", "own": "自訂"}
STARS = [(-0.55, 0.4), (0.05, -0.35), (0.45, 0.45), (-0.2, 0.05), (-0.7, -0.3), (0.5, -0.1)]


def cdist(a, b):
    return sum((a[i] - b[i]) ** 2 for i in range(3)) ** 0.5


_PICKED = {}


def rare_theme(row):
    """每種魚用哪一套：照 ROWS 的順序排，挑跟原色差得夠遠、而且目前用得最少的那套。"""
    if not _PICKED:
        used = {t: 0 for t in THEMES}
        for i, r in enumerate(ROWS):
            if r["fam"] in ("neon", "sail"):
                _PICKED[r["no"]] = "own"
                continue
            base = [rgb(r[k]) for k in ("main", "c2", "fin") if k in r]

            def gap(t):
                return min(cdist(rgb(RARE[t]["main"]), b) * (1.0 if j == 0 else 1.5) for j, b in enumerate(base))
            order = THEMES[i % len(THEMES):] + THEMES[:i % len(THEMES)]
            ok = [t for t in order if gap(t) > 150] or [max(order, key=gap)]
            name = r.get("rare") or min(ok, key=lambda t: used[t])
            used[name] += 1
            _PICKED[r["no"]] = name
    return _PICKED[row["no"]]


def rare_row(row):
    name = rare_theme(row)
    t, out = RARE[name], dict(row)
    for key in t:
        if key == "main" or key in row:
            out[key] = t[key]
    if name == "night":   # 深色身體上黑花紋看不到，換成亮色；再撒幾顆亮點
        rules = [(r[0], "c2" if r[1] == "k" else r[1]) + tuple(r[2:]) for r in row.get("rules", ())]
        out["rules"] = rules + [("spots", "spark", STARS, 0.5)]
        out["weight"] = {**row.get("weight", {}), "spark": 2.2}
    if "heart" in row:
        out["heart"] = "F2B41A" if name == "plat" else "FFFFFF"
    if "bolt" in row:
        out["bolt"] = "FFFFFF" if name != "plat" else "F2B41A"
    return out


def build(row, w, off=(0.0, 0.0), rare=False):
    fam = FAMILY[row["fam"]]
    if row["fam"] in ("neon", "sail"):
        md = fam(w, off, rare)
    else:
        if rare:
            row = rare_row(row)
        main = row["main"]
        fin = row.get("fin", main)
        pal = {"body": tones(main), "c2": tones(row.get("c2", main)), "c3": tones(row.get("c3", main)),
               "fin": tones(fin, 2), "tail": tones(row.get("tailc", fin)), "lip": tones(row.get("lip", main), 2),
               "snout": tones(row.get("snoutc", main), 2), "dfin": tones(row.get("dfin", fin), 2),
               "wk": rgb(row.get("wk", row.get("c3", "4A3428"))), "k": OUTLINE, "spark": (0xFF, 0xF8, 0xC0)}
        md = SModel(pal, off)
        fam(md, row, w)
        md.pat = make_pat(md, row.get("rules", ()), row.get("trules", ()))
        md.weight = row.get("weight", {})
    if md.bend:
        md.bend = (md.bend[0] + off[0], md.bend[1], md.bend[2])
    return md.finish(w)


def frame(row, w, t, off, rare=False):
    """畫一格：第 w 列、第 t 個方向。"""
    md = build(row, w, off, rare)
    yaw = 2 * np.pi * t / TURNS
    img, touch = render(md, yaw)
    return stamp_decals(md, yaw, img), touch


def centre(row):
    """先在大一點的格子畫一次側面，量出魚（含外框）佔哪裡，回傳把牠擺正要平移多少。"""
    md = build(row, 0)
    md.cell = 28
    a = render(md, 0.0)[0][..., 3] > 0
    xs, ys = np.where(a.any(0))[0], np.where(a.any(1))[0]
    pad = (28 - CELL) / 2
    dx = 14 - (xs[0] + xs[-1] + 1) / 2
    top, bot = ys[0] - pad, ys[-1] - pad
    if bot - top + 1 > CELL - 0:
        dy = (ys[0] + ys[-1] + 1) / 2 - 14
    elif top < 0:
        dy = top
    elif bot > CELL - 1:
        dy = bot - (CELL - 1)
    else:
        dy = 0.0
    return float(dx), float(dy), int(xs[-1] - xs[0] + 1), int(ys[-1] - ys[0] + 1)


def make_sheet(job):
    no, rare = job
    row = BY_NO[no]
    dx, dy, wd, ht = centre(row)
    sheet = np.zeros((CELL * 2, CELL * TURNS, 4), np.uint8)
    touched = 0
    for w in (0, 1):
        for t in range(TURNS):
            img, touch = frame(row, w, t, (dx, dy), rare)
            touched += touch
            sheet[w * CELL:(w + 1) * CELL, t * CELL:(t + 1) * CELL] = img
    return no, rare, sheet, touched, (wd, ht)


# ---------------------------------------------------------------- 輸出

def expense_list():
    """從 Categories.swift 讀 .expense 的 (編號, 名字, 分組)。"""
    text = SWIFT.read_text(encoding="utf-8")
    found = re.findall(r'make\((\d+),\s*"([^"]+)",\s*\.expense,\s*"([^"]+)"', text)
    return [(int(n), name, grp) for n, name, grp in found]


def font(size):
    for name in ("msjh.ttc", "msjhbd.ttc", "mingliu.ttc"):
        p = os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", name)
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def contact(sheets, cats):
    """總覽：照分組分段，每種擺第 0、6、12 格（放大 6 倍）加原寸，下面標「編號 分類 魚名」。太高就拆頁。"""
    for old in HERE.glob("small_fish_contact_*.png"):
        old.unlink()
    unit, per, gap, lab, head, margin = CELL * 6, 4, 22, 30, 44, 16
    cw = unit * 3 + gap
    width = margin * 2 + cw * per
    blocks = []   # (高度, 畫的函式)
    f, fh = font(19), font(24)
    for grp in GROUPS:
        nos = [n for n, _, g in cats if g == grp]
        rows = [nos[i:i + per] for i in range(0, len(nos), per)]
        blocks.append((grp, len(nos), rows))
    pages, cur, used = [], [], 0
    for grp, n, rows in blocks:
        need = head + len(rows) * (unit + lab)
        if cur and used + need > 1500:
            pages.append(cur)
            cur, used = [], 0
        cur.append((grp, n, rows))
        used += need
    pages.append(cur)
    names = []
    for i, page in enumerate(pages, 1):
        height = margin + sum(head + len(rows) * (unit + lab) for _, _, rows in page)
        out = Image.new("RGBA", (width, height), BG)
        d = ImageDraw.Draw(out)
        y = margin // 2
        for grp, n, rows in page:
            d.text((margin, y + 8), f"{grp}（{n} 種）", font=fh, fill=(0x1C, 0x2C, 0x48, 255))
            y += head
            for nos in rows:
                for j, no in enumerate(nos):
                    sheet = Image.fromarray(sheets[no], "RGBA")
                    x = margin + j * cw
                    for k, t in enumerate((0, 6, 12)):
                        c = sheet.crop((t * CELL, 0, (t + 1) * CELL, CELL))
                        out.alpha_composite(c.resize((unit, unit), Image.NEAREST), (x + k * unit, y))
                    out.alpha_composite(sheet.crop((0, 0, CELL, CELL)), (x + unit * 3 - 14, y + unit + 6))
                    row = BY_NO[no]
                    d.text((x + 6, y + unit + 2), f"{no} {row['cat']} {row['name']}", font=f,
                           fill=(0x20, 0x30, 0x48, 255))
                y += unit + lab
        name = f"small_fish_contact_{i}.png"
        out.save(HERE / name)
        names.append(name)
    return names


def rare_contact(sheets, rares, cats):
    """一般色（左）和稀有色（右）並排，放大 6 倍，下面標編號、魚名、用哪一套稀有色。"""
    unit, per, gap, lab, margin = CELL * 6, 6, 18, 28, 14
    cw = unit * 2 + gap
    order = {n: i for i, (n, _, _) in enumerate(cats)}
    nos = sorted(BY_NO, key=lambda n: (GROUPS.index(next(g for m, _, g in cats if m == n)), order[n]))
    lines = [nos[i:i + per] for i in range(0, len(nos), per)]
    out = Image.new("RGBA", (margin * 2 + cw * per - gap, margin * 2 + len(lines) * (unit + lab)), BG)
    d, f = ImageDraw.Draw(out), font(17)
    for j, line in enumerate(lines):
        for i, no in enumerate(line):
            x, y = margin + i * cw, margin + j * (unit + lab)
            for k, src in enumerate((sheets[no], rares[no])):
                c = Image.fromarray(src[:CELL, :CELL], "RGBA").resize((unit, unit), Image.NEAREST)
                out.alpha_composite(c, (x + k * unit, y))
            row = BY_NO[no]
            d.text((x + 4, y + unit + 1), f"{no} {row['name']}｜{RARE_NAMES[rare_theme(row)]}", font=f,
                   fill=(0x20, 0x30, 0x48, 255))
    out.save(HERE / "small_fish_rare_contact.png")


def colour_gap(a, b):
    """兩張圖不透明、不是外框的像素，平均顏色差多少（0–441）。"""
    def avg(img):
        m = (img[..., 3] > 0) & ~(img[..., :3] == np.array(OUTLINE)).all(-1)
        return img[m][:, :3].astype(float).mean(0)
    return float(np.linalg.norm(avg(a) - avg(b)))


def check(cats, touched, sheets=None, rares=None):
    bad = []
    want = {n: (name, grp) for n, name, grp in cats}
    if len(want) != 67:
        bad.append(f"Categories.swift 的支出分類是 {len(want)} 個，不是 67")
    if set(want) != set(BY_NO):
        bad.append(f"參數表和分類清單對不上：少 {sorted(set(want) - set(BY_NO))}，多 {sorted(set(BY_NO) - set(want))}")
    for n, (name, _) in want.items():
        if n in BY_NO and BY_NO[n]["cat"] != name:
            bad.append(f"{n} 分類名不同：表裡是 {BY_NO[n]['cat']}，Swift 是 {name}")
    names = [r["name"] for r in ROWS]
    for nm in sorted(set(names)):
        if names.count(nm) > 1:
            bad.append(f"魚名重複：{nm}")
        if nm in HATCH_NAMES:
            bad.append(f"魚名跟孵化魚重複：{nm}")
        if not 2 <= len(nm) <= 5:
            bad.append(f"魚名長度不對：{nm}")
    expect = set()
    for r in ROWS:
        no = r["no"]
        if sheets and rares:
            if not (sheets[no][..., 3] == rares[no][..., 3]).all():
                bad.append(f"Small-{no} 稀有色的輪廓跟一般色不一樣")
            if colour_gap(sheets[no][:CELL, :CELL], rares[no][:CELL, :CELL]) < 60:
                bad.append(f"Small-{no} 稀有色跟一般色太像")
        for name, size in ((f"FishSheet-Small-{no}", (CELL * TURNS, CELL * 2)), (f"Fish-Small-{no}", (CELL, CELL)),
                           (f"FishSheet-Small-{no}-Rare", (CELL * TURNS, CELL * 2)),
                           (f"Fish-Small-{no}-Rare", (CELL, CELL))):
            expect.add(name)
            d = XCASSETS / f"{name}.imageset"
            png, meta = d / f"{name}.png", d / "Contents.json"
            if not png.exists() or not meta.exists():
                bad.append(f"{name} 缺檔")
                continue
            if json.loads(meta.read_text(encoding="utf-8"))["images"][0]["filename"] != png.name:
                bad.append(f"{name} Contents.json 檔名不對")
            im = Image.open(png)
            a = np.array(im.convert("RGBA")).astype(int)
            if im.mode != "RGBA" or im.size != size:
                bad.append(f"{name} 尺寸或格式不對 {im.mode} {im.size}")
            if not np.isin(a[..., 3], (0, 255)).all():
                bad.append(f"{name} 有半透明")
            for y in range(0, a.shape[0], CELL):
                for x in range(0, a.shape[1], CELL):
                    if a[y:y + CELL, x:x + CELL, 3].sum() == 0:
                        bad.append(f"{name} 第 {y // CELL} 列第 {x // CELL} 格是空的")
        if touched.get(no):
            bad.append(f"Small-{no} 有 {touched[no]} 格碰到格子邊（外框會斷）")
    have = {p.stem for p in XCASSETS.iterdir()
            if p.suffix == ".imageset" and re.search(r"-Small-\d+(-Rare)?$", p.stem)}
    if len(have) != 268:
        bad.append(f"小魚 imageset 數量 {len(have)}，應該 268")
    if have - expect:
        bad.append(f"多出來的 imageset：{sorted(have - expect)}")
    return len(have), bad


def main():
    cats = expense_list()
    with Pool(min(8, max(1, (os.cpu_count() or 2) - 1))) as pool:
        results = pool.map(make_sheet, [(r["no"], rare) for r in ROWS for rare in (False, True)])
    sheets, rares, touched = {}, {}, {}
    for no, rare, sheet, touch, size in results:
        (rares if rare else sheets)[no] = sheet
        touched[no] = touched.get(no, 0) + touch
        tag = "-Rare" if rare else ""
        save_imageset(f"Fish-Small-{no}{tag}", sheet[:CELL, :CELL])
        save_imageset(f"FishSheet-Small-{no}{tag}", sheet)
    order = {n: i for i, (n, _, _) in enumerate(cats)}
    species = [{"number": r["no"], "category": r["cat"], "species": r["name"]}
               for r in sorted(ROWS, key=lambda r: order.get(r["no"], 999))]
    (HERE / "small_fish_species.json").write_text(json.dumps(species, ensure_ascii=False, indent=1) + "\n",
                                                  encoding="utf-8")
    pages = contact(sheets, cats)
    rare_contact(sheets, rares, cats)
    count, bad = check(cats, touched, sheets, rares)
    used = {}
    for r in ROWS:
        used[RARE_NAMES[rare_theme(r)]] = used.get(RARE_NAMES[rare_theme(r)], 0) + 1
    print(f"畫了 {len(ROWS)} 種（一般色加稀有色）；小魚 imageset：{count} 個；總覽 {len(pages)} 張加稀有色對照 1 張")
    print("稀有色：" + "、".join(f"{k} {v}" for k, v in used.items()))
    print("檢查：" + ("全部通過" if not bad else f"{len(bad)} 個問題"))
    for line in bad[:60]:
        print("  -", line)


if __name__ == "__main__":
    main()
