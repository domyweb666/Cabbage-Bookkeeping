"""把喊價的 13 種魚放進 App 的素材（多米 2026-12-23）。

來源是 make_bid_fish.py 算好的 bid_fish/B01..B13.png：兩列、每列 24 格，格子大小照種類不同。
每種魚產生兩份：FishSheet-B01（整張轉身圖）和 Fish-B01（第 0 格，靜止圖）。

    python design/aquarium/export_bid_fish.py
"""
import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
SOURCE = HERE / "bid_fish"
XCASSETS = HERE.parents[1] / "ios" / "AIFinance" / "Resources" / "Assets.xcassets" / "Aquarium"
TURNS, ROWS = 24, 2
# 跟 make_bid_fish.py 的 CELL、WeeklyBidFish.pixelCell 一樣。
CELL = dict(zip([f"B{n:02d}" for n in range(1, 14)], (32, 48, 64) * 4 + (96,)))


def folder(name):
    """建好 imageset 資料夾，寫 Contents.json（跟現有的 FishSheet-* 同一個寫法），回傳圖檔要放的位置。"""
    path = XCASSETS / f"{name}.imageset"
    path.mkdir(exist_ok=True)
    contents = {
        "images": [
            {"filename": f"{name}.png", "idiom": "universal", "scale": "1x"},
            {"idiom": "universal", "scale": "2x"},
            {"idiom": "universal", "scale": "3x"},
        ],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": False},
    }
    text = json.dumps(contents, separators=(",", ":")) + "\n"
    (path / "Contents.json").write_bytes(text.encode("utf-8"))
    return path / f"{name}.png"


def main():
    for key, cell in CELL.items():
        source = SOURCE / f"{key}.png"
        with Image.open(source) as sheet:
            if sheet.mode != "RGBA" or sheet.size != (cell * TURNS, cell * ROWS):
                raise SystemExit(f"{key} 尺寸不對：{sheet.mode} {sheet.size}，應該是 {cell * TURNS}x{cell * ROWS}")
            still = sheet.crop((0, 0, cell, cell))
        if not np.array(still)[..., 3].any():
            raise SystemExit(f"{key} 第 0 格是空的")
        shutil.copyfile(source, folder(f"FishSheet-{key}"))
        still.save(folder(f"Fish-{key}"))
        print(key, cell)


if __name__ == "__main__":
    main()
