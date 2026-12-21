"""把一條立體的魚從 24 個方向算成像素圖，讓牠在缸裡掉頭時真的轉一圈。

做法照 E:\\青蛙擺盪\\tools\\make_frog.py：魚用橢球拼，每個方向算一格，顏色只用色票裡那幾個。
輸出：design/aquarium/fish_proto.png（每格 32x32，一列一種魚）和放大 6 倍的 fish_proto_x6.png。

用法：python design/aquarium/make_fish.py

魚的座標：x = 往頭、y = 往上、z = 往魚的左側。單位是一顆像素。
這是規劃用的試作（2026-12-22），還沒接進 app。
"""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).parent
CELL = 32
TURNS = 24
SS = 5  # 每顆像素切 5x5 去算，投票決定顏色
LIGHT = np.array([-0.35, 0.8, -0.5])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
OUTLINE = (0x3B, 0x2A, 0x3F)


def ramp(hi, mid, lo):
    return [hi, mid, lo]


# 每種魚：零件 (中心, 半徑, 材質)，材質對到三階明暗。
def clown():
    mats = {
        "body": ramp((0xFF, 0xA2, 0x4A), (0xF0, 0x7A, 0x2C), (0xB8, 0x4F, 0x2A)),
        "band": ramp((0xFF, 0xFF, 0xFF), (0xE8, 0xEE, 0xF2), (0xB5, 0xC4, 0xD0)),
        "fin": ramp((0xFF, 0xB8, 0x5C), (0xE8, 0x86, 0x30), (0xA8, 0x4A, 0x28)),
        "eye": [(0x2E, 0x1E, 0x2B)],
    }
    parts = [
        ((0, 0, 0), (9.5, 6.2, 3.6), "body"),
        ((-10.5, 0, 0), (4.2, 5.2, 0.9), "fin"),      # 尾巴
        ((-7.0, 0, 0), (3.2, 2.6, 1.6), "body"),      # 尾柄
        ((-0.5, 6.2, 0), (4.6, 2.4, 0.8), "fin"),     # 背鰭
        ((-1.5, -5.6, 0), (2.8, 2.0, 0.8), "fin"),    # 腹鰭
        ((2.0, -1.6, 3.6), (2.4, 1.5, 1.6), "fin"),   # 胸鰭（左）
        ((2.0, -1.6, -3.6), (2.4, 1.5, 1.6), "fin"),  # 胸鰭（右）
        ((6.0, 1.4, 2.5), (1.5, 1.5, 1.2), "eye"),
        ((6.0, 1.4, -2.5), (1.5, 1.5, 1.2), "eye"),
    ]
    bands = [(-6.2, -4.6), (-1.2, 0.8), (3.6, 5.0)]  # 身上三條白帶（x 範圍）
    return parts, mats, bands


def tang():
    mats = {
        "body": ramp((0x5C, 0xB4, 0xFF), (0x2F, 0x7F, 0xE0), (0x24, 0x52, 0xA8)),
        "band": ramp((0x2E, 0x2A, 0x4A), (0x24, 0x20, 0x3C), (0x1A, 0x17, 0x2E)),
        "fin": ramp((0xFF, 0xE4, 0x5C), (0xF2, 0xC2, 0x2E), (0xB8, 0x86, 0x24)),
        "eye": [(0x1A, 0x17, 0x2E)],
    }
    parts = [
        ((0, 0, 0), (9.0, 7.0, 2.8), "body"),
        ((-10.5, 0, 0), (3.8, 5.0, 0.8), "fin"),
        ((-7.0, 0, 0), (3.0, 2.4, 1.3), "body"),
        ((-1.0, 6.6, 0), (6.0, 1.8, 0.7), "body"),
        ((-1.0, -6.4, 0), (5.0, 1.6, 0.7), "body"),
        ((2.0, -1.0, 2.8), (2.2, 1.4, 1.4), "fin"),
        ((2.0, -1.0, -2.8), (2.2, 1.4, 1.4), "fin"),
        ((5.8, 1.6, 2.0), (1.4, 1.4, 1.1), "eye"),
        ((5.8, 1.6, -2.0), (1.4, 1.4, 1.1), "eye"),
    ]
    bands = [(-5.0, 2.5)]  # 背上一片深色，下面用 y 再擋一次
    return parts, mats, bands


def puffer():
    mats = {
        "body": ramp((0xFF, 0xE8, 0x8A), (0xF0, 0xC8, 0x52), (0xB8, 0x8A, 0x3A)),
        "band": ramp((0xFF, 0xFF, 0xF4), (0xF4, 0xEE, 0xD8), (0xC8, 0xBC, 0xA0)),
        "fin": ramp((0xFF, 0xC8, 0x6A), (0xE8, 0x9C, 0x3A), (0xA8, 0x66, 0x2A)),
        "eye": [(0x2E, 0x1E, 0x2B)],
    }
    parts = [
        ((0, 0, 0), (8.0, 7.6, 7.0), "body"),
        ((-9.0, 0.5, 0), (2.8, 3.2, 0.8), "fin"),
        ((-6.5, 0.3, 0), (2.4, 2.0, 1.4), "body"),
        ((-2.0, 7.4, 0), (2.4, 1.6, 0.7), "fin"),
        ((1.0, -0.5, 7.0), (2.0, 1.6, 1.4), "fin"),
        ((1.0, -0.5, -7.0), (2.0, 1.6, 1.4), "fin"),
        ((5.0, 2.6, 4.6), (1.6, 1.6, 1.2), "eye"),
        ((5.0, 2.6, -4.6), (1.6, 1.6, 1.2), "eye"),
    ]
    return parts, mats, []


FISH = {"clown": clown, "tang": tang, "puffer": puffer}


def render(name, yaw):
    parts, mats, bands = FISH[name]()
    n = CELL * SS
    # 螢幕座標：sx 往右、sy 往上，視線沿 -sz（從 +sz 看向原點）。
    xs = (np.arange(n) + 0.5) / SS - CELL / 2
    sx, sy = np.meshgrid(xs, -xs)
    c, s = np.cos(yaw), np.sin(yaw)
    # 魚繞 y 轉 yaw：yaw=0 頭朝右（側面），90 度頭朝鏡頭（正面）。把視線轉回魚的座標。
    def to_fish(vx, vy, vz):
        return np.stack([c * vx - s * vz, vy, s * vx + c * vz], -1)

    origin = to_fish(sx, sy, np.full_like(sx, 60.0))
    direction = to_fish(0.0, 0.0, -1.0)
    best = np.full(sx.shape, np.inf)
    mat = np.full(sx.shape, -1)
    normal = np.zeros(sx.shape + (3,))
    hit_pos = np.zeros(sx.shape + (3,))
    names = list(mats)
    for centre, radius, material in parts:
        centre, radius = np.array(centre, float), np.array(radius, float)
        o = (origin - centre) / radius
        d = direction / radius
        a = (d * d).sum()
        b = 2 * (o * d).sum(-1)
        k = (o * o).sum(-1) - 1
        disc = b * b - 4 * a * k
        ok = disc > 0
        t = np.where(ok, (-b - np.sqrt(np.where(ok, disc, 0))) / (2 * a), np.inf)
        closer = t < best
        best = np.where(closer, t, best)
        mat = np.where(closer, names.index(material), mat)
        p = origin + direction * t[..., None]
        nrm = (p - centre) / radius ** 2
        nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-9)
        normal = np.where(closer[..., None], nrm, normal)
        hit_pos = np.where(closer[..., None], p, hit_pos)

    # 花紋：畫在身體上
    body = mat == names.index("body")
    band = names.index("band")
    if name == "clown":
        for lo, hi in bands:
            mat = np.where(body & (hit_pos[..., 0] > lo) & (hit_pos[..., 0] < hi), band, mat)
    elif name == "tang":
        lo, hi = bands[0]
        x, y = hit_pos[..., 0], hit_pos[..., 1]
        mark = body & (x > lo) & (x < hi) & (y > 1.2) & (y < 4.6 - 0.12 * (x + 1) ** 2)
        mat = np.where(mark, band, mat)
    elif name == "puffer":
        mat = np.where(body & (hit_pos[..., 1] < -1.5), band, mat)
        x, y, z = hit_pos[..., 0], hit_pos[..., 1], hit_pos[..., 2]
        dots = (np.sin(x * 1.5) * np.sin(y * 1.5 + 1) * np.cos(z * 1.5) > 0.55) & (y > 0)
        mat = np.where(body & dots, len(names), mat)  # 斑點用暗一階

    # 明暗三階：光在魚的座標裡跟著鏡頭走（光從螢幕左上打過來）
    light = to_fish(*LIGHT)
    lit = (normal * light).sum(-1)
    tone = np.where(lit > 0.45, 0, np.where(lit > -0.05, 1, 2))

    palette = [OUTLINE]
    index = {}
    for i, key in enumerate(names):
        for j, colour in enumerate(mats[key]):
            index[(i, j)] = len(palette)
            palette.append(colour)
    ids = np.zeros(sx.shape, int)  # 0 = 空的
    for i, key in enumerate(names):
        levels = len(mats[key])
        for j in range(levels):
            ids = np.where((mat == i) & (np.minimum(tone, levels - 1) == j), index[(i, j)] + 1, ids)
    ids = np.where(mat == len(names), index[(0, 2)] + 1, ids)

    # 每顆像素投票：一半以上有東西才算，顏色取最多的那個
    blocks = ids.reshape(CELL, SS, CELL, SS).transpose(0, 2, 1, 3).reshape(CELL, CELL, SS * SS)
    cell = np.zeros((CELL, CELL), int)
    for y in range(CELL):
        for x in range(CELL):
            votes = np.bincount(blocks[y, x], minlength=len(palette) + 1)
            if votes[0] <= SS * SS * 0.5:
                votes[0] = 0
                cell[y, x] = votes.argmax()
    # 外框：空格子旁邊有東西就描深色
    filled = cell > 0
    pad = np.pad(filled, 1)
    near = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
    img = np.zeros((CELL, CELL, 4), np.uint8)
    img[filled, :3] = np.array(palette)[cell[filled] - 1]
    img[filled, 3] = 255
    edge = near & ~filled
    img[edge, :3] = OUTLINE
    img[edge, 3] = 255
    return img


def main():
    sheet = np.zeros((CELL * len(FISH), CELL * TURNS, 4), np.uint8)
    for row, name in enumerate(FISH):
        for turn in range(TURNS):
            yaw = 2 * np.pi * turn / TURNS
            sheet[row * CELL:(row + 1) * CELL, turn * CELL:(turn + 1) * CELL] = render(name, yaw)
    image = Image.fromarray(sheet)
    image.save(OUT / "fish_proto.png")
    # 放大版只取 12 個方向，貼在水色底上方便看
    big = Image.new("RGBA", (CELL * 12 * 6, CELL * len(FISH) * 6), (0x2B, 0x6E, 0x8F, 255))
    half = Image.new("RGBA", (CELL * 12, CELL * len(FISH)))
    for turn in range(0, TURNS, 2):
        half.paste(image.crop((turn * CELL, 0, (turn + 1) * CELL, CELL * len(FISH))), (turn // 2 * CELL, 0))
    up = half.resize(big.size, Image.NEAREST)
    big.alpha_composite(up)
    big.save(OUT / "fish_proto_x6.png")
    print("ok", image.size)


if __name__ == "__main__":
    main()
