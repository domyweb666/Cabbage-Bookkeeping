"""畫兩張水族館地圖的像素示意底圖（給 Design 畫布用，文字和按鈕在畫布上另外疊）。

A：往下潛的一張海（側面看）。B：俯視海灣。
一顆像素在手機上放大 2 倍：底圖 195x422，輸出時放大成 390x844。
魚用 make_fish.py 算出來的 fish_proto.png。

用法：python design/aquarium/make_map_mock.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).parent
W, H = 195, 422
INK = (0x2A, 0x24, 0x3A)
FISH = Image.open(OUT / "fish_proto.png").convert("RGBA")
ROW = {"clown": 0, "tang": 1, "puffer": 2}


def fish(kind, turn):
    cell = FISH.crop((turn * 32, ROW[kind] * 32, turn * 32 + 32, ROW[kind] * 32 + 32))
    return cell.crop(cell.getbbox())


def paste(img, sprite, x, y):
    img.alpha_composite(sprite, (int(x), int(y)))


def bands(draw, x0, x1, stops):
    """由上到下一段一段的顏色，兩段中間夾兩列棋盤格當過渡。stops: [(y, colour)]"""
    for i, (y, colour) in enumerate(stops):
        y_end = stops[i + 1][0] if i + 1 < len(stops) else H
        draw.rectangle((x0, y, x1, y_end), fill=colour)
        if i > 0:
            prev = stops[i - 1][1]
            for yy in (y, y + 1):
                for xx in range(x0, x1 + 1):
                    if (xx + yy) % 2 == 0:
                        draw.point((xx, yy), fill=prev)


def blob(draw, cx, cy, rx, ry, fill, outline=INK):
    draw.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=fill, outline=outline)


def weed(draw, x, y, h, colour=(0x3F, 0x9E, 0x6A), dark=(0x2A, 0x6E, 0x55)):
    for i in range(h):
        dx = (0, 1, 1, 0, -1, -1)[i % 6]
        draw.point((x + dx, y - i), fill=colour)
        draw.point((x + dx + 1, y - i), fill=dark)


def coral(draw, x, y, colour=(0xF2, 0x7C, 0x8E), dark=(0xB8, 0x4C, 0x6A)):
    for dx, h in ((0, 9), (3, 12), (6, 8), (-3, 6)):
        draw.rectangle((x + dx, y - h, x + dx + 1, y), fill=colour)
        draw.point((x + dx + 1, y - h), fill=dark)
        draw.point((x + dx - 1, y - h + 3), fill=colour)
    draw.line((x - 4, y + 1, x + 8, y + 1), fill=dark)


def tank(img, draw, x, y, w, h, fishes, crowded=False, locked=False):
    """一座玻璃缸：木框、玻璃、水、沙底、水草，裡面的魚。"""
    wood, wood_d = (0xB9, 0x7A, 0x4A), (0x7E, 0x4E, 0x38)
    water = (0x7C, 0xD3, 0xDE) if not locked else (0x8A, 0x9C, 0xA8)
    water_d = (0x52, 0xB4, 0xCC) if not locked else (0x70, 0x84, 0x92)
    draw.rectangle((x, y, x + w, y + h), fill=wood, outline=INK)
    draw.rectangle((x + 1, y + h - 3, x + w - 1, y + h - 1), fill=wood_d)
    draw.rectangle((x + 3, y + 3, x + w - 3, y + h - 5), fill=water, outline=INK)
    draw.rectangle((x + 4, y + h // 2, x + w - 4, y + h - 6), fill=water_d)
    for xx in range(x + 4, x + w - 3):  # 兩層水中間的過渡
        if xx % 2 == 0:
            draw.point((xx, y + h // 2), fill=water)
    sand = (0xF1, 0xDC, 0xA6) if not locked else (0xB8, 0xB4, 0xA8)
    draw.rectangle((x + 4, y + h - 10, x + w - 4, y + h - 6), fill=sand)
    for xx in range(x + 6, x + w - 5, 5):
        draw.point((xx, y + h - 9), fill=(0xD4, 0xB7, 0x7A))
    line = (0xF0, 0x8A, 0x3C) if crowded else (0xFF, 0xFF, 0xFF)
    draw.line((x + 4, y + 6, x + w - 4, y + 6), fill=line)
    if crowded:
        draw.line((x + 4, y + 7, x + w - 4, y + 7), fill=line)
    draw.line((x + 5, y + 9, x + 5, y + 16), fill=(0xFF, 0xFF, 0xFF))  # 玻璃反光
    if locked:
        return
    weed(draw, x + 9, y + h - 10, 14)
    weed(draw, x + w - 12, y + h - 10, 10)
    for kind, turn, fx, fy in fishes:
        paste(img, fish(kind, turn), x + fx, y + fy)


def scene_a():
    img = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    d = ImageDraw.Draw(img)
    # 天空
    d.rectangle((0, 0, W, 44), fill=(0xBF, 0xE8, 0xF4))
    d.rectangle((0, 30, W, 44), fill=(0xD9, 0xF2, 0xF6))
    blob(d, 30, 16, 9, 9, (0xFF, 0xE9, 0x8A), outline=(0xF2, 0xC2, 0x4E))
    for cx, cy in ((70, 12), (150, 22)):
        d.rectangle((cx, cy, cx + 18, cy + 4), fill=(0xFF, 0xFF, 0xFF))
        d.rectangle((cx + 4, cy - 3, cx + 13, cy), fill=(0xFF, 0xFF, 0xFF))
    # 海水，越往下越暗
    bands(d, 0, W, [(44, (0x6C, 0xCB, 0xDC)), (92, (0x4A, 0xAE, 0xCF)), (168, (0x33, 0x8D, 0xBE)),
                    (232, (0x27, 0x6A, 0xA3)), (300, (0x1E, 0x49, 0x80)), (346, (0x17, 0x2F, 0x5C)),
                    (386, (0x10, 0x1C, 0x3A))])
    for xx in range(0, W, 12):  # 海面的浪
        d.line((xx, 44, xx + 6, 44), fill=(0xFF, 0xFF, 0xFF))
        d.line((xx + 6, 45, xx + 11, 45), fill=(0xFF, 0xFF, 0xFF))
    # 燈塔（圖鑑）站在右邊一塊岩石上
    d.polygon([(150, 46), (158, 34), (186, 34), (194, 46)], fill=(0x8A, 0x82, 0x92), outline=INK)
    d.rectangle((166, 10, 178, 34), fill=(0xFF, 0xFF, 0xFF), outline=INK)
    d.rectangle((167, 16, 177, 20), fill=(0xE2, 0x5C, 0x5C))
    d.rectangle((167, 26, 177, 30), fill=(0xE2, 0x5C, 0x5C))
    d.rectangle((164, 4, 180, 10), fill=(0xFF, 0xE9, 0x8A), outline=INK)
    d.polygon([(163, 4), (172, -2), (181, 4)], fill=(0xE2, 0x5C, 0x5C), outline=INK)
    # 小船（造景店）
    d.polygon([(40, 40), (74, 40), (68, 48), (46, 48)], fill=(0xB9, 0x7A, 0x4A), outline=INK)
    d.line((56, 20, 56, 40), fill=INK)
    d.polygon([(57, 21), (72, 36), (57, 36)], fill=(0xFF, 0xF4, 0xDC), outline=INK)
    # 淺海：兩層沙台，四座日常缸
    d.polygon([(0, 124), (92, 124), (98, 130), (98, 136), (0, 136)], fill=(0xF1, 0xDC, 0xA6), outline=INK)
    d.polygon([(100, 140), (W, 140), (W, 152), (106, 152), (100, 146)], fill=(0xF1, 0xDC, 0xA6), outline=INK)
    d.polygon([(0, 206), (88, 206), (94, 212), (94, 218), (0, 218)], fill=(0xE4, 0xC9, 0x8C), outline=INK)
    d.polygon([(98, 218), (W, 218), (W, 230), (104, 230), (98, 224)], fill=(0xE4, 0xC9, 0x8C), outline=INK)
    tank(img, d, 8, 68, 80, 56, [("clown", 0, 14, 14), ("clown", 12, 44, 26), ("tang", 0, 30, 12),
                                 ("clown", 3, 20, 30), ("tang", 12, 50, 10), ("clown", 0, 8, 24)], crowded=True)
    tank(img, d, 108, 84, 80, 56, [("tang", 0, 16, 14), ("clown", 12, 44, 24)])
    tank(img, d, 6, 150, 80, 56, [("clown", 0, 20, 16), ("tang", 12, 46, 22), ("clown", 21, 34, 30)])
    tank(img, d, 106, 162, 80, 56, [], locked=True)
    coral(d, 96, 122)
    coral(d, 190, 138, (0xF7, 0xA8, 0x4A), (0xC2, 0x6E, 0x2E))
    coral(d, 92, 204, (0xB5, 0x8A, 0xE8), (0x7E, 0x5A, 0xB8))
    weed(d, 100, 216, 16)
    # 訪客：一條河豚游在海面下
    paste(img, fish("puffer", 12), 112, 52)
    for bx, by in ((108, 54), (105, 50), (109, 47)):
        d.rectangle((bx, by, bx + 1, by + 1), outline=(0xFF, 0xFF, 0xFF))
    # 岩石區：固定缸是一個岩洞，裡面長海葵
    rock, rock_d = (0x6E, 0x6A, 0x86), (0x4E, 0x4A, 0x68)
    d.polygon([(0, 246), (20, 238), (60, 242), (110, 236), (160, 242), (W, 238), (W, 306), (0, 306)],
              fill=rock, outline=INK)
    for rx, ry in ((14, 256), (48, 290), (120, 296), (170, 254), (182, 288)):
        d.line((rx, ry, rx + 6, ry), fill=rock_d)
        d.line((rx + 2, ry + 1, rx + 8, ry + 1), fill=rock_d)
    d.rounded_rectangle((28, 252, 166, 298), 8, fill=(0x1E, 0x49, 0x80), outline=INK)
    d.rectangle((30, 290, 164, 296), fill=(0x4E, 0x4A, 0x68))
    for ax, colour in ((48, (0xF2, 0x7C, 0x8E)), (76, (0xFF, 0xB8, 0x5C)), (104, (0xB5, 0x8A, 0xE8)), (132, (0xF2, 0x7C, 0x8E))):
        d.rectangle((ax - 3, 282, ax + 3, 290), fill=colour, outline=INK)
        for t in (-5, -2, 1, 4):
            d.line((ax + t, 276, ax + t, 282), fill=colour)
    paste(img, fish("clown", 0), 58, 262)
    paste(img, fish("clown", 12), 112, 266)
    # 深海：存到 25% 的那一段是亮的，再下面還是黑的
    d.line((0, 330, W, 330), fill=(0x4A, 0x7C, 0xC0))
    for xx in range(0, W, 4):
        d.point((xx, 372), fill=(0x33, 0x4E, 0x86))
        d.point((xx, 406), fill=(0x22, 0x33, 0x5C))
    # 燈籠魚：一顆會亮的燈
    for r, colour in ((13, (0x22, 0x44, 0x7A)), (9, (0x2E, 0x5E, 0x96)), (5, (0x5C, 0x9A, 0xC8))):
        blob(d, 62, 344, r, r, colour, outline=None)
    blob(d, 62, 344, 2, 2, (0xFF, 0xF2, 0xA0), outline=None)
    d.line((62, 346, 66, 352), fill=(0x8A, 0xA8, 0xD0))
    blob(d, 74, 356, 9, 6, (0x3E, 0x52, 0x8C))
    d.polygon([(83, 356), (90, 351), (90, 361)], fill=(0x3E, 0x52, 0x8C), outline=INK)
    d.point((70, 354), fill=(0xFF, 0xFF, 0xFF))
    # 還沒到的深度：只看得到影子
    blob(d, 132, 386, 14, 6, (0x18, 0x26, 0x48), outline=(0x24, 0x36, 0x60))
    d.polygon([(146, 386), (156, 380), (156, 392)], fill=(0x18, 0x26, 0x48), outline=(0x24, 0x36, 0x60))
    d.rectangle((0, 416, W, H), fill=(0x0A, 0x10, 0x24))
    return img


def top_fish(draw, x, y, colour, flip=False):
    """從上往下看的魚：只剩一個小橢圓加尾巴。"""
    draw.rectangle((x, y, x + 5, y + 2), fill=colour, outline=None)
    draw.point((x + 6, y + 1) if not flip else (x - 1, y + 1), fill=colour)
    tail = x - 2 if not flip else x + 6
    draw.line((tail, y, tail, y + 2), fill=colour)
    draw.point((x + 4 if not flip else x + 1, y), fill=INK)


def lagoon(draw, cx, cy, rx, ry, fishes, crowded=False, locked=False):
    stone = (0xA9, 0xA2, 0xB4)
    draw.ellipse((cx - rx - 4, cy - ry - 4, cx + rx + 4, cy + ry + 4), fill=stone, outline=INK)
    for a in range(0, 360, 30):
        px = cx + int((rx + 2) * np.cos(np.radians(a)))
        py = cy + int((ry + 2) * np.sin(np.radians(a)))
        draw.point((px, py), fill=(0x7A, 0x74, 0x8C))
    water = (0x8A, 0x9C, 0xA8) if locked else (0x7C, 0xD3, 0xDE)
    draw.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=water,
                 outline=(0xF0, 0x8A, 0x3C) if crowded else INK)
    if crowded:
        draw.ellipse((cx - rx + 1, cy - ry + 1, cx + rx - 1, cy + ry - 1), outline=(0xF0, 0x8A, 0x3C))
    if locked:
        return
    draw.ellipse((cx - rx + 6, cy - ry + 6, cx + rx - 6, cy + ry - 4), fill=(0x52, 0xB4, 0xCC))
    blob(draw, cx - rx + 10, cy + ry - 9, 3, 3, (0x3F, 0x9E, 0x6A), outline=(0x2A, 0x6E, 0x55))
    for fx, fy, colour, flip in fishes:
        top_fish(draw, cx + fx, cy + fy, colour, flip)


def scene_b():
    img = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    d = ImageDraw.Draw(img)
    grass, grass_d = (0x8F, 0xCB, 0x6A), (0x6C, 0xA8, 0x55)
    sand, sand_d = (0xF1, 0xDC, 0xA6), (0xD4, 0xB7, 0x7A)
    d.rectangle((0, 0, W, H), fill=grass)
    for i in range(160):  # 草地上的小點
        gx, gy = (i * 53) % W, (i * 97) % H
        d.point((gx, gy), fill=grass_d)
        d.point((gx + 1, gy), fill=grass_d)
    # 海灣：先沙灘，再海水
    bay = [(24, 60), (80, 40), (150, 46), (182, 90), (176, 170), (188, 250), (170, 330), (150, 400), (130, 422),
           (60, 422), (40, 390), (16, 320), (22, 240), (8, 160)]
    d.polygon([(x + (-8 if x < 97 else 8), y - 8) for x, y in bay], fill=sand, outline=INK)
    for i in range(60):
        sx, sy = 10 + (i * 37) % 176, 40 + (i * 71) % 370
        if img.getpixel((sx, sy))[:3] == sand:
            d.point((sx, sy), fill=sand_d)
    d.polygon(bay, fill=(0x4A, 0xAE, 0xCF), outline=(0xFF, 0xFF, 0xFF))
    inner = [(40, 78), (84, 60), (142, 64), (166, 98), (160, 170), (172, 250), (156, 320), (138, 392),
             (72, 404), (54, 380), (32, 316), (38, 240), (26, 164)]
    d.polygon(inner, fill=(0x33, 0x8D, 0xBE))
    for i in range(40):  # 水面的波紋
        wx, wy = 34 + (i * 43) % 128, 70 + (i * 89) % 320
        if img.getpixel((wx, wy))[:3] == (0x33, 0x8D, 0xBE):
            d.line((wx, wy, wx + 4, wy), fill=(0x5C, 0xB4, 0xDA))
    # 最下面是深海溝：一圈比一圈暗
    for r, colour in ((34, (0x27, 0x6A, 0xA3)), (26, (0x1E, 0x49, 0x80)), (18, (0x17, 0x2F, 0x5C)), (10, (0x10, 0x1C, 0x3A))):
        d.ellipse((100 - r, 366 - int(r * 0.7), 100 + r, 366 + int(r * 0.7)), fill=colour)
    blob(d, 92, 362, 2, 2, (0xFF, 0xF2, 0xA0), outline=None)
    # 四個潟湖（日常缸）
    orange, blue = (0xF0, 0x7A, 0x2C), (0x2F, 0x5F, 0xD0)
    lagoon(d, 66, 108, 26, 20, [(-14, -6, orange, False), (2, -10, blue, True), (-4, 2, orange, True),
                                (8, 6, orange, False), (-16, 6, blue, False), (10, -4, orange, True)], crowded=True)
    lagoon(d, 132, 150, 24, 18, [(-10, -4, blue, False), (4, 4, orange, True)])
    lagoon(d, 62, 196, 24, 18, [(-12, -2, orange, False), (2, -8, blue, True), (4, 6, orange, False)])
    lagoon(d, 134, 240, 22, 16, [], locked=True)
    # 岩石潮池（固定缸）
    d.polygon([(46, 272), (70, 262), (104, 266), (116, 284), (106, 306), (70, 312), (44, 298)],
              fill=(0x6E, 0x6A, 0x86), outline=INK)
    d.ellipse((58, 274, 104, 302), fill=(0x1E, 0x49, 0x80), outline=INK)
    for ax, ay, colour in ((68, 284, (0xF2, 0x7C, 0x8E)), (82, 292, (0xFF, 0xB8, 0x5C)), (94, 282, (0xB5, 0x8A, 0xE8))):
        blob(d, ax, ay, 3, 3, colour)
    # 燈塔（圖鑑）在右上岬角，從上面看是一個圓
    blob(d, 164, 34, 14, 12, (0x8A, 0x82, 0x92))
    blob(d, 164, 32, 8, 8, (0xFF, 0xFF, 0xFF))
    blob(d, 164, 32, 4, 4, (0xE2, 0x5C, 0x5C))
    d.polygon([(164, 32), (120, 18), (124, 30)], fill=(0xFF, 0xF2, 0xA0))
    # 碼頭和小船（造景店）
    d.rectangle((4, 96, 34, 102), fill=(0xB9, 0x7A, 0x4A), outline=INK)
    for px in (10, 18, 26):
        d.line((px, 97, px, 101), fill=(0x7E, 0x4E, 0x38))
    d.polygon([(30, 106), (40, 104), (50, 110), (40, 116), (30, 114)], fill=(0xFF, 0xF4, 0xDC), outline=INK)
    # 幾棵樹
    for tx, ty in ((14, 24), (40, 14), (100, 14), (186, 130), (8, 220), (186, 300), (10, 360), (182, 396)):
        blob(d, tx, ty, 7, 7, (0x4F, 0x9A, 0x58))
        blob(d, tx - 2, ty - 2, 3, 3, (0x74, 0xBF, 0x6A), outline=None)
    # 訪客：海灣中間一條大一點的魚
    blob(d, 110, 204, 6, 4, (0xF0, 0xC8, 0x52))
    d.polygon([(116, 204), (121, 200), (121, 208)], fill=(0xE8, 0x9C, 0x3A), outline=INK)
    return img


def main():
    for name, scene in (("map_a", scene_a), ("map_b", scene_b)):
        scene().resize((W * 2, H * 2), Image.NEAREST).convert("RGB").save(OUT / f"{name}.png")
    # 缸內頁也給一張：一座缸的側面
    img = Image.new("RGBA", (W, 300), (0x4A, 0xAE, 0xCF, 255))
    d = ImageDraw.Draw(img)
    bands(d, 0, W, [(0, (0x8A, 0xDC, 0xE6)), (70, (0x6C, 0xCB, 0xDC)), (150, (0x4A, 0xAE, 0xCF)), (230, (0x33, 0x8D, 0xBE))])
    d.rectangle((0, 262, W, 300), fill=(0xF1, 0xDC, 0xA6))
    d.line((0, 262, W, 262), fill=INK)
    for xx in range(4, W, 9):
        d.point((xx, 268 + (xx * 7) % 24), fill=(0xD4, 0xB7, 0x7A))
    d.line((0, 14, W, 14), fill=(0xF0, 0x8A, 0x3C))
    d.line((0, 15, W, 15), fill=(0xF0, 0x8A, 0x3C))
    for wx, wh in ((14, 46), (22, 30), (170, 54), (180, 34)):
        weed(d, wx, 262, wh)
    coral(d, 60, 262)
    coral(d, 128, 262, (0xB5, 0x8A, 0xE8), (0x7E, 0x5A, 0xB8))
    d.polygon([(84, 262), (92, 240), (112, 236), (124, 262)], fill=(0x8A, 0x82, 0x92), outline=INK)
    big = [("clown", 0, 20, 40), ("tang", 12, 110, 60), ("clown", 12, 130, 120), ("clown", 3, 60, 150),
           ("tang", 0, 30, 100), ("clown", 21, 90, 200), ("tang", 9, 150, 180), ("clown", 0, 100, 30),
           ("puffer", 12, 40, 200), ("clown", 15, 150, 30)]
    for kind, turn, fx, fy in big:
        sprite = fish(kind, turn)
        sprite = sprite.resize((sprite.width * 2 // 1, sprite.height * 2 // 1), Image.NEAREST) if kind != "puffer" else sprite.resize((sprite.width * 2, sprite.height * 2), Image.NEAREST)
        paste(img, sprite, fx, fy)
    img.resize((W * 2, 600), Image.NEAREST).convert("RGB").save(OUT / "tank_inside.png")
    print("ok")


if __name__ == "__main__":
    main()
