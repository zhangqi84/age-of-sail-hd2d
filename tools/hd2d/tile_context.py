"""生成映射表审核用的上下文拼图与门位统计（hd2d-city.md 第 3 节，V2-A）。

单看一个图块常常判断不了它是门、窗还是屋顶（组 0 的门窗改正就是靠地图上下文定的，见
docs/validation/hd2d-v1c/）。本工具把原版城市地图的一块区域放大拼出来：

- 每格左上角第一行是图块号（黄），第二行是映射表类别缩写与高度（米，青；缩写见 SHORT），
  人物会站上的格右上角标 *；
- 有效门位（door_at）画红框（门位左上格起两格宽、两格高）；
- 原版图块图像来自内容构建产物（DEC-ORIGINAL-ASSETS 允许派生图入库）。

`--doors` 改为打印门位统计：每组全部地图里，出现在有效门位上一行、门位一行、脚下一行与门两侧的图块。
用法：
  python3 tools/hd2d/tile_context.py --data <内容目录> --map 027 --box 0,63,24,76 --out <png>
  python3 tools/hd2d/tile_context.py --data <内容目录> --tileset 1 --doors
"""

from __future__ import annotations

import argparse
import json
from collections import Counter
from pathlib import Path

from PIL import Image, ImageDraw

from draft_tileset import ROOT, TILE, atlas, load_maps, stand_cells, valid_doors
from tileset_sheet import font

SCALE = 4
# 类别缩写（ASCII，避免各平台缺中文字形）；图例写在验证记录里。
SHORT = {
    "water": "wa",
    "shore": "sh",
    "coast": "co",
    "ground": "gd",
    "paving": "pv",
    "grass": "gs",
    "door": "DO",
    "wall": "WL",
    "window": "WI",
    "roof": "RF",
    "arch": "AR",
    "sign": "SG",
    "sail": "SL",
    "tree": "TR",
    "hull": "HU",
    "quay": "QY",
}


def tag(
    draw: ImageDraw.ImageDraw, at: tuple[int, int], text: str, color: str, face
) -> None:
    """深色底上的小字，叠在像素图上也看得清。"""
    left, top, right, bottom = draw.textbbox(at, text, font=face)
    draw.rectangle((left - 1, top - 1, right + 1, bottom + 1), fill="#000000")
    draw.text(at, text, fill=color, font=face)


def table_rows(tileset: int) -> dict[int, dict]:
    path = ROOT / f"content/hd2d/tileset_{tileset}.json"
    if not path.is_file():
        return {}
    table = json.loads(path.read_text(encoding="utf-8"))
    return {item["id"]: item for item in table["tiles"]}


def crop(data: Path, map_id: str, box: tuple[int, int, int, int]) -> Image.Image:
    city = json.loads((data / f"maps/city/{map_id}.json").read_text(encoding="utf-8"))
    tileset = city["tileset_id"]
    image = atlas(data, tileset)
    columns = image.width // TILE
    rows = table_rows(tileset)
    stand = stand_cells(city)
    x0, y0, x1, y1 = box
    size = TILE * SCALE
    sheet = Image.new("RGB", ((x1 - x0) * size, (y1 - y0) * size), "#000000")
    draw = ImageDraw.Draw(sheet)
    small = font(12)
    for y in range(y0, y1):
        for x in range(x0, x1):
            tile = city["tiles"][y * city["width"] + x]
            source = image.crop(
                (
                    (tile % columns) * TILE,
                    (tile // columns) * TILE,
                    (tile % columns + 1) * TILE,
                    (tile // columns + 1) * TILE,
                )
            ).resize((size, size), Image.NEAREST)
            left, top = (x - x0) * size, (y - y0) * size
            sheet.paste(source, (left, top))
            tag(draw, (left + 2, top + 1), str(tile), "#ffff00", small)
            row = rows.get(tile)
            if row:
                height = row["height"] if row["part"] == "box" else 0
                text = SHORT.get(row["category"], "?") + (
                    f"{height:g}" if height else ""
                )
                tag(draw, (left + 2, top + 16), text, "#00ffff", small)
            if (x, y) in stand:
                tag(draw, (left + size - 10, top + 1), "*", "#ffffff", small)
    for x, y in valid_doors(city):
        if x0 <= x < x1 and y0 <= y < y1:
            left, top = (x - x0) * size, (y - y0) * size
            draw.rectangle(
                (left, top, left + 2 * size - 1, top + 2 * size - 1),
                outline="#ff3030",
                width=2,
            )
    return sheet


def door_report(data: Path, tileset: int) -> dict[str, list[tuple[int, int]]]:
    places: dict[str, Counter] = {
        key: Counter() for key in ("up", "row", "feet", "beside")
    }
    for city in load_maps(data, tileset):
        width, tiles = city["width"], city["tiles"]
        for x, y in valid_doors(city):
            for column in (x, x + 1):
                if y > 0:
                    places["up"][tiles[(y - 1) * width + column]] += 1
                places["row"][tiles[y * width + column]] += 1
                places["feet"][tiles[(y + 1) * width + column]] += 1
            for column in (x - 1, x + 2):
                if 0 <= column < width:
                    places["beside"][tiles[y * width + column]] += 1
    return {key: counter.most_common(12) for key, counter in places.items()}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, type=Path)
    parser.add_argument("--map")
    parser.add_argument("--box", help="x0,y0,x1,y1（格，含左上不含右下）")
    parser.add_argument("--out", type=Path)
    parser.add_argument("--tileset", type=int)
    parser.add_argument("--doors", action="store_true")
    args = parser.parse_args()
    if args.doors:
        if args.tileset is None:
            parser.error("--doors 需要 --tileset")
        print(json.dumps(door_report(args.data, args.tileset), ensure_ascii=False))
        return 0
    if not (args.map and args.box and args.out):
        parser.error("需要 --map、--box 与 --out")
    x0, y0, x1, y1 = (int(value) for value in args.box.split(","))
    sheet = crop(args.data, args.map, (x0, y0, x1, y1))
    sheet.save(args.out)
    print(f"TILE_CONTEXT {args.out} size={sheet.size}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
