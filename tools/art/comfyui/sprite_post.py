"""把透明底生成图切成单个精灵并像素化：Alpha 二值化 → 按连通区切分 → 缩到目标像素尺寸 → 限色。

用法：
    python3 tools/art/comfyui/sprite_post.py <源图.png> --out-dir <目录> [--scale 0.125] [--colors 32] [--min-area 400]

- Alpha 只保留 0/255（hd2d.md §5：精灵 Alpha 只有 0 与 255）。
- 连通区在 1/4 缩略图上计算（8 邻接，先膨胀 1 格，把同一物体的碎片连起来），面积小于 --min-area 源像素的丢弃。
- 每个精灵按 --scale 用 Box 缩小，再与 Alpha 一起限色到 --colors 色，不抖动；文件名为 <源名>_<序号>.png。
- 同时输出 <源名>_sheet.png：全部精灵最近邻放大 4 倍排在一起，供看图。
"""

from __future__ import annotations

import argparse
from collections import deque
from pathlib import Path

from PIL import Image


def binarize_alpha(image: Image.Image, threshold: int = 128) -> Image.Image:
    rgba = image.convert("RGBA")
    alpha = rgba.getchannel("A").point(lambda a: 255 if a >= threshold else 0)
    rgba.putalpha(alpha)
    return rgba


def components(
    alpha: Image.Image, step: int = 4, min_area: int = 400
) -> list[tuple[int, int, int, int]]:
    small = alpha.resize((alpha.width // step, alpha.height // step), Image.BOX)
    w, h = small.size
    data = small.load()
    solid = [[data[x, y] > 0 for x in range(w)] for y in range(h)]
    grown = [
        [
            any(
                solid[j][i]
                for j in range(max(0, y - 1), min(h, y + 2))
                for i in range(max(0, x - 1), min(w, x + 2))
            )
            for x in range(w)
        ]
        for y in range(h)
    ]
    seen = [[False] * w for _ in range(h)]
    boxes = []
    for y in range(h):
        for x in range(w):
            if not grown[y][x] or seen[y][x]:
                continue
            queue = deque([(x, y)])
            seen[y][x] = True
            x0, y0, x1, y1, area = x, y, x, y, 0
            while queue:
                cx, cy = queue.popleft()
                area += solid[cy][cx]
                x0, y0, x1, y1 = min(x0, cx), min(y0, cy), max(x1, cx), max(y1, cy)
                for nx in range(cx - 1, cx + 2):
                    for ny in range(cy - 1, cy + 2):
                        if (
                            0 <= nx < w
                            and 0 <= ny < h
                            and grown[ny][nx]
                            and not seen[ny][nx]
                        ):
                            seen[ny][nx] = True
                            queue.append((nx, ny))
            if area * step * step >= min_area:
                boxes.append(
                    (
                        x0 * step,
                        y0 * step,
                        min(alpha.width, (x1 + 1) * step),
                        min(alpha.height, (y1 + 1) * step),
                    )
                )
    boxes.sort(key=lambda b: (b[1] // 200, b[0]))
    return boxes


def pixelate_sprite(sprite: Image.Image, scale: float, colors: int) -> Image.Image:
    size = (max(1, round(sprite.width * scale)), max(1, round(sprite.height * scale)))
    small = sprite.resize(size, Image.BOX)
    small = binarize_alpha(small)
    alpha = small.getchannel("A")
    rgb = (
        small.convert("RGB")
        .quantize(colors=colors, method=Image.MEDIANCUT, dither=Image.Dither.NONE)
        .convert("RGB")
    )
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    bbox = alpha.getbbox()
    return out.crop(bbox) if bbox else out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("source", type=Path)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--scale", type=float, default=0.125)
    parser.add_argument("--colors", type=int, default=32)
    parser.add_argument("--min-area", type=int, default=400)
    args = parser.parse_args()

    image = binarize_alpha(Image.open(args.source))
    boxes = components(image.getchannel("A"), min_area=args.min_area)
    args.out_dir.mkdir(parents=True, exist_ok=True)
    sprites = []
    for index, box in enumerate(boxes):
        sprite = pixelate_sprite(image.crop(box), args.scale, args.colors)
        sprite.save(args.out_dir / f"{args.source.stem}_{index:02d}.png")
        sprites.append(sprite)
    if sprites:
        zoom = 4
        width = sum(s.width * zoom + 8 for s in sprites)
        height = max(s.height for s in sprites) * zoom
        sheet = Image.new("RGBA", (width, height), (40, 44, 52, 255))
        x = 0
        for sprite in sprites:
            big = sprite.resize(
                (sprite.width * zoom, sprite.height * zoom), Image.NEAREST
            )
            sheet.alpha_composite(big, (x, height - big.height))
            x += big.width + 8
        sheet.save(args.out_dir / f"{args.source.stem}_sheet.png")
    print(f"{args.source.name}：{len(sprites)} 个精灵 → {args.out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
