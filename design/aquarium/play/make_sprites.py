"""把試玩版要用的像素圖拼成一張 sprites.png。每種魚一列（768x64：24 個方向 x 2 個擺尾）。"""
from pathlib import Path
from PIL import Image

HERE = Path(__file__).parent
ART = HERE.parents[2] / "ios/AIFinance/Resources/Assets.xcassets/Aquarium"
BIG = ["FishSheet-" + c for c in "D01 D02 D03 D04 D05 D06 D07 D08 D09 D10 D11 D12 F02 F03".split()]
BIG += ["VisitorSheet-" + c for c in ("puffer", "seahorse", "sunfish")]
SMALL = ["1", "2", "3", "6"]
DECOR = ["G01", "G02", "G03", "G04"]


def load(name):
    return Image.open(ART / f"{name}.imageset" / f"{name}.png").convert("RGBA")


out = Image.new("RGBA", (768, 64 * len(BIG) + 32 * len(SMALL) + 32))
y = 0
for name in BIG:
    out.paste(load(name), (0, y)); y += 64
for n in SMALL:
    out.paste(load(f"FishSheet-Small-{n}"), (0, y)); y += 32
for i, d in enumerate(DECOR):
    out.paste(load(f"Decor-{d}"), (i * 32, y))
out.save(HERE / "sprites.png", optimize=True)
print(out.size)
