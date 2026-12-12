"""生成图块组映射表的核对总览图（hd2d-city.md 第 3 节，主导审类别与高度用）。

每个原版图块放大 4 倍，下方标 id、映射表类别、高度（米）与在该组全部城市地图中的使用次数；
类别用底色区分，hull、quay 加粗框。原版图块图像来自内容构建产物（DEC-ORIGINAL-ASSETS 允许派生图入库）。
用法：python3 tools/hd2d/tileset_sheet.py --data <内容目录> --tileset 0 --out <png>
"""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
TILE = 16
SCALE = 4
COLUMNS = 16
LABEL = 40
PAD = 6
HIGHLIGHT = {"hull": "#ff3b30", "quay": "#ff9500"}
FONTS = ["/System/Library/Fonts/Menlo.ttc", "C:/Windows/Fonts/consola.ttf"]


def font(size: int) -> ImageFont.ImageFont:
    for path in FONTS:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def usage(data: Path, tileset: int) -> dict[int, int]:
    counts: dict[int, int] = {}
    for path in sorted((data / "maps/city").glob("*.json")):
        city = json.loads(path.read_text(encoding="utf-8"))
        if city.get("tileset_id") != tileset:
            continue
        for tile in city["tiles"]:
            counts[tile] = counts.get(tile, 0) + 1
    return counts


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, type=Path)
    parser.add_argument("--tileset", type=int, default=0)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    table = json.loads(
        (ROOT / f"content/hd2d/tileset_{args.tileset}.json").read_text(encoding="utf-8")
    )
    colors = {key: value["color"] for key, value in table["categories"].items()}
    rows = {row["id"]: row for row in table["tiles"]}
    atlas = Image.open(
        args.data
        / f"maps/tilesets/mod01_dos-ch_portchip_lzw_m{args.tileset * 2:03d}.png"
    ).convert("RGBA")
    count = (atlas.width // TILE) * (atlas.height // TILE)
    used = usage(args.data, args.tileset)
    cell_w = TILE * SCALE + PAD * 2
    cell_h = TILE * SCALE + LABEL + PAD * 2
    lines = (count + COLUMNS - 1) // COLUMNS
    header = 64
    legend = 28 * ((len(colors) + 7) // 8) + 12
    sheet = Image.new(
        "RGB", (cell_w * COLUMNS, header + legend + cell_h * lines), "#1d1d1f"
    )
    draw = ImageDraw.Draw(sheet)
    small = font(12)
    title = font(18)
    draw.text(
        (PAD, 8),
        f"tileset_{args.tileset}.json   label: id xUSES / category height(m)   ({len(used)} of {count} ids used)",
        fill="#ffffff",
        font=title,
    )
    draw.text(
        (PAD, 34),
        "red frame = hull, orange frame = quay, grey id = unused in this tileset's maps",
        fill="#bbbbbb",
        font=small,
    )
    for index, (key, color) in enumerate(colors.items()):
        x = PAD + (index % 8) * (cell_w * COLUMNS // 8)
        y = header + (index // 8) * 28
        draw.rectangle((x, y, x + 20, y + 20), fill=color)
        draw.text((x + 26, y + 3), key, fill="#ffffff", font=small)
    for tile_id in range(count):
        col, line = tile_id % COLUMNS, tile_id // COLUMNS
        x0 = col * cell_w
        y0 = header + legend + line * cell_h
        source = atlas.crop(
            (
                (tile_id % (atlas.width // TILE)) * TILE,
                (tile_id // (atlas.width // TILE)) * TILE,
                (tile_id % (atlas.width // TILE) + 1) * TILE,
                (tile_id // (atlas.width // TILE) + 1) * TILE,
            )
        ).resize((TILE * SCALE, TILE * SCALE), Image.NEAREST)
        row = rows.get(tile_id, {})
        category = row.get("category", "?")
        draw.rectangle(
            (x0 + 2, y0 + 2, x0 + cell_w - 3, y0 + cell_h - 3),
            fill=colors.get(category, "#ff00ff"),
        )
        sheet.paste(source, (x0 + PAD, y0 + PAD), source)
        frame = HIGHLIGHT.get(category)
        if frame:
            draw.rectangle(
                (x0 + 1, y0 + 1, x0 + cell_w - 2, y0 + cell_h - 2),
                outline=frame,
                width=3,
            )
        uses = used.get(tile_id, 0)
        ink = "#000000" if uses else "#666666"
        top = y0 + PAD + TILE * SCALE + 2
        draw.text((x0 + PAD, top), f"{tile_id} x{uses}", fill=ink, font=small)
        draw.text(
            (x0 + PAD, top + 13),
            f"{category[:7]} {row.get('height', 0):g}",
            fill=ink,
            font=small,
        )
    args.out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.out, optimize=True)
    print(f"TILESET_SHEET {args.out} tiles={count} size={sheet.size}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
