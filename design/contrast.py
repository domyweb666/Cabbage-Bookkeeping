"""算這個 app 自己加的顏色和套上去的組合，對比夠不夠。改了 Theme.swift 的色值就重跑：python design/contrast.py
設計系統本身的組合由 domy-design 的 npm test 管。一般字要 4.5，圖示和圖形要 3。"""


def luminance(color):
    parts = [((color >> shift) & 255) / 255 for shift in (16, 8, 0)]
    parts = [p / 12.92 if p <= 0.04045 else ((p + 0.055) / 1.055) ** 2.4 for p in parts]
    return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]


def contrast(a, b):
    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


PAIRS = [
    ("收入數字 / 卡片", 4.5, (0x24785C, 0xFFFFFF), (0x4CC29B, 0x1C1C1E)),
    ("收入數字 / 底色", 4.5, (0x24785C, 0xF5F5F7), (0x4CC29B, 0x000000)),
    ("停用按鈕的字 / 停用底", 4.5, (0x66666D, 0xE5E5EA), (0xA1A1A8, 0x2C2C2E)),
    ("平常範圍 / 卡片", 3, (0x8E8E93, 0xFFFFFF), (0x7C7C82, 0x1C1C1E)),
    ("圖示 / 吃喝色塊", 3, (0xFFFFFF, 0xA65F45), (0x1D1D1F, 0xDB9C84)),
    ("圖示 / 交通色塊", 3, (0xFFFFFF, 0x4B6C8F), (0x1D1D1F, 0x8FB0D4)),
    ("圖示 / 住家色塊", 3, (0xFFFFFF, 0x7A6A3A), (0x1D1D1F, 0xC2B078)),
    ("圖示 / 購物玩樂色塊", 3, (0xFFFFFF, 0x6F5F8F), (0x1D1D1F, 0xA99BD0)),
    ("圖示 / 其餘色塊", 3, (0xFFFFFF, 0x66666D), (0x1D1D1F, 0xA1A1A8)),
    ("圖示 / 收入色塊", 3, (0xFFFFFF, 0x24785C), (0x1D1D1F, 0x4CC29B)),
    ("吃喝色塊 / 卡片", 3, (0xA65F45, 0xFFFFFF), (0xDB9C84, 0x1C1C1E)),
    ("交通色塊 / 卡片", 3, (0x4B6C8F, 0xFFFFFF), (0x8FB0D4, 0x1C1C1E)),
    ("住家色塊 / 卡片", 3, (0x7A6A3A, 0xFFFFFF), (0xC2B078, 0x1C1C1E)),
    ("購物玩樂色塊 / 卡片", 3, (0x6F5F8F, 0xFFFFFF), (0xA99BD0, 0x1C1C1E)),
    ("其餘色塊 / 卡片", 3, (0x66666D, 0xFFFFFF), (0xA1A1A8, 0x1C1C1E)),
    # 常用分類頁：沒放進記一筆的格子是淡色底（Theme.tintSoft）壓大組色圖示，分組標題字（Theme.tintText）放在底色上。
    ("吃喝圖示 / 吃喝淡色塊", 3, (0xA65F45, 0xF6EAE5), (0xDB9C84, 0x3A2620)),
    ("交通圖示 / 交通淡色塊", 3, (0x4B6C8F, 0xE7EDF4), (0x8FB0D4, 0x1E2A38)),
    ("住家圖示 / 住家淡色塊", 3, (0x7A6A3A, 0xF0EDE2), (0xC2B078, 0x312B1A)),
    ("購物玩樂圖示 / 購物玩樂淡色塊", 3, (0x6F5F8F, 0xECE9F3), (0xA99BD0, 0x2A2539)),
    ("其餘圖示 / 其餘淡色塊", 3, (0x66666D, 0xEEEEF0), (0xA1A1A8, 0x2C2C2E)),
    ("收入圖示 / 收入淡色塊", 3, (0x24785C, 0xE3F1EB), (0x4CC29B, 0x163228)),
    ("吃喝組名 / 底色", 4.5, (0x9E5A41, 0xF5F5F7), (0xDB9C84, 0x000000)),
    ("交通組名 / 底色", 4.5, (0x4B6C8F, 0xF5F5F7), (0x8FB0D4, 0x000000)),
    ("住家組名 / 底色", 4.5, (0x7A6A3A, 0xF5F5F7), (0xC2B078, 0x000000)),
    ("購物玩樂組名 / 底色", 4.5, (0x6F5F8F, 0xF5F5F7), (0xA99BD0, 0x000000)),
    ("其餘組名 / 底色", 4.5, (0x66666D, 0xF5F5F7), (0xA1A1A8, 0x000000)),
    ("收入組名 / 底色", 4.5, (0x24785C, 0xF5F5F7), (0x4CC29B, 0x000000)),
    ("分類名 / 卡片", 4.5, (0x1D1D1F, 0xFFFFFF), (0xF5F5F7, 0x1C1C1E)),
    ("還能花 / 卡片", 4.5, (0x17616D, 0xFFFFFF), (0x9AD6DE, 0x1C1C1E)),
    ("「編輯」的字 / 底色", 4.5, (0x17616D, 0xF5F5F7), (0x7CC7D1, 0x000000)),
    # 主色（2026-12-24 從梅紫換成金幣黃）：黃只當底，字和線用深藍綠。
    ("深藍綠的字 / 卡片", 4.5, (0x17616D, 0xFFFFFF), (0x7CC7D1, 0x1C1C1E)),
    ("黃底按鈕上的字", 4.5, (0x2B2006, 0xF7BD2F), (0x2B2006, 0xF7BD2F)),
    ("淡黃底上的字", 4.5, (0x7A5600, 0xFDF0CC), (0xF3D27A, 0x3A2E10)),
    ("次要字 / 淡黃底", 4.5, (0x66666D, 0xFDF0CC), (0xA1A1A8, 0x3A2E10)),
    ("深藍綠外框 / 淡黃底", 3, (0x17616D, 0xFDF0CC), (0x7CC7D1, 0x3A2E10)),
    ("更新通知、支援對話按鈕的字 / 深藍綠底", 4.5, (0xFFFFFF, 0x17616D), (0x1D1D1F, 0x7CC7D1)),
    ("深藍綠進度線 / 還沒走到的那段", 3, (0x17616D, 0xE5E5EA), (0x7CC7D1, 0x2C2C2E)),
    ("深藍綠小魚 / 水", 3, (0x17616D, 0xB4DDE5), (0x7CC7D1, 0x1B414D)),
    ("次要字 / 底色", 4.5, (0x66666D, 0xF5F5F7), (0xA1A1A8, 0x000000)),
    ("錯誤字 / 底色", 4.5, (0xC4372C, 0xF5F5F7), (0xFF6B5E, 0x000000)),
    # 超出預算不變紅，轉淡橘（2026-12-20 手感「溫和的水位線」）：線是圖形，超出多少是字，都放在卡片上。
    ("超出的線 / 卡片", 3, (0xD9772B, 0xFFFFFF), (0xF2A65A, 0x1C1C1E)),
    ("超出多少 / 卡片", 4.5, (0xB5590F, 0xFFFFFF), (0xF2A65A, 0x1C1C1E)),
    # 水族館（2026-12-20）。魚和造景身上的顏色（Theme.Aqua）是圖案，不帶意思，不算在這裡。
    ("水面的線 / 水上面", 3, (0x3B8595, 0xEFF5F7), (0x7CC0CE, 0x26292C)),
    ("吃喝小魚 / 水", 3, (0xA65F45, 0xB4DDE5), (0xDB9C84, 0x1B414D)),
    ("交通小魚 / 水", 3, (0x4B6C8F, 0xB4DDE5), (0x8FB0D4, 0x1B414D)),
    ("住家小魚 / 水", 3, (0x7A6A3A, 0xB4DDE5), (0xC2B078, 0x1B414D)),
    ("購物玩樂小魚 / 水", 3, (0x6F5F8F, 0xB4DDE5), (0xA99BD0, 0x1B414D)),
    ("其餘小魚 / 水", 3, (0x66666D, 0xB4DDE5), (0xA1A1A8, 0x1B414D)),
    ("好擠、滿出來了 / 小標底", 4.5, (0x9C4A08, 0xFCEBDD), (0xF2A65A, 0x3D2A18)),
    ("深海大字 / 深海卡", 4.5, (0xFFFFFF, 0x13374A), (0xF5F5F7, 0x10303F)),
    ("深海小字 / 深海卡", 4.5, (0xB9D6E2, 0x13374A), (0xB9D6E2, 0x10303F)),
    ("深度進度條 / 深海卡", 3, (0x7FD1E6, 0x13374A), (0x7FD1E6, 0x10303F)),
    ("深度進度條 / 還沒走到的那段", 3, (0x7FD1E6, 0x2C5569), (0x7FD1E6, 0x2C5569)),
]

bad = 0
for name, need, light, dark in PAIRS:
    for mode, pair in (("淺", light), ("深", dark)):
        value = contrast(*pair)
        bad += value < need
        print(f"{'過' if value >= need else '不過'} {name} {mode} {value:.2f}（要 {need}）")
raise SystemExit(bad)
