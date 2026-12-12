"""把生成的贴图做成可平铺的像素贴图：边缘交叉混合消接缝 → 降到目标纹素尺寸 → 限色。

用法：
    python3 tools/art/comfyui/texture_post.py <源图.png> --out <成品.png> [--size 64] [--colors 24] [--preview <预览.png>]

- 无缝化：把图像平移半幅得到副本，四周边带用副本、中心用原图，以平滑权重混合；平铺后边界连续。
- 像素化：Box 缩小到 --size（默认 64，对应 HD-2D 64 像素/米、一格 1 米）后，用中位切分限色到 --colors 色，
  不抖动，保持硬边像素。
- --preview 输出 3×3 平铺、最近邻放大的检查图。
"""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageEnhance, ImageFilter


def make_seamless(image: Image.Image, band: float = 0.25) -> Image.Image:
    w, h = image.size
    shifted = ImageChops.offset(image, w // 2, h // 2)
    mask = Image.new("L", (w, h))
    pixels = mask.load()
    bw, bh = max(1, int(w * band)), max(1, int(h * band))
    for y in range(h):
        wy = max(0.0, 1.0 - min(y, h - 1 - y) / bh)
        for x in range(w):
            wx = max(0.0, 1.0 - min(x, w - 1 - x) / bw)
            t = max(wx, wy)
            pixels[x, y] = int(255 * t * t * (3 - 2 * t))
    return Image.composite(shifted, image, mask)


def flatten_lighting(image: Image.Image, radius: float = 0.12) -> Image.Image:
    """压平大尺度明暗（光照渐变、整块暗斑）：除以大半径模糊得到的局部均值，再乘回全图均值，只留材质本身的细节起伏。"""
    blur = image.filter(ImageFilter.GaussianBlur(image.width * radius))
    src, low = image.load(), blur.load()
    stat = image.resize((1, 1), Image.BOX).getpixel((0, 0))
    out = Image.new("RGB", image.size)
    px = out.load()
    for y in range(image.height):
        for x in range(image.width):
            s_, l_ = src[x, y], low[x, y]
            px[x, y] = tuple(
                max(0, min(255, round(s_[i] * stat[i] / max(8, l_[i]))))
                for i in range(3)
            )
    return out


def pixelate(image: Image.Image, size: int, colors: int) -> Image.Image:
    small = image.resize((size, size), Image.BOX)
    return small.quantize(
        colors=colors, method=Image.MEDIANCUT, dither=Image.Dither.NONE
    ).convert("RGB")


def tiled_preview(tile: Image.Image, repeat: int = 3, scale: int = 4) -> Image.Image:
    w, h = tile.size
    sheet = Image.new("RGB", (w * repeat, h * repeat))
    for y in range(repeat):
        for x in range(repeat):
            sheet.paste(tile, (x * w, y * h))
    return sheet.resize((w * repeat * scale, h * repeat * scale), Image.NEAREST)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("source", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--size", type=int, default=64)
    parser.add_argument("--colors", type=int, default=24)
    parser.add_argument("--preview", type=Path)
    parser.add_argument(
        "--flatten", action="store_true", help="压平大尺度明暗后再无缝化"
    )
    parser.add_argument(
        "--saturation", type=float, default=1.0, help="饱和度倍数，<1 降饱和"
    )
    args = parser.parse_args()

    image = Image.open(args.source).convert("RGB")
    if args.flatten:
        image = flatten_lighting(image)
    if args.saturation != 1.0:
        image = ImageEnhance.Color(image).enhance(args.saturation)
    tile = pixelate(make_seamless(image), args.size, args.colors)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    tile.save(args.out)
    if args.preview:
        tiled_preview(tile).save(args.preview)
    print(
        f"{args.out}：{tile.size[0]}×{tile.size[1]}，{len(tile.getcolors(1 << 16))} 色"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
