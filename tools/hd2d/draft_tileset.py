"""按地图上下文给图块组 1–6 生成映射表底稿（hd2d-city.md 第 3 节，V2-A）。

组 0 由主导逐块审定（docs/validation/hd2d-v1、hd2d-v1c）。其余各组的图块排布与组 0 不同，不能按编号照搬，
本工具从原版城市地图里给每个图块取特征，按分层规则给出类别底稿，再由人工对照总览图与上下文拼图改正：

- 可走性：碰撞元数据 collision_meta = [0, m1, m2, m3]（CityMapRules.is_blocked 的阈值），
  以及该图块落在“人物会站上的格”（可站位置与门位的两脚格）的比例；
- 颜色：蓝（水）、绿（草、树）、暗、亮、暖色像素的比例；
- 邻居：四邻是水的比例（船体、帆、岸）；
- 门位：出现在有效门位一行、上一行、脚下一行、门两侧的比例；
- 建筑竖列：往南、往北连续不可站格的行数（立面在南、屋顶在北）。

`--calibrate` 用同一规则重算组 0，对照已审定的 tileset_0.json 报告准确率（按格数加权），用来调阈值。
高度取各类别在组 0 审定后的值；字段 material、top、decal、flora 由类别项给出，图块行不覆盖。
用法：
  python3 tools/hd2d/draft_tileset.py --data <内容目录> --calibrate
  python3 tools/hd2d/draft_tileset.py --data <内容目录> --tileset 1 --out content/hd2d/tileset_1.json
"""

from __future__ import annotations

import argparse
import json
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
TILE = 16
TILES_PER_SET = 240
# 组 0 审定后的盒体高度（米），2026-11-08 用户定房屋整体压低乘 0.8；其余类别为地面片。
HEIGHTS = {
    "wall": 3.2,
    "window": 3.2,
    "door": 3.2,
    "sign": 3.2,
    "arch": 2.8,
    "roof": 4.4,
    "hull": 1.2,
    "sail": 3.0,
    "quay": 0.4,
    "coast": 0.3,
    "tree": 4.0,
}
STEPS = ((1, 0), (-1, 0), (0, 1), (0, -1))


@dataclass
class TileStats:
    count: int = 0
    stand: int = 0
    water_neighbors: float = 0.0
    south_runs: list[int] = field(default_factory=list)
    north_runs: list[int] = field(default_factory=list)
    door_row: int = 0
    door_up: int = 0
    door_feet: int = 0
    beside_door: int = 0


def load_maps(data: Path, tileset: int) -> list[dict]:
    maps = []
    for path in sorted((data / "maps/city").glob("*.json")):
        city = json.loads(path.read_text(encoding="utf-8"))
        if city.get("tileset_id") == tileset:
            maps.append(city)
    return maps


def atlas(data: Path, tileset: int) -> Image.Image:
    name = f"maps/tilesets/mod01_dos-ch_portchip_lzw_m{tileset * 2:03d}.png"
    return Image.open(data / name).convert("RGB")


def colors(image: Image.Image, tile: int) -> dict[str, float]:
    columns = image.width // TILE
    x, y = (tile % columns) * TILE, (tile // columns) * TILE
    pixels = list(image.crop((x, y, x + TILE, y + TILE)).getdata())
    total = len(pixels)

    def share(test) -> float:
        return sum(1 for pixel in pixels if test(*pixel)) / total

    return {
        "blue": share(lambda r, g, b: b > r + 40 and b >= g),
        "green": share(lambda r, g, b: g > r + 20 and g > b),
        "dark": share(lambda r, g, b: r + g + b < 120),
        "light": share(lambda r, g, b: r + g + b > 600),
    }


def blocked(city: dict, x: int, y: int) -> bool:
    """与 core/rules/city/city_map_rules.gd 的 is_blocked 同一判定（人物左上格为 x, y）。"""
    width, height = city["width"], city["height"]
    if x < 0 or y < 0 or x + 1 >= width or y + 1 >= height:
        return True
    meta = city["collision_meta"]
    offset = (y + 1) * width + x
    left, right = city["tiles"][offset], city["tiles"][offset + 1]
    return not (
        left < meta[2] and right < meta[3] and (right < meta[1] or right >= meta[2])
    )


def valid_doors(city: dict) -> list[tuple[int, int]]:
    width, height = city["width"], city["height"]
    doors = []
    for door in city["doors"]:
        x, y = door["x"], door["y"]
        if 0 <= x and 0 <= y and x + 1 < width and y + 1 < height:
            doors.append((x, y))
    return doors


def stand_cells(city: dict) -> set[tuple[int, int]]:
    """人物会站上的格：可站位置与门位的两脚格（Hd2dCityGeometry.stands_on 同一定义）。"""
    doors = set(valid_doors(city))
    cells = set()
    for y in range(city["height"] - 1):
        for x in range(city["width"] - 1):
            if not blocked(city, x, y) or (x, y) in doors:
                cells.add((x, y + 1))
                cells.add((x + 1, y + 1))
    return cells


def collect(data: Path, tileset: int) -> tuple[dict[int, TileStats], dict[int, dict]]:
    image = atlas(data, tileset)
    palette = {tile: colors(image, tile) for tile in range(TILES_PER_SET)}
    stats: dict[int, TileStats] = defaultdict(TileStats)
    for city in load_maps(data, tileset):
        width, height, tiles = city["width"], city["height"], city["tiles"]
        stand = stand_cells(city)

        def tile_at(x: int, y: int) -> int:
            return tiles[y * width + x]

        def watery(x: int, y: int) -> bool:
            return palette[tile_at(x, y)]["blue"] > 0.45

        def run(x: int, y: int, step: int) -> int:
            length = 0
            row = y + step
            while 0 <= row < height and (x, row) not in stand and not watery(x, row):
                length += 1
                row += step
            return length

        for x, y in valid_doors(city):
            for column in (x, x + 1):
                stats[tile_at(column, y)].door_row += 1
                if y > 0:
                    stats[tile_at(column, y - 1)].door_up += 1
                stats[tile_at(column, y + 1)].door_feet += 1
            for column in (x - 1, x + 2):
                for row in (y, y - 1):
                    if 0 <= column < width and 0 <= row < height:
                        stats[tile_at(column, row)].beside_door += 1
        for y in range(height):
            for x in range(width):
                entry = stats[tile_at(x, y)]
                entry.count += 1
                neighbors = [
                    (x + dx, y + dy)
                    for dx, dy in STEPS
                    if 0 <= x + dx < width and 0 <= y + dy < height
                ]
                entry.water_neighbors += sum(watery(*cell) for cell in neighbors) / max(
                    1, len(neighbors)
                )
                if (x, y) in stand:
                    entry.stand += 1
                else:
                    entry.south_runs.append(min(run(x, y, 1), 8))
                    entry.north_runs.append(min(run(x, y, -1), 8))
    return dict(stats), palette


def features(stats: TileStats, palette: dict[str, float]) -> dict[str, float]:
    count = max(1, stats.count)
    solid = max(1, len(stats.south_runs))
    return {
        **palette,
        "stand": stats.stand / count,
        "water_neighbors": stats.water_neighbors / count,
        "south": sum(stats.south_runs) / solid / 8,
        "door_row": min(1.0, stats.door_row / count * 5),
        "door_up": min(1.0, stats.door_up / count * 5),
        "door_feet": min(1.0, stats.door_feet / count * 5),
        "beside_door": min(1.0, stats.beside_door / count * 5),
    }


def classify(f: dict[str, float]) -> str:
    """分层规则；阈值用 --calibrate 在组 0 上调定。"""
    if f["door_feet"] > 0.5 or f["door_row"] > 0.6:
        return "door"
    if f["stand"] > 0.3:
        if f["green"] > 0.45:
            return "grass"
        if f["blue"] > 0.4:
            return "shore"
        return "paving" if f["light"] + f["dark"] > 0.35 else "ground"
    if f["blue"] > 0.55:
        return "water"
    if f["water_neighbors"] > 0.55:
        if f["light"] > 0.35:
            return "sail"
        return "water" if f["blue"] > 0.2 else "hull"
    # 树冠几乎全绿；青绿色的瓦屋顶只有一半上下。
    if f["green"] > 0.6:
        return "tree"
    if f["blue"] > 0.25 and f["water_neighbors"] > 0.25:
        return "shore"
    if f["door_up"] > 0.6:
        return "wall"
    if f["beside_door"] > 0.5 and f["light"] > 0.15:
        return "sign"
    # 立面在南、屋顶在北：往南连续不可站格平均超过约 5 行的归屋顶。
    if f["south"] > 0.6:
        return "roof"
    # 窗：墙面上有一圈亮色窗框。
    if 0.15 <= f["light"] <= 0.3 and f["dark"] > 0.3 and f["south"] < 0.45:
        return "window"
    return "wall"


def draft(data: Path, tileset: int) -> dict[int, str]:
    stats, palette = collect(data, tileset)
    result = {}
    for tile in range(TILES_PER_SET):
        entry = stats.get(tile)
        if entry is None or entry.count == 0:
            result[tile] = "ground"
        else:
            result[tile] = classify(features(entry, palette[tile]))
    return result


def row(tile: int, category: str, tileset: int = 0) -> dict:
    height = HEIGHTS.get(category, 0.0)
    if tileset == 1 and category == "coast" and tile in (171, 176, 177):
        height = 0.5
    if tileset == 3 and category == "quay" and tile == 89:
        height = 0.6
    return {
        "id": tile,
        "category": category,
        "height": height,
        "part": "box" if height > 0 else "plane",
    }


def dump(table: dict) -> str:
    """与 tileset_0.json 同一排版：标量键各占一行，categories 每个类别一行，tiles 每个图块一行。"""
    lines = ["{"]
    for key, value in table.items():
        if key in ("categories", "tiles"):
            continue
        lines.append(f"  {json.dumps(key)}: {json.dumps(value, ensure_ascii=False)},")
    categories = [
        f"    {json.dumps(key)}: {json.dumps(value, ensure_ascii=False)}"
        for key, value in table["categories"].items()
    ]
    lines.append('  "categories": {')
    lines.append(",\n".join(categories))
    lines.append("  },")
    tiles = [f"    {json.dumps(item, ensure_ascii=False)}" for item in table["tiles"]]
    lines.append('  "tiles": [')
    lines.append(",\n".join(tiles))
    lines.append("  ]")
    lines.append("}")
    return "\n".join(lines) + "\n"


def calibrate(data: Path) -> dict:
    reviewed = json.loads(
        (ROOT / "content/hd2d/tileset_0.json").read_text(encoding="utf-8")
    )
    truth = {item["id"]: item for item in reviewed["tiles"]}
    stats, palette = collect(data, 0)
    totals: Counter = Counter()
    misses = []
    for tile, entry in stats.items():
        guess = classify(features(entry, palette[tile]))
        expected = truth[tile]
        height = expected["height"] if expected["part"] == "box" else 0.0
        same = guess == expected["category"]
        shape = abs(HEIGHTS.get(guess, 0.0) - height) < 0.01
        totals["tiles"] += 1
        totals["cells"] += entry.count
        totals["category"] += same
        totals["category_cells"] += entry.count * same
        totals["shape"] += shape
        totals["shape_cells"] += entry.count * shape
        if not shape:
            misses.append((entry.count, tile, expected["category"], guess))
    return {
        "category": totals["category"] / totals["tiles"],
        "category_by_cells": totals["category_cells"] / totals["cells"],
        "shape": totals["shape"] / totals["tiles"],
        "shape_by_cells": totals["shape_cells"] / totals["cells"],
        "worst": [
            {"id": tile, "reviewed": expected, "draft": guess, "cells": cells}
            for cells, tile, expected, guess in sorted(misses, reverse=True)[:20]
        ],
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, type=Path)
    parser.add_argument("--tileset", type=int)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--calibrate", action="store_true")
    args = parser.parse_args()
    if args.calibrate:
        print(json.dumps(calibrate(args.data), ensure_ascii=False, indent=2))
        return 0
    if args.tileset is None or args.out is None:
        parser.error("需要 --tileset 与 --out，或 --calibrate")
    template = json.loads(
        (ROOT / "content/hd2d/tileset_0.json").read_text(encoding="utf-8")
    )
    categories = draft(args.data, args.tileset)
    table = {
        "schema": 1,
        "tileset": args.tileset,
        "note": (
            f"图块组 {args.tileset} 的表现映射表底稿（hd2d-city.md 第 3 节），"
            "由 tools/hd2d/draft_tileset.py 按地图上下文生成后人工改正，待主导对照原版核对。"
        ),
        "categories": template["categories"],
        "tiles": [
            row(tile, categories[tile], args.tileset) for tile in range(TILES_PER_SET)
        ],
    }
    args.out.write_text(dump(table), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
