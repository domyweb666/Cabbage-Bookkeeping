"""算這個 app 自己加的顏色和套上去的組合，對比夠不夠。改了 Theme.swift 的色值就重跑：python design/contrast.py
設計系統本身的組合由 domy-design 的 npm test 管。一般字要 4.5，圖示和圖形要 3。"""


def luminance(color):
    parts = [((color >> shift) & 255) / 255 for shift in (16, 8, 0)]
    parts = [p / 12.92 if p <= 0.04045 else ((p + 0.055) / 1.055) ** 2.4 for p in parts]
    return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]


def contrast(a, b):
    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


# 每個名字是（淺, 深），跟 Theme.swift 同名的那一個一樣。Theme.swift 改了這裡要一起改。
BACKGROUND = (0xEAF2F3, 0x0C2A30)
CARD = (0xFFFFFF, 0x16404A)
HALL_SOFT = (0xE3EFF1, 0x225560)
DISABLED = (0xD5E6E8, 0x24505B)
ACCENT_FILL = (0xF7BD2F, 0xF7BD2F)
ON_ACCENT = (0x2B2006, 0x2B2006)
ACCENT = (0x17616D, 0x6FD3DF)
ACCENT_STRONG = (0x17616D, 0x9AD6DE)
ACCENT_SOFT = (0xFDF0CC, 0x225560)
ON_ACCENT_SOFT = (0x7A5600, 0xF2F7F7)
PRIMARY = (0x1D1D1F, 0xF5F5F7)
SECONDARY = (0x5A6166, 0xB4C7CA)
FAINT = (0x8E8E93, 0x7FA0A6)  # disabledText
SEPARATOR = (0xD3DFE1, 0x2B5A65)
HEAT_LOW = (0xA1A1A6, 0x4C747C)
DESTRUCTIVE = (0xC4372C, 0xFF8A7E)
INCOME = (0x24785C, 0x6ED8B4)
BAND = (0x8E8E93, 0x8FA8AD)
OVER = (0xD9772B, 0xF2A65A)
OVER_TEXT = (0xB5590F, 0xF2A65A)
CROWD_SOFT = (0xFCEBDD, 0x3D2A18)
CROWD_TEXT = (0x9C4A08, 0xF2A65A)
ON_TINT = (0xFFFFFF, 0x1D1D1F)
WATER = (0xB4DDE5, 0x0F3440)
AIR = (0xEFF5F7, 0x225560)
SURFACE_LINE = (0x3B8595, 0x7CC0CE)
DEEP_SEA = (0x13374A, 0x10303F)
SILHOUETTE = (0xA4B1B3, 0x879FA5)

# 分類：色塊、淡色塊、組名的字。
TINTS = {
    "吃喝": ((0xA65F45, 0xDB9C84), (0xF6EAE5, 0x3D5256), (0x9E5A41, 0xDB9C84)),
    "交通": ((0x4B6C8F, 0x8FB0D4), (0xE7EDF4, 0x2E5666), (0x4B6C8F, 0x8FB0D4)),
    "住家": ((0x7A6A3A, 0xC2B078), (0xF0EDE2, 0x385653), (0x7A6A3A, 0xC2B078)),
    "購物玩樂": ((0x6F5F8F, 0xA99BD0), (0xECE9F3, 0x335265), (0x6F5F8F, 0xA99BD0)),
    "其餘": ((0x66666D, 0xA1A1A8), (0xEEEEF0, 0x32535D), (0x66666D, 0xA1A1A8)),
    "收入": (INCOME, (0xE3F1EB, 0x23575A), INCOME),
}

# 材料圖示的圓底，值在 Assets 的 Museum-*.imageset（light.svg、dark.svg）。
MATERIALS = {
    "海藻": (0x3F7F54, 0x7CC08F),
    "礁石": (0x5B7796, 0x8FB0D4),
    "珊瑚": (0xC0586F, 0xEE9FAE),
    "貝殼": (0xA07B3C, 0xD6B478),
    "自選材料": (0x8B5A71, 0xD7A3BB),
}
EMPTY = 0.65  # Theme.Part.resourceEmpty、materialSectionFaded


def mixed(top, bottom, part):
    """top 用 part 的不透明度疊在 bottom 上。"""
    color = 0
    for shift in (16, 8, 0):
        color |= round(((top >> shift) & 255) * part + ((bottom >> shift) & 255) * (1 - part)) << shift
    return color


PAIRS = []


def pair(name, need, ink, paper):
    PAIRS.append((name, need, (ink[0], paper[0]), (ink[1], paper[1])))


# 帳本、視窗、今天卡、資源列、分頁列。
for paper_name, paper in (("卡片", CARD), ("底色", BACKGROUND), ("淡藍綠底", HALL_SOFT), ("停用底", DISABLED)):
    pair(f"主要的字 / {paper_name}", 4.5, PRIMARY, paper)
    pair(f"次要的字 / {paper_name}", 4.5, SECONDARY, paper)
    pair(f"連結、圖示 / {paper_name}", 4.5, ACCENT, paper)
for paper_name, paper in (("卡片", CARD), ("底色", BACKGROUND)):
    pair(f"跳出來的數字 / {paper_name}", 4.5, ACCENT_STRONG, paper)
    pair(f"錯誤字 / {paper_name}", 4.5, DESTRUCTIVE, paper)
    pair(f"收入數字 / {paper_name}", 4.5, INCOME, paper)
pair("虛線框 / 卡片", 3, FAINT, CARD)
pair("「招牌對了」的字 / 小標底", 4.5, INCOME, TINTS["收入"][1])
pair("招牌缸、加號上的字 / 深藍綠底", 4.5, CARD, ACCENT)
pair("月曆的字 / 花得最少那一階", 4.5, PRIMARY, HEAT_LOW)
pair("月曆的字 / 花得第二多那一階", 4.5, CARD, SECONDARY)
pair("平常範圍 / 卡片", 3, BAND, CARD)

# 主色（2026-12-24 從梅紫換成金幣黃）：黃只當底，字和線用深藍綠。
pair("黃底按鈕上的字", 4.5, ON_ACCENT, ACCENT_FILL)
pair("淡底上的字", 4.5, ON_ACCENT_SOFT, ACCENT_SOFT)
pair("次要字 / 淡底", 4.5, SECONDARY, ACCENT_SOFT)
pair("深藍綠外框 / 淡底", 3, ACCENT, ACCENT_SOFT)
pair("更新通知、支援對話按鈕的字 / 深藍綠底", 4.5, ON_TINT, ACCENT)
pair("進度線 / 還沒走到的那段", 3, ACCENT, SEPARATOR)
pair("夠了的進度線 / 還沒走到的那段", 3, INCOME, DISABLED)
# 超出預算不變紅，轉淡橘（2026-12-20 手感「溫和的水位線」）：線是圖形，超出多少是字，都放在卡片上。
pair("超出的線 / 卡片", 3, OVER, CARD)
pair("超出多少 / 卡片", 4.5, OVER_TEXT, CARD)

for tint_name, (tint, soft, text) in TINTS.items():
    pair(f"圖示 / {tint_name}色塊", 3, ON_TINT, tint)
    pair(f"{tint_name}色塊 / 卡片", 3, tint, CARD)
    pair(f"{tint_name}圖示 / {tint_name}淡色塊", 3, tint, soft)
    pair(f"{tint_name}組名 / 底色", 4.5, text, BACKGROUND)
    pair(f"{tint_name}小魚 / 水", 3, tint, WATER)

for material, color in MATERIALS.items():
    for paper_name, paper in (("卡片", CARD), ("底色", BACKGROUND), ("淡藍綠底", HALL_SOFT)):
        pair(f"材料 {material} / {paper_name}", 3, color, paper)

# 水族館。魚和造景身上的顏色（Theme.Aqua）是圖案，不帶意思，不算在這裡。
pair("深藍綠小魚 / 水", 3, ACCENT, WATER)
pair("水面的線 / 水上面", 3, SURFACE_LINE, AIR)
pair("好擠、滿出來了 / 小標底", 4.5, CROWD_TEXT, CROWD_SOFT)
pair("深海大字 / 深海卡", 4.5, (0xFFFFFF, 0xF5F5F7), DEEP_SEA)
pair("深海小字 / 深海卡", 4.5, (0xB9D6E2, 0xB9D6E2), DEEP_SEA)
pair("深度進度條 / 深海卡", 3, (0x7FD1E6, 0x7FD1E6), DEEP_SEA)
pair("深度進度條 / 還沒走到的那段", 3, (0x7FD1E6, 0x7FD1E6), (0x2C5569, 0x2C5569))

# 只看深色：淺色是故意淡的，旁邊都有字。
DARK_ONLY = [("還沒見過的剪影 / 停用底", 3, SILHOUETTE[1], DISABLED[1])]
for material, color in MATERIALS.items():
    DARK_ONLY.append((f"手上沒有的{material} / 卡片", 3, mixed(color[1], CARD[1], EMPTY), CARD[1]))

bad = 0
rows = [(name, need, mode, colors) for name, need, light, dark in PAIRS for mode, colors in (("淺", light), ("深", dark))]
rows += [(name, need, "深", (ink, paper)) for name, need, ink, paper in DARK_ONLY]
for name, need, mode, colors in rows:
    value = contrast(*colors)
    bad += value < need
    print(f"{'過' if value >= need else '不過'} {name} {mode} {value:.2f}（要 {need}）")
raise SystemExit(bad)
