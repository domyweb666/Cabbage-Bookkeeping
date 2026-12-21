"""記帳小魚 67 個品種：每個支出分類一種，全彩、16x16 一格的轉身圖。

做法跟 make_assets.py 一樣（橢球拼立體、正交投影、三階明暗、深色外框），直接共用它的函式。
格式跟 FishSheet-Small 完全一樣：384x32，兩列各 24 格；第 0 格頭朝右、6 朝鏡頭、12 朝左、18 背對；
第 0 列尾巴居中、第 1 列尾巴擺一邊。差別只在這些自己帶顏色，app 不用再染色。

分類清單照 ios/Packages/FinanceCore/Sources/FinanceCore/Categories.swift 的 .expense（1–12、101–155）。
每個分組一種「家族體型」（FAMILY），組內用下面 ROWS 那張表的配色、花紋、小特徵區分；
只有霓虹燈魚和旗魚是另外寫的。

用法：python design/aquarium/make_small_fish.py
輸出：
  ios/AIFinance/Resources/Assets.xcassets/Aquarium/FishSheet-Small-<編號>.imageset   384x32
  ios/AIFinance/Resources/Assets.xcassets/Aquarium/Fish-Small-<編號>.imageset        16x16 側面（頭朝右）
  design/aquarium/small_fish_species.json                                            編號、分類、魚名
  design/aquarium/small_fish_contact_<n>.png                                         總覽（淺藍底、放大 6 倍）
跑完會自己檢查：134 個 imageset 都在、尺寸、alpha、魚名不重複、有沒有碰到格子邊。
"""
import json
import os
import re
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from make_assets import HERE, OUTLINE, ROOT, TURNS, XCASSETS, Model, fan, render, rot, save_imageset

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

    def _add(self, c, r, m, R, g, clip, wag):
        super()._add(np.array(c, float) + self.off, r, m, R, g, clip, wag)

    def eye_at(self, p, n, size=3):
        super().eye_at(np.array(p, float) + self.off, n, size)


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
        md.E((c[0] + 1.2 * s, r[1] * 0.52, 0), (2.4 * s, 1.9 * s, 2.7 * s), "c3")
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
    if P.get("anal"):
        md.E((c[0] - 1.6, 0.4 - H - 0.1, 0), (1.4, 0.8, 0.5), "fin", g=2, wag=False)
    if P.get("wings"):
        R = rot(ax=(-18 if w else -42), ay=-24)
        md.E(np.array([c[0] + 0.6, 0.7, 1.2]) + R @ [0, 0, 3.3], (1.8, 0.5, 3.3), "fin", R=R, g=3, mirror=True,
             wag=False)
    if P.get("bill"):
        md.seg((c[0] + L - 0.9, 0.3, 0), (c[0] + L + P["bill"], 0.3, 0), 0.75, 0.6, "body")
    md.eye(c[0] + L * 0.62, 0.4 + H * 0.25, (c, r), size=2)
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
    else:   # eel：長長一條，身體自己扭
        head = ((3.9, -2.0, 0), (2.5, 2.0, 2.0))
        md.E(*head, "body")
        k = -1 if w else 1
        pts = [(2.2, -2.2, 0), (0.2, -2.2 - 0.5 * k, 0), (-1.8, -2.2 + 0.4 * k, 0), (-3.8, -2.2 - 0.5 * k, 0),
               (-5.6, -2.2 + 0.2 * k, 0)]
        md.chain(pts, [1.8, 1.7, 1.5, 1.2, 0.9], "body", zs=0.9, wag=False)
        md.tx, md.ty = -6, -2.2
        md.frame = (0.0, -2.3, 6.2, 2.0)
        eye, base, mouth = (5.0, -1.3), (0.0, -0.6), (5.6, -3.2)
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
        md.E((c[0] + r[0] * 0.5, r[1] * 0.62, 0), (2.0, 1.8, 1.6), "body")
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
    md.eye(c[0] + r[0] * 0.5, r[1] * 0.36, (c, r), size=2)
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
        if sw == 0:
            md.E((-1.4, sg * 4.3, 0), (1.8, 1.1, 0.5), "fin", tilt=sg * 22, g=2, wag=False)
        elif sw == 1:
            md.seg((-0.4, sg * 3.9, 0), (-3.2, sg * 6.0, 0), 1.2, 0.65, "fin", g=2, wag=False)
        else:
            md.chain([(-0.2, sg * 4.1, 0), (-2.2, sg * 5.5, 0), (-4.8, sg * 5.8, 0)], [1.0, 0.75, 0.62], "fin", g=2,
                     wag=False)
    if P.get("jaw"):
        md.E((4.5, -1.9, 0), (1.1, 0.9, 1.0), "c2", g=3)
    md.eye(3.3, 1.2, (c, r), size=2)
    md.bend = (-2.8, 38, 1.5)


def neon(w, off):  # 訂閱：霓虹燈魚（小、一條亮藍線、後半身紅）
    pal = {"back": ((0x5C, 0x7E, 0x88), (0x38, 0x52, 0x68)), "neon": (0x30, 0xF0, 0xFF),
           "silver": ((0xFF, 0xFF, 0xFF), (0xD4, 0xE0, 0xEC)), "red": ((0xFF, 0x58, 0x58), (0xD8, 0x28, 0x48)),
           "fin": ((0xE4, 0xF4, 0xFA), (0xB8, 0xD4, 0xE4))}
    md = SModel(pal, off)

    def pat(m, x, y, z, q):
        x, y = x - md.off[0], y - md.off[1]
        if m == "back":
            line = (np.abs(y - 0.5) < 0.6) & (x > -1.8)
            return [(y < 0.0, "silver"), ((y < 0.2) & (x < 1.0), "red"), (line, "neon")]
    md.pat, md.weight = pat, {"neon": 1.6}
    body = ((1.2, 0, 0), (3.7, 2.1, 1.7))
    md.E(*body, "back")
    md.E((-2.2, 0, 0), (1.7, 1.3, 1.0), "back")
    md.E((-4.0, 0, 0), (1.6, 2.6, 0.6), "fin", clip=fan(1.6, 0.6, 1.2, 1.0, 1.8), g=1)
    md.E((0.2, 2.1, 0), (1.3, 0.9, 0.5), "fin", g=2, wag=False)
    md.eye(3.7, 0.5, body, size=2)
    md.bend = (-1.6, 38, 2)
    return md


def sailfish(w, off):  # 旅行：旗魚（長嘴、背上一面大帆、青色、彎月尾）
    pal = {"body": ((0x8C, 0xF4, 0xEC), (0x20, 0xC4, 0xCC), (0x14, 0x88, 0xA4)),
           "belly": ((0xFF, 0xFF, 0xFF), (0xD0, 0xE8, 0xF0)),
           "sail": ((0x5C, 0x78, 0xF0), (0x30, 0x40, 0xB4)), "dot": (0x1C, 0x22, 0x70), "bill": (0x14, 0x88, 0xA4)}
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
    R(102, "午餐", "獅頭魚", "round", "E8382A", c3="FFB02E", fin="F0603A", cap=True, dorsal=0, tk=0.85),
    R(103, "晚餐", "琉金", "round", "FBF2EA", c2="E8402E", fin="FFD0C8", h=1.12, dorsal=2,
      rules=[("front", "c2", 0.05)]),
    R(104, "宵夜", "出目金", "round", "28327A", c2="FFD23C", fin="4658B8", bug=True, weight={"c2": 1.5},
      rules=[("spots", "c2", [(-0.5, 0.4), (0.0, -0.35), (-0.55, -0.45), (0.25, 0.55)], 0.62)]),
    R(105, "飲料", "珍珠魚", "round", "22B8A8", c2="FFFFFF", fin="A8F0E0", tail="stub", h=1.05, weight={"c2": 1.5},
      rules=[("spots", "c2", [(-0.6, 0.3), (-0.1, 0.5), (-0.35, -0.3), (0.2, -0.1), (-0.75, -0.2), (0.1, -0.6)],
              0.6)]),
    R(106, "咖啡", "茶金", "round", "8A5638", c2="F4E0C4", fin="C09468", rules=[("belly", "c2", -0.3)]),
    R(107, "點心", "水泡眼", "round", "FFBCD0", c2="E83058", c3="FFF4C4", fin="FFE0EA", bubble=True, dorsal=0,
      tk=0.9, rules=[("patch", "c2", 0.1, 0.85, 0.32, 0.3)]),
    R(108, "食材", "蘿蔔金魚", "round", "FF8A1E", fin="58C048", tail="stub", tk=1.25, dorsal=2),
    R(109, "聚餐", "三色金魚", "round", "FBF6EE", c2="F4702A", c3="2A243A", fin="FFD8B0", weight={"c3": 1.4},
      rules=[("patch", "c2", 0.35, 0.45, 0.5, 0.55), ("patch", "c2", -0.55, -0.25, 0.4, 0.5),
             ("spots", "c3", [(-0.15, 0.3), (0.45, -0.45), (-0.7, 0.45)], 0.6)]),
    R(110, "酒", "土佐金", "round", "8E1C3C", fin="D8607E", tailc="C8486A", tail="veil", s=0.92,
      trules=[("tip", "c2", 3.4)], c2="F8D0DA"),
    # 交通：細長流線系
    R(2, "交通", "劍尾魚", "slim", "BCD6F6", c2="2C64D0", c3="FFC420", fin="58A0F4", tail="sword",
      weight={"c3": 1.5}, rules=[("back", "c2", -0.05)]),
    R(111, "油錢", "黑瑪麗", "slim", "34344A", fin="50506A", tailc="FFB01E", tail="round", tk=1.15, dorsal=2,
      h=2.3, len=4.0, trules=[("base", "body", 1.2)]),
    R(112, "停車", "藍眼燈", "slim", "2A64E0", c2="FFFFFF", fin="FFFFFF", len=3.5, h=2.2, tk=0.9,
      rules=[("bars", "c2", [-0.15], 0.22)]),
    R(113, "大眾運輸", "鯖魚", "slim", "EAF4F0", c2="1E9C74", c3="14503C", fin="1E9C74", tail="moon", len=4.7, h=2.2,
      rules=[("back", "c2", -0.2), ("saddles", "c3", [-0.6, -0.2, 0.2], 0.1, 0.0)]),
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
    R(120, "電費", "電鰻", "bottom", "FFDE1A", c2="4A4438", fin="FFDE1A", shape="eel", dorsal=0, whisk=0,
      rules=[("back", "c2", 0.45), ("saddles", "c2", [-0.62, -0.3, 0.02, 0.34], 0.07, -0.3)]),
    R(121, "瓦斯", "紅尾鯰", "bottom", "3A3A4E", c2="FFFFFF", fin="5A5A70", tailc="FF5A1E", dfin="FF9A1E",
      wk="5A5A70", whisk=2, tk=1.1, rules=[("belly", "c2", -0.2)]),
    R(122, "網路", "網紋鼠", "bottom", "EAD6A8", c3="3A3038", fin="EAD6A8", wk="8A7A60", weight={"c3": 1.7},
      rules=[("spots", "c3", [(-0.7, 0.3), (-0.3, 0.5), (0.1, 0.25), (-0.5, -0.2), (-0.1, -0.35), (0.35, -0.2),
                              (0.5, 0.55)], 0.7)],
      trules=[("dots", "c3")]),
    R(123, "電話費", "熊貓鼠", "bottom", "FBF6EE", c3="2A243A", fin="FBF6EE", dfin="2A243A", wk="2A243A",
      rules=[("bars", "c3", [0.66], 0.15), ("bars", "c3", [-0.74], 0.14)]),
    R(124, "管理費", "琵琶鼠", "bottom", "5A4634", c2="C8A070", fin="7A6048", dorsal=2, whisk=0, hs=1.08,
      tail="fan", weight={"c2": 1.2},
      rules=[("spots", "c2", [(-0.6, 0.2), (-0.2, 0.45), (0.2, 0.1), (-0.4, -0.3), (0.5, 0.5), (0.0, -0.45)],
              0.5)]),
    R(125, "家具", "土虱", "bottom", "7C3C2C", c2="EACAA8", fin="9A5A44", wk="4A2420", dorsal=3, whisk=3,
      tail="round", rules=[("belly", "c2", -0.4)]),
    R(126, "家電", "白鼠魚", "bottom", "FFFFFF", fin="FFC0CC", wk="FF9AAC"),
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
    R(6, "娛樂", "鬥魚", "show", "5C44E0", fin="EC3488", c2="FFCCE0", dorsal=2, anal=2, weight={"body": 1.3},
      trules=[("tip", "c2", 4.2)]),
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
    R(7, "醫療", "清潔魚", "wrasse", "FFFFFF", c2="3CA8F4", fin="3CA8F4", tailc="3CA8F4", weight={"k": 1.1},
      rules=[("rear", "c2", -0.25), ("wedge", "k")], trules=[("mid", "k", 1.15)]),
    R(138, "藥品", "雙色龍", "wrasse", "E8323C", c2="FFFFFF", fin="FFFFFF", tailc="FFFFFF", tail="round",
      tk=0.8, len=0.84, h=1.2, rules=[("rear", "c2", 0.0)]),
    R(139, "保健", "青衣魚", "wrasse", "58C43A", c2="FFE85A", fin="2E8C3A", ridge=True, h=1.1,
      rules=[("belly", "c2", -0.25)]),
    R(140, "美髮", "鳳頭魚", "wrasse", "F066AE", c2="7A48D8", c3="FFD21E", fin="F066AE", tailc="7A48D8",
      crest=True, tail="lyre", len=0.9, rules=[("rear", "c2", -0.45)]),
    R(141, "健身", "蘇眉魚", "wrasse", "2888C8", c2="1A4890", fin="1A4890", hump=True, ridge=True, h=1.4, len=0.9,
      tail="round", tk=0.95, rules=[("bars", "c2", [-0.45, 0.0], 0.13)]),
    # 家人與人情：嘟嘴圓臉系
    R(11, "人情", "接吻魚", "pout", "FFA8C4", fin="FFC4D6", lip="FF4864"),
    R(142, "孝親", "血鸚鵡", "pout", "E62E1C", fin="F0603A", lip="FFC09A", h=1.2, len=0.9, tail="fan", tk=1.1),
    R(143, "孩子", "金波羅", "pout", "FFD82A", fin="FFFFFF", lip="FF8A2E", s=0.76),
    R(144, "寵物", "狗頭魚", "pout", "C48E56", c2="FFFFFF", c3="4A3428", fin="E8C49A", lip="F4D0A8", h=1.12,
      tail="stub", tk=1.2, dorsal=0, anal=0, weight={"c3": 1.3},
      rules=[("belly", "c2", -0.1), ("spots", "c3", [(-0.5, 0.5), (0.0, 0.62), (-0.2, 0.15), (0.35, 0.3)], 0.6)]),
    R(145, "禮物", "氣球魚", "pout", "30C4E8", c2="FFFFFF", fin="FFE44A", lip="FF6A8A", h=1.32, len=0.86,
      tail="stub", tk=1.2, rules=[("belly", "c2", -0.3)]),
    R(146, "捐款", "愛心魚", "pout", "FFF6F2", c2="E8203C", fin="FFC8D0", lip="E8203C", h=1.15, len=0.92,
      tail="stub", tk=1.1, weight={"c2": 1.3}, rules=[("heart", "c2", -0.25, 0.05, 2.0)]),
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
    R(12, "其他", "銀板魚", "coin", "DCE4EE", c2="8A96AC", fin="8A96AC", rules=[("bars", "c2", [0.28], 0.09)]),
    R(151, "保險", "月亮魚", "coin", "EEF4FA", c2="3C6CE0", fin="FFD21E", tailc="FFD21E", sweep=2,
      rules=[("back", "c2", 0.5)]),
    R(152, "稅", "白鯧", "coin", "FAFCFE", fin="566078", tailc="566078", sweep=1, tk=1.2),
    R(153, "手續費", "金鯧", "coin", "F4BE22", c2="FFF2A8", fin="F0861E", sweep=1, rules=[("belly", "c2", -0.4)]),
    R(154, "貸款利息", "食人魚", "coin", "8C98AC", c2="E8322A", c3="4A5268", fin="E8322A", jaw=True,
      rules=[("belly", "c2", -0.05), ("spots", "c3", [(-0.4, 0.5), (0.0, 0.3), (-0.6, 0.15)], 0.5)]),
    R(155, "罰款", "虎皮魚", "coin", "FFD84A", fin="E8322A", weight={"k": 0.9},
      rules=[("bars", "k", [-0.5, 0.12], 0.14)]),
]
BY_NO = {r["no"]: r for r in ROWS}


def build(row, w, off=(0.0, 0.0)):
    fam = FAMILY[row["fam"]]
    if row["fam"] in ("neon", "sail"):
        md = fam(w, off)
    else:
        main = row["main"]
        fin = row.get("fin", main)
        pal = {"body": tones(main), "c2": tones(row.get("c2", main)), "c3": tones(row.get("c3", main)),
               "fin": tones(fin, 2), "tail": tones(row.get("tailc", fin)), "lip": tones(row.get("lip", main), 2),
               "snout": tones(row.get("snoutc", main), 2), "dfin": tones(row.get("dfin", fin), 2),
               "wk": rgb(row.get("wk", row.get("c3", "4A3428"))), "k": OUTLINE}
        md = SModel(pal, off)
        fam(md, row, w)
        md.pat = make_pat(md, row.get("rules", ()), row.get("trules", ()))
        md.weight = row.get("weight", {})
    if md.bend:
        md.bend = (md.bend[0] + off[0], md.bend[1], md.bend[2])
    return md.finish(w)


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


def make_sheet(no):
    row = BY_NO[no]
    dx, dy, wd, ht = centre(row)
    sheet = np.zeros((CELL * 2, CELL * TURNS, 4), np.uint8)
    touched = 0
    for w in (0, 1):
        for t in range(TURNS):
            img, touch = render(build(row, w, (dx, dy)), 2 * np.pi * t / TURNS)
            touched += touch
            sheet[w * CELL:(w + 1) * CELL, t * CELL:(t + 1) * CELL] = img
    return no, sheet, touched, (wd, ht)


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
    for old in HERE.glob("small_fish_contact*.png"):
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


def check(cats, touched):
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
        for name, size in ((f"FishSheet-Small-{no}", (CELL * TURNS, CELL * 2)), (f"Fish-Small-{no}", (CELL, CELL))):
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
    have = {p.stem for p in XCASSETS.iterdir() if p.suffix == ".imageset" and re.search(r"-Small-\d+$", p.stem)}
    if len(have) != 134:
        bad.append(f"小魚 imageset 數量 {len(have)}，應該 134")
    if have - expect:
        bad.append(f"多出來的 imageset：{sorted(have - expect)}")
    return len(have), bad


def main():
    cats = expense_list()
    with Pool(min(8, max(1, (os.cpu_count() or 2) - 1))) as pool:
        results = pool.map(make_sheet, [r["no"] for r in ROWS])
    sheets, touched = {}, {}
    for no, sheet, touch, size in results:
        sheets[no], touched[no] = sheet, touch
        save_imageset(f"Fish-Small-{no}", sheet[:CELL, :CELL])
        save_imageset(f"FishSheet-Small-{no}", sheet)
    order = {n: i for i, (n, _, _) in enumerate(cats)}
    species = [{"number": r["no"], "category": r["cat"], "species": r["name"]}
               for r in sorted(ROWS, key=lambda r: order.get(r["no"], 999))]
    (HERE / "small_fish_species.json").write_text(json.dumps(species, ensure_ascii=False, indent=1) + "\n",
                                                  encoding="utf-8")
    pages = contact(sheets, cats)
    count, bad = check(cats, touched)
    print(f"畫了 {len(ROWS)} 種；小魚 imageset：{count} 個；總覽 {len(pages)} 張")
    print("檢查：" + ("全部通過" if not bad else f"{len(bad)} 個問題"))
    for line in bad[:60]:
        print("  -", line)


if __name__ == "__main__":
    main()
