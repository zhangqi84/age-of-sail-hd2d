"""按原版图块像素生成岸边图块的水面掩码，写进映射表（hd2d-city.md 9.13.3）。

原版的池岸、海岸是画在岸边图块像素里的曲线：一块 shore 图块里有一角是水，一块 water 图块里有一条沙边。
HD-2D 的港内水面原来按格出方块，池边成了锯齿台阶。本工具把每块图块切成 4×4 小块（每块 4×4 像素），
蓝色像素不少于 3 个且陆地像素少于 8 个的小块算水，写成映射表行的 water_mask 字段：
四行，每行四个字符，# 为水、. 为陆地，行间用 | 隔开，从北到南、从西到东。

只写这几类图块：
- shore、coast 类别里含水的小块的图块；
- water 类别里含陆地小块、有不少于 16 个沙土或草地像素、且在某张地图上四邻有 shore、coast、grass 格的图块
  （排除港内船体的零件：褐、灰、白像素，四邻多是水与船）。
water 图块有陆地小块时同时写 material（取 shore 类别的地面材质），露出来的那一角铺沙土而不是水的占位色。

用法：
  python3 tools/hd2d/water_masks.py --data <内容目录> [--tileset 0] [--shore-only] [--check]
组 1–6 用 --shore-only，只重建岸格，保留码头与水格的现有配置。
--check 只核对映射表里的掩码与按像素算的一致，不写文件。
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path

from draft_tileset import ROOT, TILE, atlas, load_maps

BLOCKS = 4
LAND_CATEGORIES = {"shore", "coast", "grass"}


def _blue(pixel: tuple[int, int, int]) -> bool:
    red, green, blue = pixel
    return blue > red + 40 and blue >= green


def _land(pixel: tuple[int, int, int]) -> bool:
    return not _blue(pixel) and sum(pixel) > 60


def _soil(pixel: tuple[int, int, int]) -> bool:
    """沙土或草地的像素（船体零件是褐、灰、白，不算）。"""
    red, green, blue = pixel
    sand = red > 180 and green > 140 and blue < 120
    grass = green > 90 and red < 40 and blue < 120
    return sand or grass


def _has_soil(image, tile: int) -> bool:
    columns = image.width // TILE
    left, top = (tile % columns) * TILE, (tile // columns) * TILE
    pixels = [
        image.getpixel((left + x, top + y)) for y in range(TILE) for x in range(TILE)
    ]
    return sum(map(_soil, pixels)) >= 16


def mask(image, tile: int) -> str:
    columns = image.width // TILE
    left, top = (tile % columns) * TILE, (tile // columns) * TILE
    side = TILE // BLOCKS
    rows = []
    for by in range(BLOCKS):
        row = ""
        for bx in range(BLOCKS):
            pixels = [
                image.getpixel((left + bx * side + x, top + by * side + y))
                for y in range(side)
                for x in range(side)
            ]
            wet = sum(map(_blue, pixels)) >= 3 and sum(map(_land, pixels)) < 8
            row += "#" if wet else "."
        rows.append(row)
    return "|".join(rows)


def _beside_land(maps: list[dict], categories: dict[int, str]) -> set[int]:
    found = set()
    for city in maps:
        width, height, tiles = city["width"], city["height"], city["tiles"]
        for index, tile in enumerate(tiles):
            if categories.get(tile) != "water" or tile in found:
                continue
            x, y = index % width, index // width
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if 0 <= x + dx < width and 0 <= y + dy < height:
                    if (
                        categories.get(tiles[(y + dy) * width + x + dx])
                        in LAND_CATEGORIES
                    ):
                        found.add(tile)
                        break
    return found


def masks(data: Path, tileset: int, table: dict) -> dict[int, str]:
    image = atlas(data, tileset)
    categories = {row["id"]: row.get("category", "") for row in table["tiles"]}
    beside = _beside_land(load_maps(data, tileset), categories)
    result = {}
    for tile, category in categories.items():
        if tile >= (image.width // TILE) * (image.height // TILE):
            continue
        text = mask(image, tile)
        wet = text.count("#")
        if category in ("shore", "coast") and wet > 0:
            result[tile] = text
        elif (
            category == "water"
            and wet < BLOCKS * BLOCKS
            and tile in beside
            and _has_soil(image, tile)
        ):
            result[tile] = text
    return result


def apply(
    path: Path, found: dict[int, str], material: str, shore_only: bool = False
) -> str:
    lines = path.read_text(encoding="utf-8").split("\n")
    # 本工具写的尾巴：water_mask，或它连同前面一起写的 material。
    pattern = re.compile(
        r'^(\s*\{"id": (\d+),.*?)'
        r'(, "material": "[^"]*", "water_mask": "[^"]*"|, "water_mask": "[^"]*")?\}(,?)$'
    )
    for number, line in enumerate(lines):
        match = pattern.match(line)
        if not match:
            continue
        tile = int(match.group(2))
        body = match.group(1)
        row = json.loads(body + "}")
        if shore_only and row.get("category") != "shore":
            continue
        if tile in found:
            if row.get("category") == "water" and "material" not in row and material:
                body += f', "material": "{material}"'
            body += f', "water_mask": "{found[tile]}"'
        lines[number] = body + "}" + match.group(4)
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, type=Path)
    parser.add_argument("--tileset", type=int, action="append")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--shore-only", action="store_true")
    args = parser.parse_args()
    failed = False
    for tileset in args.tileset or [0]:
        path = ROOT / "content/hd2d" / f"tileset_{tileset}.json"
        table = json.loads(path.read_text(encoding="utf-8"))
        found = masks(args.data, tileset, table)
        material = table.get("categories", {}).get("shore", {}).get("material", "")
        text = apply(path, found, material, args.shore_only)
        json.loads(text)
        current = path.read_text(encoding="utf-8")
        if args.check:
            if text != current:
                print(f"WATER_MASKS_STALE tileset_{tileset}.json")
                failed = True
            continue
        path.write_text(text, encoding="utf-8")
        print(f"WATER_MASKS tileset_{tileset}.json {len(found)} 块")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
