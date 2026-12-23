"""把現有的魚（橢球拼的立體模型）切成方塊，給主畫面 3D 魚缸用。

用法：python design/aquarium/home-3d/export_voxels.py
輸出：同一個資料夾的 voxels.js。每顆方塊四個位元組：x、y、z、第幾個顏色。x 往頭、y 往上、z 往魚的左側。
"""
import base64
import json
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE.parent))
import make_assets as A  # noqa: E402
import make_bid_fish as B  # noqa: E402
import make_small_fish as S  # noqa: E402

THIN = 0.42  # 鰭再薄也至少這麼厚（半徑，單位是一格方塊），不然會切不到


def voxels(md, step):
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

    def cid(name):
        c = md.pal[name]
        c = tuple(c) if isinstance(c[0], int) else tuple(c[1] if len(c) == 3 else c[0])
        if c not in cols:
            cols.append(c)
        return cols.index(c)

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
        c = np.full(len(i), cid(p.m))
        if md.pat:
            q = l[i] / r
            P = p.c0 + l[i] @ p.R0.T
            for mask, name in md.pat(p.m, P[:, 0], P[:, 1], P[:, 2], q) or []:
                c[mask] = cid(name)
        col[i] = c

    white, black = len(cols), len(cols) + 1
    cols += [(255, 255, 255), A.OUTLINE]
    idx = {tuple(g): k for k, g in enumerate(grid)}
    solid = col >= 0
    face = np.zeros(len(pts), bool)
    for k in np.where(solid)[0]:
        g = grid[k]
        for dv in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
            j = idx.get(tuple(g + dv))
            if j is None or not solid[j]:
                face[k] = True
                break
    for p, nrm, size in md.eyes:
        rad = {3: 1.75, 2: 1.35}.get(size, 0.9)
        d = pts - p
        near = face & (np.abs(d[:, 2]) < rad * 1.5) & (np.sign(pts[:, 2]) == np.sign(p[2]))
        rr = np.hypot(d[:, 0], d[:, 1])
        if size > 1:
            col[near & (rr < rad)] = white
        col[near & (np.hypot(d[:, 0] - 0.35 * rad, d[:, 1] + 0.1 * rad) < rad * 0.62)] = black
    out = np.concatenate([grid[solid], col[solid][:, None]], 1).astype(np.uint8)
    mid = (grid[solid].min(0) + grid[solid].max(0) + 1) / 2
    return {"n": [int(v) for v in n], "mid": [float(v) for v in mid], "step": step,
            "pal": ["%02x%02x%02x" % tuple(int(v) for v in c) for c in cols],
            "count": int(solid.sum()), "data": base64.b64encode(out.tobytes()).decode()}


jobs = {
    "food": (S.build(S.BY_NO[1], 0), 0.5), "move": (S.build(S.BY_NO[2], 0), 0.5),
    "shop": (S.build(S.BY_NO[3], 0), 0.5), "home": (S.build(S.BY_NO[5], 0), 0.5),
    "turtle": (A.d04(0), 0.8), "whale": (B.b06(0), 0.8),
}
res = {k: voxels(*v) for k, v in jobs.items()}
(HERE / "voxels.js").write_text("const VOX=" + json.dumps(res) + ";\n", encoding="utf-8")
for k, v in res.items():
    print(k, v["n"], v["count"], v["pal"])
