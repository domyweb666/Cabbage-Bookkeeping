"""白菜水族館的整套像素圖素材：18 種魚、3 種訪客、記帳小魚、8 種造景。

魚用橢球拼成立體，繞垂直軸轉 24 個方向，正交投影算成像素圖（做法承 make_fish.py 與
E:\\青蛙擺盪\\tools\\make_frog.py）。每顆像素切 5x5 投票、三階明暗、深色外框，眼睛另外蓋章
（白底加黑瞳孔）讓頭朝哪一眼看得出來。造景直接用 PIL 一顆一顆畫。

用法：python design/aquarium/make_assets.py
輸出：
  ios/AIFinance/Resources/Assets.xcassets/Aquarium/<名字>.imageset/   全部素材
  design/aquarium/assets_contact.png                                  總覽圖（水色底、放大 4 倍）
跑完會自己檢查尺寸、alpha、imageset 數量，有問題會印出來。

座標：x = 往頭、y = 往上、z = 往魚的左側，單位是一顆像素。
轉身圖：第 0 格頭朝右，第 6 格頭朝鏡頭，第 12 格頭朝左，第 18 格背對。第 0 列尾巴在中間，第 1 列擺到一邊。
"""
import json
import os
import re
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).parent
ROOT = HERE.parent.parent
XCASSETS = ROOT / "ios" / "AIFinance" / "Resources" / "Assets.xcassets" / "Aquarium"
TURNS = 24
SS = 5          # 每顆像素切 5x5
COVER = 0.45    # 蓋到這個比例才算有東西
HI, LO = 0.66, 0.12
LIGHT = np.array([-0.45, 0.7, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
OUTLINE = (0x2A, 0x24, 0x3A)
WHITE = (0xFF, 0xFF, 0xFF)
WATER = (0x2B, 0x6E, 0x8F, 255)
MIRROR = np.diag([1.0, 1.0, -1.0])


def rot(ax=0.0, ay=0.0, az=0.0):
    """Rz @ Ry @ Rx（度）。Rx 正的把 +z 壓向下，Ry 正的把 +x 轉向 -z，Rz 正的把 +x 抬向 +y。"""
    ax, ay, az = np.radians([ax, ay, az])
    rx = np.array([[1, 0, 0], [0, np.cos(ax), -np.sin(ax)], [0, np.sin(ax), np.cos(ax)]])
    ry = np.array([[np.cos(ay), 0, np.sin(ay)], [0, 1, 0], [-np.sin(ay), 0, np.cos(ay)]])
    rz = np.array([[np.cos(az), -np.sin(az), 0], [np.sin(az), np.cos(az), 0], [0, 0, 1]])
    return rz @ ry @ rx


def view(yaw, pitch):
    """魚的座標 → 畫面座標（x 右、y 上、z 朝鏡頭）。yaw=0 頭朝右，90 度頭朝鏡頭。"""
    c, s = np.cos(yaw), np.sin(yaw)
    return rot(ax=pitch) @ np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])


class Part:
    __slots__ = ("c", "r", "R", "m", "g", "clip", "wag", "c0", "R0")


class Model:
    def __init__(self, pal, pat=None, bend=None, pitch=0.0, cell=32, weight=None):
        self.pal, self.pat, self.bend, self.pitch, self.cell = pal, pat, bend, pitch, cell
        self.weight = weight or {}
        self.parts, self.eyes = [], []

    def _add(self, c, r, m, R, g, clip, wag):
        p = Part()
        p.c, p.r, p.R = np.array(c, float), np.array(r, float), np.array(R, float)
        p.m, p.g, p.clip, p.wag = m, g, clip, wag
        p.c0, p.R0 = p.c.copy(), p.R.copy()
        self.parts.append(p)

    def E(self, c, r, m, tilt=0.0, R=None, g=0, clip=None, wag=True, mirror=False):
        R = rot(az=tilt) if R is None else R
        self._add(c, r, m, R, g, clip, wag)
        if mirror:
            c2 = np.array(c, float) * [1, 1, -1]
            clip2 = (lambda l, f=clip: f(l * [1, 1, -1])) if clip else None
            self._add(c2, r, m, MIRROR @ R @ MIRROR, g, clip2, wag)

    def seg(self, a, b, r0, r1, m, zs=1.0, **kw):
        a, b = np.array(a, float), np.array(b, float)
        n = max(2, int(np.ceil(np.linalg.norm(b - a) / (0.8 * min(r0, r1)))) + 1)
        for i in range(n):
            t = i / (n - 1)
            rr = r0 + (r1 - r0) * t
            self.E(a + (b - a) * t, (rr, rr, rr * zs), m, **kw)

    def chain(self, pts, radii, m, **kw):
        for i in range(len(pts) - 1):
            self.seg(pts[i], pts[i + 1], radii[i], radii[i + 1], m, **kw)

    def eye(self, x, y, on, size=3, fwd=0.35):
        """在某顆橢球（中心, 半徑）的表面放一對眼睛。"""
        c, r = np.array(on[0], float), np.array(on[1], float)
        k = max(0.05, 1 - ((x - c[0]) / r[0]) ** 2 - ((y - c[1]) / r[1]) ** 2)
        z = r[2] * np.sqrt(k)
        n = np.array([(x - c[0]) / r[0] ** 2, (y - c[1]) / r[1] ** 2, z / r[2] ** 2])
        n = n / np.linalg.norm(n) + [fwd, 0, 0]
        self.eye_at((x, y, c[2] + z), n, size)

    def eye_at(self, p, n, size=3):
        p, n = np.array(p, float), np.array(n, float)
        n = n / np.linalg.norm(n)
        self.eyes.append((p, n, size))
        self.eyes.append((p * [1, 1, -1], n * [1, 1, -1], size))

    def finish(self, w):
        if w and self.bend:
            pivot, deg, span = self.bend
            for p in self.parts:
                if not p.wag or p.c[0] >= pivot:
                    continue
                rb = rot(ay=deg * min(1.0, (pivot - p.c[0]) / span))
                piv = np.array([pivot, 0, 0])
                p.c = rb @ (p.c - piv) + piv
                p.R = rb @ p.R
        return self


def fan(rx, h0, slope, notch=0.0, nh=3.0):
    """尾鰭的形狀：根部窄、往後張開；notch 是尾端的 V 形缺口。"""
    def f(l):
        keep = np.abs(l[:, 1]) < h0 + slope * (rx - l[:, 0])
        if notch:
            keep &= (l[:, 0] + rx) > notch * np.clip(1 - np.abs(l[:, 1]) / nh, 0, 1)
        return keep
    return f


# ---------------------------------------------------------------- 渲染

def tables(md):
    cols, cid, lo_of, wt = [], {}, [], []
    for name, c in md.pal.items():
        c = [c] if isinstance(c[0], int) else list(c)
        ids = []
        for rgb in c:
            if rgb not in cols:
                cols.append(rgb)
                lo_of.append(0)
                wt.append(1.0)
            ids.append(cols.index(rgb))
        tone = {1: [0, 0, 0], 2: [0, 0, 1], 3: [0, 1, 2]}[len(ids)]
        cid[name] = [ids[t] for t in tone]
        for i in ids:
            lo_of[i] = ids[-1]
            wt[i] = max(wt[i], md.weight.get(name, 1.0))
    for extra in (WHITE, OUTLINE):
        if extra not in cols:
            cols.append(extra)
            lo_of.append(len(cols) - 1)
            wt.append(1.0)
    return cols, cid, np.array(lo_of), np.array(wt)


def render(md, yaw):
    cell = md.cell
    n = cell * SS
    V = view(yaw, md.pitch)
    cols, cid, lo_of, wt = tables(md)
    names = list(cid)
    cidtab = np.array([cid[k] for k in names])
    ax = (np.arange(n) + 0.5) / SS - cell / 2
    depth = np.full((n, n), -1e9)
    col = np.full((n, n), -1, np.int16)
    grp = np.full((n, n), -1, np.int16)
    for p in md.parts:
        B = V @ p.R
        cs = V @ p.c
        ex = np.sqrt(((B[0] * p.r) ** 2).sum()) + 0.3
        ey = np.sqrt(((B[1] * p.r) ** 2).sum()) + 0.3
        x0 = max(0, int((cs[0] - ex + cell / 2) * SS))
        x1 = min(n, int((cs[0] + ex + cell / 2) * SS) + 1)
        y0 = max(0, int((cell / 2 - cs[1] - ey) * SS))
        y1 = min(n, int((cell / 2 - cs[1] + ey) * SS) + 1)
        if x0 >= x1 or y0 >= y1:
            continue
        X, Y = np.meshgrid(ax[x0:x1], -ax[y0:y1])
        binv = B.T / p.r[:, None]
        o = np.stack([X - cs[0], Y - cs[1], np.zeros_like(X)], -1) @ binv.T
        d = binv[:, 2]
        A = d @ d
        bq = o @ d
        disc = bq * bq - A * ((o * o).sum(-1) - 1)
        hit = disc > 0
        t = np.where(hit, (-bq + np.sqrt(np.maximum(disc, 0))) / A, 0)
        z = t + cs[2]
        dsub, csub, gsub = depth[y0:y1, x0:x1], col[y0:y1, x0:x1], grp[y0:y1, x0:x1]
        win = hit & (z > dsub)
        if not win.any():
            continue
        q = o[win] + t[win][:, None] * d
        if p.clip is not None:
            keep = p.clip(q * p.r)
            idx = np.argwhere(win)
            win[idx[~keep, 0], idx[~keep, 1]] = False
            q = q[keep]
            if not len(q):
                continue
        P = p.c0 + (q * p.r) @ p.R0.T
        nrm = (q / p.r) @ B.T
        nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
        lit = nrm @ LIGHT
        tone = np.where(lit > HI, 0, np.where(lit < LO, 2, 1))
        mats = np.full(len(q), names.index(p.m))
        if md.pat:
            for mask, name in md.pat(p.m, P[:, 0], P[:, 1], P[:, 2], q) or []:
                mats[mask] = names.index(name)
        dsub[win] = z[win]
        csub[win] = cidtab[mats, tone]
        gsub[win] = p.g

    def blk(a):
        return a.reshape(cell, SS, cell, SS).transpose(0, 2, 1, 3).reshape(cell, cell, SS * SS)

    cb = blk(col)
    frac = (cb >= 0).mean(-1)
    votes = np.stack([(cb == k).sum(-1) * wt[k] for k in range(len(cols))], -1)
    px = np.where(frac >= COVER, votes.argmax(-1), -1)
    db = blk(depth)
    dz = db.max(-1)
    gp = np.take_along_axis(blk(grp), db.argmax(-1)[..., None], -1)[..., 0]
    solid = px >= 0
    # 前後零件交界：後面那顆壓暗一階，鰭和身體才分得開
    edge = np.zeros_like(solid)
    ps, pg, pd = np.pad(solid, 1), np.pad(gp, 1, constant_values=-1), np.pad(dz, 1, constant_values=-1e9)
    for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
        s = np.s_[1 + dy:cell + 1 + dy, 1 + dx:cell + 1 + dx]
        edge |= solid & ps[s] & (pg[s] != gp) & (pd[s] - dz > 1.5)
    px[edge] = lo_of[px[edge]]
    stamp_eyes(md, V, depth, px, cols.index(WHITE), cols.index(OUTLINE))
    solid = px >= 0
    touch = solid[0].any() or solid[-1].any() or solid[:, 0].any() or solid[:, -1].any()
    return to_rgba(px, cols), bool(touch)


def stamp_eyes(md, V, depth, px, w_id, k_id):
    cell = md.cell
    n = cell * SS
    hx = V[0, 0]
    for p, nrm, size in md.eyes:
        s = V @ p
        nz = (V @ nrm)[2]
        if nz < 0.15:
            continue
        ix, iy = int((s[0] + cell / 2) * SS), int((cell / 2 - s[1]) * SS)
        if not (0 <= ix < n and 0 <= iy < n) or depth[iy, ix] > s[2] + 2.0:
            continue
        cx, cy = int(np.floor(s[0] + cell / 2)), int(np.floor(cell / 2 - s[1]))
        wide = nz > 0.6
        face = 1 if hx > 0.2 else -1 if hx < -0.2 else (1 if s[0] > 0 else -1)
        dots = []
        if size == 3:
            if abs(hx) < 0.35:   # 正面：白在外、瞳孔靠臉中間，才不會跟外框黏在一起
                inner = 1 if s[0] < 0 else -1
                dots += [(cx, cy - 1, w_id), (cx, cy, w_id), (cx, cy + 1, w_id),
                         (cx + inner, cy - 1, w_id), (cx + inner, cy, k_id), (cx + inner, cy + 1, k_id)]
            elif wide:
                for dx in (-1, 0, 1):
                    dots.append((cx + dx, cy - 1, w_id))
                    pupil = dx != -face
                    dots.append((cx + dx, cy, k_id if pupil else w_id))
                    dots.append((cx + dx, cy + 1, k_id if pupil else w_id))
            else:
                for dx in ((-1, 0) if s[0] > 0 else (0, 1)):
                    dots += [(cx + dx, cy - 1, w_id), (cx + dx, cy, k_id), (cx + dx, cy + 1, k_id)]
        elif size == 2:
            dots += [(cx, cy - 1, k_id), (cx, cy, k_id)]
            if wide:
                dots += [(cx - face, cy - 1, w_id), (cx - face, cy, w_id)]
        else:
            dots += [(cx, cy - 1, k_id), (cx, cy, k_id)]
        for x, y, c in dots:
            if 0 < x < cell - 1 and 0 < y < cell - 1:
                px[y, x] = c


def to_rgba(px, cols):
    """色號格子 → RGBA，順便描外框（空格子旁邊有東西就描深色）。"""
    h, w = px.shape
    solid = px >= 0
    pad = np.pad(solid, 1)
    near = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
    img = np.zeros((h, w, 4), np.uint8)
    img[solid, :3] = np.array(cols, np.uint8)[px[solid]]
    img[solid, 3] = 255
    rim = near & ~solid
    img[rim, :3] = OUTLINE
    img[rim, 3] = 255
    return img


# ---------------------------------------------------------------- 魚

def d01(w):  # 孔雀魚
    pal = {"body": ((0xB4, 0xEC, 0xDC), (0x62, 0xC4, 0xC2), (0x3A, 0x8C, 0x9E)),
           "tail": ((0xFF, 0xB4, 0x4A), (0xF4, 0x6A, 0x3C), (0xC2, 0x3C, 0x4E)),
           "spot": (0x3C, 0x4A, 0xB0), "tip": (0xFF, 0xE8, 0x7A)}

    def pat(m, x, y, z, q):
        if m == "tail":
            d = ((x + 7.5) / 7) ** 2 + (y / 9) ** 2
            spots = np.zeros(len(x), bool)
            for sx, sy in ((-6.5, 3.4), (-9.5, -1.6), (-5.6, -3.6), (-10.4, 4.6), (-9.8, -6.0)):
                spots |= (x - sx) ** 2 + (y - sy) ** 2 < 1.5
            return [(d > 0.80, "tip"), (spots, "spot")]
        if m == "body":
            return [(x < 1.0, "tail")]
    md = Model(pal, pat, bend=(1.5, 38, 5), weight={"spot": 1.3})
    body = ((6, 0, 0), (7.0, 5.0, 4.8))
    md.E(*body, "body")
    md.E((0.5, 0, 0), (4.5, 3.0, 2.8), "body")
    md.E((-7.5, 0, 0), (7, 9, 0.8), "tail", clip=fan(7, 1.8, 0.72), g=1)
    md.E((3.0, 5.0, 0), (4, 2.4, 0.8), "tail", tilt=-28, g=2, wag=False)
    md.E((2, -4.0, 0), (2.2, 1.5, 0.7), "tail", g=2, wag=False)
    md.eye(9.6, 1.2, body)
    return md


def d02(w):  # 小丑魚
    pal = {"body": ((0xFF, 0xAC, 0x4C), (0xF2, 0x78, 0x2A), (0xC0, 0x4E, 0x28)),
           "white": ((0xFF, 0xFF, 0xFF), (0xD4, 0xDE, 0xEA)),
           "fin": ((0xF2, 0x78, 0x2A), (0xC0, 0x4E, 0x28)), "k": OUTLINE}

    def pat(m, x, y, z, q):
        if m == "body":
            band = ((x > 5.6) & (x < 7.8)) | ((x > -0.6) & (x < 2.0)) | ((x > -7.6) & (x < -5.8))
            return [(band, "white")]
        if m == "fin":
            return [((x < -12.4) | (y > 7.4) | ((y < -6.9) & (x < 1)), "k")]
    md = Model(pal, pat, bend=(-4, 38, 5))
    body = ((2, 0, 0), (10, 6.6, 5.2))
    md.E(*body, "body")
    md.E((-7, 0, 0), (3.4, 3.0, 2.0), "body")
    md.E((-11, 0, 0), (3.4, 5, 0.8), "fin", g=1)
    md.E((1, 6.2, 0), (6.5, 2.2, 0.8), "fin", g=2, wag=False)
    md.E((-2, -5.8, 0), (3, 2, 0.7), "fin", g=2, wag=False)
    md.E((4.5, -1.8, 5.1), (2.5, 1.7, 0.6), "fin", R=rot(ay=35, az=-20), g=3, mirror=True)
    md.eye(9.9, 1.2, body)
    return md


def d03(w):  # 蝴蝶魚
    pal = {"yellow": ((0xFF, 0xEE, 0x6A), (0xF8, 0xC8, 0x30), (0xC8, 0x8E, 0x28)),
           "white": ((0xFF, 0xFF, 0xFF), (0xE4, 0xEA, 0xF2), (0xB4, 0xC0, 0xD4)),
           "fin": ((0xF8, 0xC8, 0x30), (0xC8, 0x8E, 0x28)), "k": OUTLINE}

    def pat(m, x, y, z, q):
        if m == "white":
            return [(x < -1.5 + 0.45 * y, "yellow"), ((x > 3.2) & (x < 4.9), "k"),
                    ((x > -8.2) & (x < -6.8), "k")]
    md = Model(pal, pat, bend=(-6, 38, 4), weight={"k": 1.2})
    body = ((0, 0, 0), (9, 8.8, 5.0))
    md.E(*body, "white")
    md.E((9.6, -1.0, 0), (3.2, 1.7, 1.6), "yellow")
    md.E((-8.5, 0, 0), (2.5, 2.4, 1.6), "yellow")
    md.E((-11.5, 0, 0), (2.8, 4.2, 0.7), "fin", clip=fan(2.8, 1.6, 0.6), g=1)
    md.E((-1.5, 8.6, 0), (6, 2.4, 0.8), "fin", g=2, wag=False)
    md.E((-2, -8.4, 0), (5, 2.2, 0.8), "fin", g=2, wag=False)
    md.E((1.6, -2.8, 4.9), (2.0, 1.3, 0.5), "fin", R=rot(ay=35, az=-20), g=3, mirror=True)
    md.eye(6.6, 1.4, body)
    return md


def d04(w):  # 海龜
    pal = {"shell": ((0xD8, 0xAC, 0x62), (0xA8, 0x74, 0x48), (0x74, 0x4C, 0x3E)),
           "line": (0x74, 0x4C, 0x3E),
           "skin": ((0xB0, 0xE6, 0x7C), (0x70, 0xC0, 0x60), (0x3E, 0x8A, 0x58)),
           "belly": ((0xFF, 0xF0, 0xB8), (0xE0, 0xC8, 0x88))}

    def pat(m, x, y, z, q):
        if m == "shell":
            line = (np.abs(((x + 1.5) % 5.0) - 2.5) < 0.42) | (np.abs(np.abs(z) - 3.6) < 0.42)
            rim = (q[:, 0] ** 2 + q[:, 2] ** 2 > 0.86)
            return [(line & (y > 0) & ~rim, "line"), (y < -0.6, "belly")]
    md = Model(pal, pat, pitch=18)
    md.E((-1.5, 1.2, 0), (9.5, 5.6, 8), "shell")
    md.E((7.2, 0.6, 0), (3.2, 2.4, 2.6), "skin", g=1)
    head = ((10.0, 1.8, 0), (3.9, 3.5, 3.5))
    md.E(*head, "skin", g=1)
    a = -14 if w else 30
    R = rot(ax=a, ay=-32)
    md.E(np.array([4.5, -1.5, 4.0]) + R @ [0, 0, 5.0], (2.6, 0.9, 5.2), "skin", R=R, g=2, mirror=True)
    R = rot(ax=(4 if w else 16), ay=-62)
    md.E(np.array([-7.5, -1.5, 3.5]) + R @ [0, 0, 2.6], (2.0, 0.8, 2.8), "skin", R=R, g=3, mirror=True)
    md.E((-11.6, -0.6, 0), (1.8, 1.0, 1.0), "skin", g=3)
    md.eye(11.4, 2.6, head)
    return md


def d05(w):  # 清潔蝦
    pal = {"red": ((0xFF, 0x7C, 0x6A), (0xE8, 0x3E, 0x44), (0xA8, 0x28, 0x48)),
           "white": ((0xFF, 0xFF, 0xFF), (0xD8, 0xDE, 0xEA)),
           "amber": ((0xFF, 0xCC, 0x5A), (0xE8, 0x96, 0x3A))}

    def pat(m, x, y, z, q):
        if m == "red":
            return [(q[:, 1] < -0.3, "amber"), ((np.abs(q[:, 2]) < 0.36) & (q[:, 1] > 0), "white")]
        if m == "tail":
            return [(q[:, 0] < -0.2, "white")]
    pal["tail"] = pal["red"]
    md = Model(pal, pat, weight={"white": 1.15})
    md.E((4.5, 1.0, 0), (5.2, 3.6, 3.2), "red")
    md.chain([(1.0, 1.2, 0), (-3, 0.9, 0), (-6.2, -0.4, 0), (-8.6, -2.6, 0), (-9.8, -5.2, 0)],
             [3.3, 3.0, 2.6, 2.2, 1.8], "red", zs=0.9)
    md.E((-10.8, -7.6, 0), (2.6, 1.6, 3.2), "tail", tilt=55, g=1)
    md.seg((9, 2.0, 0), (13.4, 2.8, 0), 1.1, 0.7, "red")
    s = 1.6 if w else 0.0
    for pts in ([(9.4, 3.2, 1.2), (8.0, 8.8, 3.0), (0 - s, 12.6, 5.0), (-8 - s, 12.0, 6.5)],
                [(9.5, 1.6, 1.0), (13.8, 5.6 + s * 0.8, 3.4)]):
        for i in range(len(pts) - 1):
            md.seg(pts[i], pts[i + 1], 0.75, 0.75, "white", g=2, mirror=True)
    for i in range(4):
        sw = (1.4 if i % 2 else -1.4) * (1 if w else -0.3)
        md.seg((5.5 - 2.2 * i, -1.6, 1.8), (5.0 - 2.2 * i + sw, -7.8, 3.4), 0.8, 0.75,
               "white" if i % 2 == 0 else "amber", g=3 + i, mirror=True)
    md.eye_at((7.2, 2.0, 2.9), (0.35, 0.2, 0.9), 3)
    return md


def d06(w):  # 鸚哥魚
    pal = {"teal": ((0x80, 0xEA, 0xD2), (0x2E, 0xBE, 0xC0), (0x1E, 0x84, 0xA0)),
           "scale": (0x1E, 0x84, 0xA0),
           "pink": ((0xFF, 0xA8, 0xC4), (0xF0, 0x6C, 0x9C)),
           "yellow": (0xFF, 0xE2, 0x6A), "beak": (0xFF, 0xF4, 0xD0)}

    def pat(m, x, y, z, q):
        if m == "teal":
            scale = (np.sin(x * 1.5 + y * 0.8) * np.sin(y * 1.5 - x * 0.8) > 0.62) & (x < 4.5) & (y > -2.6)
            return [(scale, "scale"), ((y < -2.6) & (x < 7.5), "pink"),
                    ((x > 6.0) & (np.abs(y + 0.9 - 0.3 * (x - 8)) < 0.75), "pink")]
        if m == "pink":
            return [((x < -13.2) | (y > 7.6), "yellow")]
    md = Model(pal, pat, bend=(-5, 38, 5))
    md.E((1, 0, 0), (10.5, 6.6, 5.2), "teal")
    head = ((7, 1.2, 0), (5.2, 5.4, 4.8))
    md.E(*head, "teal")
    md.E((11.3, -1.6, 0), (2.6, 2.5, 3.0), "beak", g=4)
    md.E((-8, 0, 0), (3, 2.6, 1.9), "teal")
    md.E((-11.5, 0, 0), (3, 5.4, 0.8), "pink", clip=fan(3, 2.0, 0.8, 1.6, 3.0), g=1)
    md.E((-0.5, 6.4, 0), (8, 2.0, 0.8), "pink", g=2, wag=False)
    md.E((-3, -5.8, 0), (4, 1.8, 0.7), "pink", g=2, wag=False)
    md.E((3.6, -1.4, 5.1), (2.7, 1.7, 0.5), "yellow", R=rot(ay=35, az=-20), g=3, mirror=True)
    md.eye(8.6, 2.8, head)
    return md


def d07(w):  # 魟魚
    pal = {"top": ((0xF2, 0xD2, 0x92), (0xD2, 0xA2, 0x64), (0x9A, 0x6E, 0x4C)),
           "tail": ((0xD2, 0xA2, 0x64), (0x9A, 0x6E, 0x4C)),
           "spot": (0x5A, 0xB8, 0xFF),
           "under": ((0xFF, 0xFF, 0xF4), (0xD8, 0xD8, 0xD0))}

    def pat(m, x, y, z, q):
        if m == "top":
            return [((np.sin(x * 1.05 + 0.6) * np.sin(z * 1.05 + 1.5) > 0.62) & (q[:, 1] > 0.2), "spot"),
                    (q[:, 1] < -0.25, "under")]

    def wing(l):
        t = (l[:, 2] + 7) / 14
        return (l[:, 0] < 9.0 * (1 - t) ** 0.8 + 0.3) & (l[:, 0] > -7.5 * (1 - t) ** 1.2 - 0.3)
    md = Model(pal, pat, bend=(-5.5, 32, 6), pitch=38, weight={"spot": 1.4})
    md.E((1.5, 0.5, 0), (9.0, 2.5, 4.6), "top")
    R = rot(ax=(-24 if w else 9))
    md.E(np.array([1.5, 0.2, 0.0]) + R @ [0, 0, 7], (9.0, 1.1, 7), "top", R=R, clip=wing, g=1, mirror=True)
    md.seg((-5.5, 0.3, 0), (-14.0, 0.3, 0), 1.2, 0.7, "tail", g=2)
    md.E((6.4, 2.3, 2.3), (1.5, 1.1, 1.4), "top", mirror=True)
    md.eye_at((6.4, 3.0, 2.6), (0.25, 0.9, 0.32), 3)
    return md


def d08(w):  # 藍倒吊
    pal = {"blue": ((0x6E, 0xBC, 0xFF), (0x2E, 0x7C, 0xF0), (0x20, 0x4C, 0xB4)),
           "bfin": ((0x2E, 0x7C, 0xF0), (0x20, 0x4C, 0xB4)),
           "navy": (0x1C, 0x1E, 0x4C),
           "yellow": ((0xFF, 0xE8, 0x5A), (0xF0, 0xBC, 0x2C))}

    def pat(m, x, y, z, q):
        if m == "blue":
            band = (y > 0.4) & (y < 5.4 - 0.05 * (x + 1) ** 2 + 0.6) & (x > -9.5) & (x < 6.2)
            hole = ((x + 1.2) / 4.6) ** 2 + ((y - 2.7) / 1.45) ** 2 < 1
            return [(band & ~hole, "navy"), ((x < -6.5) & (y > -0.6), "navy")]
        if m == "yellow":
            return [((np.abs(y) > 3.1) & (x < -9), "navy")]
        if m == "bfin":
            return [((np.abs(y) > 7.6), "navy")]
    md = Model(pal, pat, bend=(-5, 38, 5), weight={"navy": 1.15})
    body = ((1.5, 0, 0), (10, 7, 5.0))
    md.E(*body, "blue")
    md.E((-8, 0, 0), (3, 2.5, 1.8), "blue")
    md.E((-11.5, 0, 0), (3, 5.2, 0.8), "yellow", clip=fan(3, 1.6, 0.9, 1.2, 3.0), g=1)
    md.E((0.5, 6.6, 0), (8, 1.9, 0.8), "bfin", g=2, wag=False)
    md.E((-1.5, -6.4, 0), (6.5, 1.7, 0.8), "bfin", g=2, wag=False)
    md.E((4.6, -1.8, 4.9), (2.5, 1.6, 0.5), "yellow", R=rot(ay=35, az=-25), g=3, mirror=True)
    md.eye(8.8, 2.0, body)
    return md


def d09(w):  # 神仙魚
    pal = {"silver": ((0xFF, 0xFF, 0xFF), (0xDC, 0xE4, 0xEE), (0xA8, 0xB4, 0xCC)),
           "fin": ((0xDC, 0xE4, 0xEE), (0xA8, 0xB4, 0xCC)),
           "gold": ((0xFF, 0xDA, 0x6A), (0xE8, 0xA8, 0x40)), "k": OUTLINE}

    def pat(m, x, y, z, q):
        stripe = ((x > 2.6) & (x < 4.2)) | ((x > -1.6) & (x < 0.0)) | ((x > -5.4) & (x < -4.0))
        if m == "silver":
            return [((y > 3.4) & (x > 4.2), "gold"), (stripe, "k")]
        if m == "fin":
            return [(stripe, "k")]
    md = Model(pal, pat, bend=(-4.5, 38, 4), weight={"k": 1.2})
    body = ((2, 0, 0), (7.2, 7.0, 4.8))
    md.E(*body, "silver")
    md.E((8.4, -0.4, 0), (2.4, 2.0, 1.7), "silver")
    md.E((-2.2, 9, 0), (5.6, 2.5, 0.8), "fin", tilt=118, g=2, wag=False)
    md.E((-2.2, -9, 0), (5.6, 2.5, 0.8), "fin", tilt=-118, g=2, wag=False)
    md.E((-8.0, 0, 0), (3.6, 4.8, 0.8), "fin", clip=fan(3.6, 1.3, 0.7), g=1)
    md.seg((4.6, -5.6, 1.2), (2.4, -13.6, 2.0), 0.8, 0.75, "gold", g=3, mirror=True, wag=False)
    md.eye(6.6, 1.2, body)
    return md


def d10(w):  # 雀鯛
    pal = {"blue": ((0x80, 0xD4, 0xFF), (0x2E, 0x8C, 0xF4), (0x24, 0x54, 0xC0)),
           "bfin": ((0x2E, 0x8C, 0xF4), (0x24, 0x54, 0xC0)),
           "yellow": ((0xFF, 0xF2, 0x74), (0xFF, 0xCC, 0x30), (0xD0, 0x90, 0x28))}

    def pat(m, x, y, z, q):
        if m == "blue":
            return [((y < -2.8) | (x < -4.0 - 0.7 * y), "yellow")]
    md = Model(pal, pat, bend=(-3.5, 38, 4))
    body = ((2.5, 0, 0), (8.5, 5.8, 4.2))
    md.E(*body, "blue")
    md.E((-5.5, 0, 0), (3, 2.5, 1.9), "yellow")
    md.E((-9.5, 0, 0), (3.6, 5.2, 0.8), "yellow", clip=fan(3.6, 1.4, 0.9, 2.4, 3.0), g=1)
    md.E((1.5, 5.4, 0), (6, 2.0, 0.8), "bfin", g=2, wag=False)
    md.E((-0.5, -5.0, 0), (3.5, 1.8, 0.7), "yellow", g=2, wag=False)
    md.E((5, -1.4, 4.2), (2.2, 1.5, 0.5), "yellow", R=rot(ay=35, az=-20), g=3, mirror=True)
    md.eye(8.8, 1.4, body)
    return md


def d11(w):  # 獅子魚
    pal = {"red": ((0xF4, 0x70, 0x4C), (0xC8, 0x3C, 0x3C), (0x8C, 0x28, 0x40)),
           "cream": ((0xFF, 0xF4, 0xDC), (0xE4, 0xC8, 0xA8)),
           "spine": ((0xFF, 0xF4, 0xDC), (0xE4, 0xC8, 0xA8)),
           "fan": ((0xFF, 0xF4, 0xDC), (0xE4, 0xC8, 0xA8))}

    def pat(m, x, y, z, q):
        if m == "red":
            return [((np.sin(x * 1.25 - 0.3) > 0.45) & (x < 6.0), "cream")]
        if m == "spine":
            return [(np.floor(y / 1.8) % 2 == 0, "red")]
        if m == "fan":
            th = np.arctan2(q[:, 1], -q[:, 0])
            return [(np.sin(th * 6) > 0.35, "red")]
        if m == "tail":
            return [(np.sin(x * 2.6) * np.sin(y * 2.0) > 0.3, "red")]
    pal["tail"] = pal["cream"]

    def scallop(l):
        th = np.arctan2(l[:, 1], -l[:, 0])
        rad = np.hypot(l[:, 0], l[:, 1]) / 8.5
        return (l[:, 0] < 0.8) & (np.abs(th) < 1.45) & (rad < 0.70 + 0.30 * np.abs(np.cos(th * 3.0)))
    md = Model(pal, pat, bend=(-4, 38, 5), weight={"red": 1.1})
    body = ((1.5, -0.8, 0), (9.0, 5.6, 4.8))
    md.E(*body, "red")
    md.E((-6.5, -0.8, 0), (3, 2.4, 1.9), "red")
    md.E((-10.5, -0.8, 0), (3.4, 4.4, 0.8), "tail", clip=fan(3.4, 1.4, 0.8), g=1)
    for i in range(7):
        bx = 6.5 - 1.7 * i
        a = np.radians(22 - 9.5 * i)
        ln = 8.6 - 0.35 * abs(i - 2)
        md.seg((bx, 3.2, 0), (bx + ln * np.sin(a), 3.2 + ln * np.cos(a), 0), 0.85, 0.75, "spine",
               g=4 + i % 2, wag=False)
    R = rot(ay=(58 if w else 76)) @ rot(az=28)
    md.E((2.0, -2.6, 3.8), (8.5, 8.5, 0.6), "fan", R=R, clip=scallop, g=2, mirror=True)
    md.E((-1.5, -5.6, 0), (3, 2.8, 0.7), "tail", g=3, wag=False)
    md.eye(8.0, 0.8, body)
    return md


def d12(w):  # 飛魚
    pal = {"blue": ((0x8E, 0xD0, 0xFF), (0x3E, 0x8E, 0xE8), (0x2C, 0x58, 0xB0)),
           "bfin": ((0x3E, 0x8E, 0xE8), (0x2C, 0x58, 0xB0)),
           "silver": ((0xFF, 0xFF, 0xFF), (0xD0, 0xDC, 0xEC)),
           "wing": ((0xD0, 0xF4, 0xFF), (0x94, 0xCC, 0xF4)), "ray": (0x94, 0xCC, 0xF4)}

    def pat(m, x, y, z, q):
        if m == "blue":
            return [(y < -0.7, "silver")]
        if m == "wing":
            return [(np.sin(q[:, 0] * 7 + q[:, 2] * 2) > 0.55, "ray")]

    def taper(l):
        t = (l[:, 2] + 7.0) / 14
        return np.abs(l[:, 0] + 1.2 * t) < 1.2 + 2.4 * np.sin(np.clip(t, 0, 1) * 2.4)
    md = Model(pal, pat, bend=(-6, 32, 5))
    body = ((1.5, 0, 0), (11.5, 3.9, 3.6))
    md.E(*body, "blue")
    md.E((-8.5, 0, 0), (3.2, 2.0, 1.5), "blue")
    md.E((-11.6, 2.4, 0), (3.2, 1.3, 0.7), "bfin", tilt=-46, g=1)
    md.E((-11.8, -3.0, 0), (3.9, 1.3, 0.7), "bfin", tilt=54, g=1)
    R = rot(ax=(-20 if w else -42), ay=-24)
    md.E(np.array([5.0, 0.8, 2.6]) + R @ [0, 0, 7.0], (3.6, 0.6, 7.0), "wing", R=R, clip=taper, g=2,
         mirror=True, wag=False)
    R = rot(ax=(0 if w else 24), ay=-30)
    md.E(np.array([-3.0, -1.6, 2.4]) + R @ [0, 0, 3.0], (1.9, 0.55, 3.0), "wing", R=R, g=3, mirror=True,
         wag=False)
    md.E((-5.5, 3.2, 0), (2.2, 1.4, 0.7), "bfin", g=3, wag=False)
    md.eye(10.0, 0.9, body)
    return md


def f01(w):  # 海葵
    pal = {"base": ((0xCC, 0x8E, 0xEC), (0x9A, 0x5C, 0xC8), (0x6A, 0x3E, 0x9A)),
           "tent": ((0xFF, 0xBC, 0xDA), (0xF8, 0x80, 0xB4), (0xC8, 0x58, 0x98)),
           "tip": (0xFF, 0xF2, 0xC4)}
    md = Model(pal, pitch=12)
    md.E((0, -9.5, 0), (7.5, 5.0, 7.5), "base")
    md.E((0, -13.0, 0), (9.0, 1.7, 9.0), "base")
    md.E((0, -5.6, 0), (6.6, 2.0, 6.6), "tent")
    sway = 2.2 if w else -0.8
    for k in range(9):
        a = np.radians(40 * k + 10)
        c, s = np.cos(a), np.sin(a)
        mid = (9.0 * c + sway * 0.3, 0.5, 9.0 * s)
        tip = (11.0 * c + sway, 6.5 - (1.0 if w and k % 2 else 0), 11.0 * s)
        md.chain([(5.5 * c, -5.5, 5.5 * s), mid, tip], [1.9, 1.7, 1.4], "tent", g=1 + k)
        md.E(tip, (1.6, 1.6, 1.6), "tip", g=1 + k)
    for k in range(5):
        a = np.radians(72 * k + 30)
        c, s = np.cos(a), np.sin(a)
        tip = (5.0 * c - sway * 0.7, 9.5 + (1.0 if w and k % 2 else 0), 5.0 * s)
        md.chain([(2.5 * c, -5.0, 2.5 * s), (4.2 * c, 3.0, 4.2 * s), tip], [1.8, 1.6, 1.4], "tent", g=11 + k)
        md.E(tip, (1.6, 1.6, 1.6), "tip", g=11 + k)
    md.chain([(0, -5, 0), (0, 4, 0), (sway * 0.5, 11.0, 0)], [1.8, 1.6, 1.4], "tent", g=17)
    md.E((sway * 0.5, 11.0, 0), (1.6, 1.6, 1.6), "tip", g=17)
    return md


def f02(w):  # 寄居蟹
    pal = {"shell": ((0xFF, 0xEA, 0xC4), (0xE8, 0xBC, 0x88), (0xB0, 0x80, 0x60)),
           "band": ((0xD8, 0x86, 0x52), (0xA8, 0x5C, 0x44)),
           "red": ((0xFF, 0x80, 0x5C), (0xE8, 0x48, 0x3C), (0xA8, 0x2C, 0x3C))}

    def pat(m, x, y, z, q):
        if m == "shell":
            s = -0.45 * x + 0.89 * y
            return [(np.sin(s * 1.25 + 0.6) > 0.45, "band")]
    md = Model(pal, pat, pitch=8)
    md.E((-3.5, -3.6, 0), (8, 7.8, 6.8), "shell", g=1)
    md.E((-7.3, 3.6, 0), (5, 4.6, 4.6), "shell", g=1)
    md.E((-9.4, 7.6, 0), (3.1, 2.9, 2.9), "shell", g=1)
    md.E((-10.5, 10.6, 0), (1.7, 1.7, 1.7), "shell", g=1)
    md.E((5.6, -6.2, 0), (4.6, 3.6, 4.2), "red", g=2)
    md.E((10.4, -8.8 + (1.2 if w else 0), 3.6), (3.2, 2.5, 2.3), "red", g=3, mirror=True)
    md.E((12.6, -7.6 + (1.8 if w else 0), 3.6), (1.6, 1.0, 1.2), "red", g=3, mirror=True)
    for i, (bx, tz) in enumerate([(6.5, 6.4), (3.6, 7.4)]):
        sw = (1.3 if i else -1.3) * (1 if w else -0.2)
        md.chain([(bx, -7.6, 3.4), (bx + 1.0, -9.0, tz), (bx + 1.4 + sw, -13.0, tz + 0.4)], [1.2, 1.1, 0.9],
                 "red", g=4 + i, mirror=True)
    md.seg((8.0, -3.6, 1.7), (9.4, -0.2, 2.1), 0.9, 0.9, "red", g=2, mirror=True)
    md.E((9.6, 0.6, 2.1), (1.3, 1.3, 1.3), "red", g=2, mirror=True)
    md.eye_at((9.9, 0.9, 2.9), (0.5, 0.1, 0.85), 2)
    return md


def f03(w):  # 海星
    pal = {"orange": ((0xFF, 0xBC, 0x5C), (0xF8, 0x82, 0x3C), (0xC8, 0x52, 0x34)),
           "dot": (0xFF, 0xEC, 0xA8), "core": (0xE0, 0x5A, 0x3C)}

    def pat(m, x, y, z, q):
        r = np.hypot(x, z)
        dots = (np.abs((r % 3.2) - 1.6) < 0.55) & (q[:, 1] > 0.55) & (np.abs(q[:, 2]) < 0.45) & (r > 2.5)
        return [(dots, "dot"), ((r < 1.7) & (q[:, 1] > 0), "core")]
    md = Model(pal, pat, pitch=58)
    md.E((0, 0, 0), (5, 2.5, 5), "orange")
    for k in range(5):
        a = np.radians(72 * k)
        d = np.array([np.sin(a), 0, -np.cos(a)])
        lift = (3.2 if k % 2 == 0 else 1.2) if w else 0.0
        R = rot(ay=-np.degrees(a) + 90)   # 區域的 z 朝手臂側邊，花紋才沿著手臂排
        n = 8
        for i in range(n):
            t = i / (n - 1)
            rr = 3.5 - 2.1 * t
            c = d * (3.0 + 9.4 * t) + [0, lift * t * t, 0]
            md.E(c, (rr, rr * 0.6 + 0.3, rr), "orange", R=R, g=1 + k)
    return md


def s01(w):  # 燈籠魚
    pal = {"navy": ((0x62, 0x80, 0xDC), (0x34, 0x4A, 0xAC), (0x22, 0x2C, 0x74)),
           "fin": ((0x62, 0x80, 0xDC), (0x34, 0x4A, 0xAC)),
           "belly": (0xB4, 0xC6, 0xF0),
           "glow": ((0xFF, 0xFA, 0xB0), (0xFF, 0xD2, 0x40)), "dot": (0xFF, 0xFA, 0xB0)}

    def pat(m, x, y, z, q):
        if m == "navy":
            dots = np.zeros(len(x), bool)
            for px in (-4.6, -1.4, 1.8, 5.0):
                dots |= (x - px) ** 2 + (y + 2.3) ** 2 < 0.9
            return [(y < -3.7, "belly"), (dots, "dot")]
    md = Model(pal, pat, bend=(-4, 38, 4), weight={"dot": 1.6, "glow": 1.2})
    body = ((1.5, 0, 0), (9, 5.3, 4.8))
    md.E(*body, "navy")
    md.E((-6.5, 0, 0), (3, 2.2, 1.7), "navy")
    md.E((-10.5, 0, 0), (3.4, 4.8, 0.8), "fin", clip=fan(3.4, 1.2, 0.9, 2.2, 3.0), g=1)
    md.E((0, 5.0, 0), (3.6, 2.0, 0.7), "fin", g=2, wag=False)
    md.E((-2, -4.7, 0), (3, 1.6, 0.7), "fin", g=2, wag=False)
    md.E((11.0, 2.6, 0), (2.0, 2.0, 2.0), "glow", g=3)
    md.eye(7.2, 0.6, body)
    return md


def s02(w):  # 鮟鱇魚
    pal = {"brown": ((0xA4, 0x76, 0x86), (0x74, 0x4C, 0x66), (0x4E, 0x32, 0x54)),
           "fin": ((0xA4, 0x76, 0x86), (0x74, 0x4C, 0x66)),
           "rod": (0x74, 0x4C, 0x66),
           "mouth": (0x8E, 0x2C, 0x46), "teeth": (0xFF, 0xFF, 0xFF),
           "glow": ((0xFF, 0xFA, 0xB0), (0xFF, 0xD2, 0x40))}

    def pat(m, x, y, z, q):
        if m == "brown":
            d = 9.5 - x
            yc = -3.6 - 0.05 * d * d
            inside = (np.abs(y - yc) < 1.9) & (x > 1.2)
            th = np.arctan2(z, x)
            up = inside & (y > yc + 0.5) & (np.sin(th * 10 + 0.8) > -0.1)
            dn = inside & (y < yc - 0.9) & (np.sin(th * 10 + 0.8) < -0.2)
            return [(inside, "mouth"), (up | dn, "teeth")]
    md = Model(pal, pat, bend=(-7, 38, 3), weight={"teeth": 1.3, "mouth": 1.1})
    body = ((-0.5, -1.5, 0), (10, 8.4, 7.6))
    md.E(*body, "brown")
    md.E((-9.4, -1.5, 0), (3, 2.6, 2.0), "brown")
    md.E((-12.0, -1.5, 0), (2.4, 3.8, 0.8), "fin", clip=fan(2.4, 1.4, 0.8), g=1)
    md.E((-4.5, 6.4, 0), (3.2, 1.8, 0.8), "fin", g=2, wag=False)
    md.E((-2.5, -3.5, 7.6), (2.5, 1.6, 0.6), "fin", R=rot(ay=40, az=-25), g=2, mirror=True, wag=False)
    sw = 1.2 if w else 0
    md.chain([(3.5, 6.4, 0), (6.5, 11.0, 0), (10.6, 12.2 - sw * 0.3, sw)], [0.95, 0.85, 0.8], "rod", g=3,
             wag=False)
    md.E((11.8, 10.6 - sw * 0.6, sw), (2.0, 2.0, 2.0), "glow", g=4, wag=False)
    md.eye(4.6, 2.4, body)
    return md


def s03(w):  # 皇帶魚
    pal = {"silver": ((0xFF, 0xFF, 0xFF), (0xD4, 0xE0, 0xF0), (0x9C, 0xAC, 0xD0)),
           "red": ((0xFF, 0x6E, 0x6E), (0xD8, 0x38, 0x50)),
           "spot": (0x6A, 0x8C, 0xD8)}

    def pat(m, x, y, z, q):
        if m == "silver":
            return [((np.sin(x * 1.3) > 0.72) & (np.abs(q[:, 1]) < 0.4) & (x < 8), "spot")]
    md = Model(pal, pat)
    ph = 1.7 if w else 0.0
    xs = np.arange(10.5, -13.6, -1.15)
    for i, x in enumerate(xs):
        t = (10.5 - x) / 24.0
        y = -0.8 + 2.4 * t ** 0.8 * np.sin(x * 0.36 + ph)
        z = 5.5 * t ** 0.7 * np.sin(x * 0.36 + ph + 1.4)
        ry, rz = 2.9 - 1.6 * t, 2.6 - 1.2 * t
        md.E((x, y, z), (1.9, ry, rz), "silver", g=0)
        md.E((x, y + ry + 0.2, z), (1.2, 1.1, 0.7), "red", g=1)
    head = ((11.2, -0.8, 0), (3.2, 3.5, 2.8))
    md.E(*head, "silver")
    for a, b in [((11.0, 2.6, 0), (9.0, 10.2, 0)), ((9.6, 2.6, 0), (5.2, 9.0, 0)), ((12.2, 2.2, 0), (13.0, 8.2, 0))]:
        md.seg(a, b, 0.85, 0.75, "red", g=2)
    md.seg((8.8, -3.4, 1.0), (3.0, -10.0, 2.2), 0.8, 0.75, "red", g=3, mirror=True)
    md.E((2.6, -10.6, 2.2), (1.3, 1.3, 1.0), "red", g=3, mirror=True)
    md.eye(12.2, 0.2, head)
    return md


# ---------------------------------------------------------------- 訪客

def puffer(w):  # 河豚
    pal = {"yellow": ((0xFF, 0xEE, 0x8E), (0xF4, 0xC8, 0x52), (0xC0, 0x8C, 0x3C)),
           "cream": ((0xFF, 0xFF, 0xF4), (0xDC, 0xD4, 0xBC)),
           "spot": (0x9C, 0x66, 0x3C),
           "fin": ((0xFF, 0xB2, 0x5A), (0xE0, 0x80, 0x3A))}

    def pat(m, x, y, z, q):
        if m == "yellow":
            spots = (np.sin(x * 1.25 + 0.5) * np.sin(y * 1.25 + 1) * np.cos(z * 1.25) > 0.42) & (y > -0.5)
            return [(spots, "spot"), (y < -2.2, "cream")]
    md = Model(pal, pat, bend=(-7, 40, 3), weight={"spot": 1.2})
    body = ((1.5, 0, 0), (9.2, 8.6, 8.2))
    md.E(*body, "yellow")
    c, r = np.array(body[0]), np.array(body[1])
    for i in range(26):   # 一身短刺
        yy = 1 - 2 * (i + 0.5) / 26
        a = i * 2.39996
        v = np.array([np.cos(a) * np.sqrt(1 - yy * yy), yy, np.sin(a) * np.sqrt(1 - yy * yy)])
        if v[0] > 0.55:
            continue
        md.E(c + v * r * 1.03, (1.15, 1.15, 1.15), "cream", g=5)
    md.E((-8.2, 0, 0), (2.6, 2.2, 1.9), "yellow")
    md.E((-11.4, 0, 0), (2.7, 3.4, 0.8), "fin", clip=fan(2.7, 1.2, 0.8), g=1)
    md.E((-4.0, 8.2, 0), (2.3, 1.6, 0.7), "fin", g=2, wag=False)
    md.E((0.5, -1.5, 8.4), (2.3, 1.8, 0.6), "fin", R=rot(ay=30, az=-20), g=3, mirror=True, wag=False)
    md.E((10.4, -1.6, 0), (1.2, 1.3, 1.9), "fin", g=4)
    md.eye(6.4, 2.8, body)
    return md


def seahorse(w):  # 海馬
    pal = {"body": ((0xFF, 0xDA, 0x6A), (0xF8, 0xA8, 0x3C), (0xC8, 0x70, 0x30)),
           "belly": ((0xFF, 0xF4, 0xC4), (0xE8, 0xC8, 0x88)), "ridge": (0xE8, 0xC8, 0x88),
           "fin": (0xFF, 0x9C, 0x8C)}

    def pat(m, x, y, z, q):
        if m == "tum":
            front = q[:, 0] > 0.25
            return [(front, "belly"), (front & (np.sin(y * 2.4) > 0.5), "ridge")]
        if m == "body":
            return [((np.sin(y * 2.4 + x) > 0.86), "belly")]
    pal["tum"] = pal["body"]
    md = Model(pal, pat)
    dx = -1.5
    head = ((2 + dx, 8.6, 0), (3.9, 3.6, 3.4))
    md.E(*head, "body")
    md.seg((5 + dx, 8.0, 0), (9.6 + dx, 7.0, 0), 1.6, 1.3, "body")
    md.E((10.2 + dx, 7.0, 0), (1.5, 1.6, 1.5), "body")
    md.E((0.6 + dx, 12.2, 0), (1.7, 1.6, 1.3), "body")
    md.E((-1.6 + dx, 10.4, 0), (1.4, 1.3, 1.1), "body")
    md.chain([(0.6 + dx, 6.0, 0), (-0.4 + dx, 3.0, 0)], [3.0, 3.3], "body", zs=0.9)
    md.E((0.6 + dx, -0.6, 0), (4.7, 4.9, 3.8), "tum")
    if w:
        pts = [(-0.5, -4.5), (-1.2, -8.0), (-0.2, -11.2), (2.8, -12.6), (5.8, -11.8), (6.8, -9.2), (5.2, -7.6)]
    else:
        pts = [(-0.5, -4.5), (-0.5, -8.0), (1.0, -11.0), (3.8, -12.3), (6.2, -10.8), (6.0, -8.3), (4.2, -7.6)]
    md.chain([(x + dx, y, 0) for x, y in pts], [2.9, 2.3, 1.9, 1.6, 1.4, 1.25, 1.15], "body", zs=0.95)
    md.E((-4.4 + dx, 0.6, 0), (2.5 if w else 2.0, 2.9, 0.7), "fin", g=1)
    md.eye(3.0 + dx, 9.2, head)
    return md


def sunfish(w):  # 翻車魚
    pal = {"grey": ((0xC8, 0xDC, 0xF0), (0x8E, 0xAA, 0xD0), (0x5C, 0x74, 0xA8)),
           "fin": ((0x8E, 0xAA, 0xD0), (0x5C, 0x74, 0xA8)),
           "pale": ((0xF4, 0xF8, 0xFC), (0xC8, 0xD2, 0xE0))}

    def pat(m, x, y, z, q):
        if m == "grey":
            spots = (np.sin(x * 1.2 + 1) * np.sin(y * 1.2) > 0.68) & (x < 4)
            return [(spots, "pale"), (y < -3.4 - 0.03 * (x - 2) ** 2, "pale")]

    def frill(l):
        return l[:, 0] > -2.9 * (0.62 + 0.38 * np.abs(np.cos(l[:, 1] * 0.8)))
    md = Model(pal, pat)
    body = ((2.6, 0, 0), (10.6, 9.4, 5.2))
    md.E(*body, "grey")
    md.E((-7.0, 0, 0), (2.9, 8.6, 1.8), "pale", clip=frill, g=1)
    lean = 28 if w else -6
    R = rot(ax=lean, az=8)
    md.E(np.array([-3.8, 6.6, 0]) + R @ [0, 3.8, 0], (2.6, 3.9, 0.9), "fin", R=R, g=2)
    R = rot(ax=lean, az=-8)
    md.E(np.array([-3.8, -6.6, 0]) + R @ [0, -3.8, 0], (2.6, 3.9, 0.9), "fin", R=R, g=2)
    md.E((2.4, -0.5, 5.3), (1.6, 2.4, 0.5), "fin", R=rot(ay=30), g=3, mirror=True)
    md.E((12.8, -1.0, 0), (1.2, 1.5, 1.6), "pale", g=4)
    md.eye(9.2, 2.4, body)
    return md


def small(w):  # 記帳的小魚：淺灰階，app 會用分類的顏色乘上去
    pal = {"body": ((0xFF, 0xFF, 0xFF), (0xE2, 0xE5, 0xEC), (0xBC, 0xC2, 0xD0)),
           "fin": ((0xE2, 0xE5, 0xEC), (0xBC, 0xC2, 0xD0))}
    md = Model(pal, bend=(-2, 40, 2), cell=16)
    body = ((1.9, 0, 0), (4.3, 3.1, 2.7))
    md.E(*body, "body")
    md.E((-2.2, 0, 0), (2.0, 1.5, 1.2), "body")
    md.E((-4.5, 0, 0), (2.0, 3.6, 0.7), "fin", clip=fan(2.0, 0.5, 1.0), g=1)
    md.E((1.2, 2.9, 0), (2.0, 1.2, 0.6), "fin", g=2, wag=False)
    md.eye(4.0, 0.5, body, size=1)
    return md


FISH = {"D01": d01, "D02": d02, "D03": d03, "D04": d04, "D05": d05, "D06": d06, "D07": d07, "D08": d08,
        "D09": d09, "D10": d10, "D11": d11, "D12": d12, "F01": f01, "F02": f02, "F03": f03,
        "S01": s01, "S02": s02, "S03": s03}
VISITORS = {"puffer": puffer, "seahorse": seahorse, "sunfish": sunfish}
ALL = {**FISH, **VISITORS, "Small": small}


def make_sheet(key):
    fn = ALL[key]
    cell = fn(0).cell
    sheet = np.zeros((cell * 2, cell * TURNS, 4), np.uint8)
    touched = 0
    for w in (0, 1):
        for t in range(TURNS):
            img, touch = render(fn(w).finish(w), 2 * np.pi * t / TURNS)
            touched += touch
            sheet[w * cell:(w + 1) * cell, t * cell:(t + 1) * cell] = img
    colours = len({c for v in fn(0).pal.values() for c in ([v] if isinstance(v[0], int) else v)} - {OUTLINE})
    return key, sheet, touched, colours


# ---------------------------------------------------------------- 造景（直接畫）

def autoshade(g, mid):
    """色號 mid 的區塊：左、上靠空的變亮（mid-1），右、下靠空的變暗（mid+1）。"""
    pad = np.pad(g, 1)
    m = g == mid
    out = g.copy()
    out[m & ((pad[1:-1, 2:] == 0) | (pad[2:, 1:-1] == 0))] = mid + 1
    out[m & ((pad[1:-1, :-2] == 0) | (pad[:-2, 1:-1] == 0))] = mid - 1
    return out


def canvas():
    img = Image.new("L", (32, 32), 0)
    return img, ImageDraw.Draw(img)


def g01():  # 水草
    pal = [(0xA4, 0xEA, 0x6E), (0x52, 0xC0, 0x5E), (0x2C, 0x86, 0x5A)]
    g = np.zeros((32, 32), np.uint8)
    for bx, h, ph, wd in [(7, 22, 0.0, 3), (15, 29, 1.6, 3), (23, 18, 3.1, 3), (11, 13, 4.4, 2), (20, 25, 5.2, 2)]:
        for y in range(30, 30 - h, -1):
            t = (30 - y) / h
            x = bx + int(round(2.3 * np.sin(y * 0.42 + ph) * min(1, t * 2.5)))
            ww = wd if t < 0.82 else max(1, wd - 1)
            g[y, max(1, x):min(31, x + ww)] = 2
    return autoshade(g, 2), pal, []


def g02():  # 石頭
    pal = [(0xCC, 0xD0, 0xE0), (0x96, 0x9A, 0xB8), (0x66, 0x68, 0x90), (0x8C, 0xD4, 0x6E), (0x52, 0xA8, 0x5C)]
    img, d = canvas()
    for cx, cy, rx, ry in [(13, 22, 11, 9), (25, 26, 5.5, 5)]:
        d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry + 6), fill=3)
        d.ellipse((cx - rx, cy - ry, cx + rx - 2.5, cy + ry + 2), fill=2)
        d.ellipse((cx - rx * 0.7, cy - ry * 0.85, cx + rx * 0.2, cy - ry * 0.1), fill=1)
    d.line((14, 19, 17, 23, 16, 27), fill=3)
    d.line((6, 24, 9, 26), fill=3)
    for x, y in [(8, 14), (9, 14), (10, 13), (11, 13), (12, 13), (13, 13), (14, 14), (15, 14)]:
        d.point((x, y), fill=4)
        d.point((x, y + 1), fill=5 if x % 3 else 4)
    d.point((12, 15), fill=5)
    d.point((9, 16), fill=5)
    g = np.array(img)
    g[31:] = 0
    return g, pal, []


def g03():  # 貝殼
    pal = [(0xFF, 0xEC, 0xEC), (0xFF, 0xBC, 0xC8), (0xE8, 0x88, 0xA8), (0xFF, 0xE4, 0xB4), (0xE0, 0xB0, 0x88)]
    img, d = canvas()
    hx, hy, R = 16, 29, 14
    d.pieslice((hx - R, hy - R, hx + R, hy + R), 196, 344, fill=2)
    for a in range(206, 340, 19):   # 邊緣的波浪
        x, y = hx + (R - 0.5) * np.cos(np.radians(a)), hy + (R - 0.5) * np.sin(np.radians(a))
        d.ellipse((x - 2.6, y - 2.6, x + 2.6, y + 2.6), fill=2)
    for a in range(206, 340, 19):
        x, y = hx + (R + 0.5) * np.cos(np.radians(a)), hy + (R + 0.5) * np.sin(np.radians(a))
        d.line((hx, hy - 1, x, y), fill=1)
    for a in range(196, 350, 19):
        x, y = hx + (R - 0.5) * np.cos(np.radians(a)), hy + (R - 0.5) * np.sin(np.radians(a))
        d.line((hx, hy - 1, x, y), fill=3)
    d.rectangle((11, 27, 21, 30), fill=4)
    d.rectangle((11, 30, 21, 30), fill=5)
    d.point([(11, 27), (21, 27)], fill=0)
    return np.array(img), pal, []


def g04():  # 珊瑚
    pal = [(0xFF, 0xA4, 0x94), (0xF2, 0x5E, 0x70), (0xB8, 0x38, 0x5E), (0xFF, 0xE0, 0xC8)]
    img, d = canvas()
    tips = []

    def branch(x, y, ang, ln, wd, depth):
        x2, y2 = x + ln * np.sin(np.radians(ang)), y - ln * np.cos(np.radians(ang))
        d.line((x, y, x2, y2), fill=2, width=wd)
        if depth == 0:
            tips.append((int(round(x2)), int(round(y2))))
            return
        for da in ((-32, 24) if depth % 2 else (-22, 34)):
            branch(x2, y2, ang + da, ln * 0.78, max(2, wd - 1), depth - 1)
    branch(16, 30, -4, 9, 4, 3)
    branch(13, 30, -38, 7, 3, 2)
    branch(19, 30, 40, 7, 3, 2)
    g = np.array(img)
    g[:1] = 0
    g[31:] = 0
    g[:, :1] = 0
    g[:, 31:] = 0
    g = autoshade(g, 2)
    over = [(x, y, pal[3]) for x, y in tips if 1 <= x <= 30 and 1 <= y <= 30 and g[y, x]]
    return g, pal, over


def g05():  # 氣泡石
    pal = [(0xB8, 0xD0, 0xD8), (0x7E, 0x9C, 0xB0), (0x52, 0x6C, 0x8C), (0x38, 0x48, 0x68)]
    img, d = canvas()
    d.ellipse((4, 22, 28, 36), fill=3)
    d.ellipse((4, 22, 26, 34), fill=2)
    d.ellipse((7, 23, 19, 27), fill=1)
    for x, y in [(11, 27), (17, 25), (22, 28), (8, 29), (15, 29)]:
        d.rectangle((x, y, x + 1, y + 1), fill=4)
    g = np.array(img)
    g[31:] = 0
    ring, hi = (0xBC, 0xF0, 0xFF), (0xFF, 0xFF, 0xFF)
    over = []
    for cx, cy, r in [(16, 17, 2), (12, 11, 3), (20, 7, 2), (15, 3, 1), (22, 14, 1), (9, 18, 1)]:
        if r == 1:
            over += [(cx, cy, ring), (cx + 1, cy, ring), (cx, cy + 1, ring), (cx + 1, cy + 1, ring), (cx, cy, hi)]
            continue
        for a in range(0, 360, 10):
            over.append((int(round(cx + r * np.cos(np.radians(a)))), int(round(cy + r * np.sin(np.radians(a)))), ring))
        over.append((cx - r + 1, cy - r + 1, hi))
    return g, pal, over


def g06():  # 海帶林
    pal = [(0xC4, 0xD2, 0x52), (0x82, 0xA0, 0x3C), (0x4C, 0x70, 0x3E)]
    g = np.zeros((32, 32), np.uint8)
    for bx, h, ph in [(6, 29, 0.0), (16, 26, 2.0), (25, 29, 4.0), (11, 17, 1.0), (21, 14, 3.0)]:
        for y in range(30, 30 - h, -1):
            t = (30 - y) / h
            x = bx + int(round(1.5 * np.sin(y * 0.33 + ph)))
            g[y, x:x + 2] = 2
            k = (30 - y) % 5
            if 0.08 < t < 0.97 and k in (0, 1):
                side = 1 if ((30 - y) // 5) % 2 else -1
                lo, hi = (x + 2, x + 5 - k) if side > 0 else (x - 3 + k, x)
                g[y - k, max(1, lo):min(31, hi)] = 2
    g[:1] = 0
    return autoshade(g, 2), pal, []


def g07():  # 沉船
    pal = [(0xDC, 0xAC, 0x6C), (0xB0, 0x7A, 0x4E), (0x7A, 0x4E, 0x42), (0x3C, 0x2E, 0x4A),
           (0xF2, 0xEA, 0xD4), (0xC6, 0xBE, 0xB0)]
    img, d = canvas()
    d.line((13, 22, 16, 4), fill=3, width=2)                                   # 桅
    d.line((10, 9, 22, 7), fill=3)                                             # 橫桿
    d.polygon([(11, 10), (21, 8), (21, 15), (18, 13), (16, 17), (13, 14), (11, 15)], fill=5)   # 破帆
    d.line((19, 9, 19, 12), fill=6)
    d.line((14, 10, 14, 13), fill=6)
    d.polygon([(1, 18), (4, 30), (25, 30), (30, 14), (27, 14), (24, 20), (6, 21)], fill=2)     # 船身
    d.line((1, 18, 6, 21, 24, 20, 27, 14, 30, 14), fill=1)                     # 船舷
    d.line((3, 24, 26, 23), fill=3)
    d.line((4, 27, 25, 26), fill=3)
    d.polygon([(12, 26), (15, 24), (18, 25), (17, 29), (13, 29)], fill=4)      # 破洞
    d.rectangle((21, 25, 22, 26), fill=4)
    d.rectangle((7, 24, 8, 25), fill=4)
    d.point([(21, 25), (7, 24)], fill=1)
    return np.array(img), pal, []


def g08():  # 燈塔
    pal = [(0xFF, 0xFF, 0xFF), (0xD0, 0xD8, 0xE8), (0xF4, 0x58, 0x58), (0xC0, 0x38, 0x4C),
           (0xFF, 0xF4, 0xA0), (0xFF, 0xD0, 0x48), (0x96, 0x9A, 0xB8), (0x66, 0x68, 0x90), (0x3C, 0x2E, 0x4A)]
    img, d = canvas()
    d.ellipse((4, 25, 28, 35), fill=8)
    d.ellipse((4, 25, 26, 33), fill=7)
    d.polygon([(11, 28), (21, 28), (19, 11), (13, 11)], fill=1)
    for y0, y1 in [(13, 16), (20, 23)]:
        for y in range(y0, y1 + 1):
            half = 3 + (y - 11) * 2.0 / 17
            d.line((16 - half, y, 16 + half, y), fill=3)
    g = np.array(img)
    for y in range(11, 29):   # 右邊兩排壓暗
        xs = np.where((g[y] == 1) | (g[y] == 3))[0]
        for x in xs[-2:]:
            g[y, x] = 2 if g[y, x] == 1 else 4
    img = Image.fromarray(g)
    d = ImageDraw.Draw(img)
    d.rectangle((15, 25, 17, 28), fill=9)                 # 門
    d.rectangle((15, 18, 16, 18), fill=9)                 # 窗
    d.rectangle((11, 9, 21, 10), fill=8)                  # 平台
    d.rectangle((13, 5, 19, 8), fill=6)                   # 燈室
    d.rectangle((14, 5, 16, 7), fill=5)
    d.polygon([(12, 4), (20, 4), (16, 1)], fill=3)        # 屋頂
    d.line((17, 2, 19, 4), fill=4)
    g = np.array(img)
    g[31:] = 0
    return g, pal, []


DECOR = {"G01": g01, "G02": g02, "G03": g03, "G04": g04, "G05": g05, "G06": g06, "G07": g07, "G08": g08}


def make_decor(key):
    g, pal, over = DECOR[key]()
    img = to_rgba(g.astype(int) - 1, pal)
    for x, y, rgb in over:
        if 0 <= x < 32 and 0 <= y < 32:
            img[y, x] = (*rgb, 255)
    return img


# ---------------------------------------------------------------- 輸出

def save_imageset(name, arr):
    d = XCASSETS / f"{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr, "RGBA").save(d / f"{name}.png")
    meta = {"images": [{"filename": f"{name}.png", "idiom": "universal", "scale": "1x"},
                       {"idiom": "universal", "scale": "2x"}, {"idiom": "universal", "scale": "3x"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {"preserves-vector-representation": False}}
    (d / "Contents.json").write_text(json.dumps(meta, separators=(",", ":")) + "\n", encoding="utf-8")


def contact(sheets, decor):
    """總覽圖：每種一列，第 0 列的 0、3、…、21 格，加擺尾列的 0、12 格；最後一列是造景。"""
    unit = 128
    keys = list(sheets)
    out = Image.new("RGBA", (unit * 10, unit * (len(keys) + 1)), WATER)
    for r, key in enumerate(keys):
        sheet = Image.fromarray(sheets[key], "RGBA")
        cell = sheets[key].shape[0] // 2
        picks = [(t, 0) for t in range(0, TURNS, 3)] + [(0, 1), (12, 1)]
        for i, (t, w) in enumerate(picks):
            c = sheet.crop((t * cell, w * cell, (t + 1) * cell, (w + 1) * cell))
            out.alpha_composite(c.resize((unit, unit), Image.NEAREST), (i * unit, r * unit))
    for i, key in enumerate(decor):
        c = Image.fromarray(decor[key], "RGBA").resize((unit, unit), Image.NEAREST)
        out.alpha_composite(c, (i * unit, len(keys) * unit))
    out.save(HERE / "assets_contact.png")


def check(expect):
    """尺寸、alpha、Contents.json、imageset 數量。"""
    bad = []
    # 分類小魚（FishSheet-Small-<編號>、Fish-Small-<編號>，稀有色多一個 -Rare）是 make_small_fish.py 產的，這裡不算
    # 地圖素材（Map-*）是 make_map_assets.py 產的，也不算
    sets = sorted(p for p in XCASSETS.iterdir()
                  if p.suffix == ".imageset" and not re.search(r"-Small-\d+(-Rare)?$", p.stem)
                  and not p.stem.startswith("Map-"))
    if len(sets) != 52:
        bad.append(f"imageset 數量 {len(sets)}，應該 52")
    if not (XCASSETS / "Contents.json").exists():
        bad.append("缺 Aquarium/Contents.json")
    for name, size in expect.items():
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
            bad.append(f"{name} 尺寸或格式不對 {im.mode} {im.size}")
        if not np.isin(a[..., 3], (0, 255)).all():
            bad.append(f"{name} 有半透明")
        cw = 16 if "Small" in name else 32
        for y in range(0, a.shape[0], cw):
            for x in range(0, a.shape[1], cw):
                if a[y:y + cw, x:x + cw, 3].sum() == 0:
                    bad.append(f"{name} 第 {y // cw} 列第 {x // cw} 格是空的")
        if name.startswith("Decor-") and not a[31, :, 3].any():
            bad.append(f"{name} 沒貼齊下緣")
    extra = {p.stem for p in sets} - set(expect)
    if extra:
        bad.append(f"多出來的 imageset：{sorted(extra)}")
    return len(sets), bad


def main():
    XCASSETS.mkdir(parents=True, exist_ok=True)
    (XCASSETS / "Contents.json").write_text(
        json.dumps({"info": {"author": "xcode", "version": 1}, "properties": {"provides-namespace": False}},
                   separators=(",", ":")) + "\n", encoding="utf-8")
    with Pool(min(8, max(1, (os.cpu_count() or 2) - 1))) as pool:
        results = pool.map(make_sheet, list(ALL))
    sheets, expect = {}, {}
    for key, sheet, touched, colours in results:
        sheets[key] = sheet
        cell = sheet.shape[0] // 2
        if key in VISITORS:
            one, many = f"Visitor-{key}", f"VisitorSheet-{key}"
        else:
            one, many = f"Fish-{key}", f"FishSheet-{key}"
        save_imageset(one, sheet[:cell, :cell])
        save_imageset(many, sheet)
        expect[one], expect[many] = (cell, cell), (cell * TURNS, cell * 2)
        note = f"  ※ 有 {touched} 格碰到格子邊（外框會斷）" if touched else ""
        print(f"{key:9s} {colours} 色{note}")
    decor = {}
    for key in DECOR:
        decor[key] = make_decor(key)
        save_imageset(f"Decor-{key}", decor[key])
        expect[f"Decor-{key}"] = (32, 32)
    contact(sheets, decor)
    count, bad = check(expect)
    print(f"imageset：{count} 個")
    print("檢查：" + ("全部通過" if not bad else f"{len(bad)} 個問題"))
    for line in bad[:40]:
        print("  -", line)


if __name__ == "__main__":
    main()
