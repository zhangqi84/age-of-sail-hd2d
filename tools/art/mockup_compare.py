"""把界面效果图与实机整屏截图拼成并排对比图，交主导拿给用户验收（#397 风格 B 还原）。

用法：
    python3 tools/art/mockup_compare.py <效果图.png> <截图.png> --out <对比.png> [--width 960]

输出一张三栏图：效果图 | 实机截图 | 差异热图。截图尺寸与效果图不同时，先按效果图尺寸等比缩放；
差异热图按逐像素 RGB 最大通道差着色（黑=一致，红到黄=差异越大），右下角写平均差与超阈值像素比例。
同时在标准输出打印一行 `MOCKUP_DIFF mean=<0-255> over=<百分比> threshold=<阈值>`，便于记录。

`--exclude "x,y,w,h:说明"`（可重复，坐标为效果图像素）标出按决定不还原的区域，例如港口设施面板
“按原版不做”：三栏都在该处画灰框写说明，差异热图里该区域置灰，统计不计入。
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

FONT_CANDIDATES = [
    "/System/Library/Fonts/Hiragino Sans GB.ttc",
    "C:/Windows/Fonts/msyh.ttc",
]
LABEL_H = 40
GAP = 8


@dataclass(frozen=True)
class Exclusion:
    box: tuple[int, int, int, int]  # x, y, w, h（效果图像素）
    note: str


def parse_exclusion(value: str) -> Exclusion:
    rect, _, note = value.partition(":")
    parts = [int(part) for part in rect.split(",")]
    if len(parts) != 4 or parts[2] <= 0 or parts[3] <= 0:
        raise ValueError(f"排除区格式应为 x,y,w,h:说明：{value}")
    return Exclusion((parts[0], parts[1], parts[2], parts[3]), note.strip())


@dataclass(frozen=True)
class DiffStats:
    mean: float  # 逐像素最大通道差的平均值，0–255
    over: float  # 差值超过阈值的像素比例，0–1
    threshold: int


def _font(size: int) -> ImageFont.ImageFont:
    for path in FONT_CANDIDATES:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def fit(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    """等比缩放后居中放到目标尺寸的黑底上，比例不同时两侧或上下留黑边。"""
    image = image.convert("RGB")
    if image.size == size:
        return image
    ratio = min(size[0] / image.width, size[1] / image.height)
    scaled = image.resize(
        (max(1, round(image.width * ratio)), max(1, round(image.height * ratio))),
        Image.Resampling.LANCZOS,
    )
    canvas = Image.new("RGB", size)
    canvas.paste(
        scaled, ((size[0] - scaled.width) // 2, (size[1] - scaled.height) // 2)
    )
    return canvas


def diff_map(
    mockup: Image.Image,
    shot: Image.Image,
    threshold: int,
    exclusions: list[Exclusion] | None = None,
) -> tuple[Image.Image, DiffStats]:
    """两张同尺寸图的差异热图与统计；差值取 RGB 三通道最大值，排除区不计入。"""
    channels = ImageChops.difference(mockup.convert("RGB"), shot.convert("RGB")).split()
    delta = ImageChops.lighter(
        ImageChops.lighter(channels[0], channels[1]), channels[2]
    )
    mask = Image.new("L", delta.size, 255)
    for exclusion in exclusions or []:
        x, y, w, h = exclusion.box
        ImageDraw.Draw(mask).rectangle((x, y, x + w - 1, y + h - 1), fill=0)
    histogram = delta.histogram(mask)
    total = max(1, sum(histogram))
    mean = sum(value * count for value, count in enumerate(histogram)) / total
    over = sum(histogram[threshold + 1 :]) / total
    # 0→黑，128→红，255→黄：红通道先饱和，绿通道在后半段上升。
    red = delta.point(lambda v: min(255, v * 2))
    green = delta.point(lambda v: max(0, v * 2 - 255))
    heat = Image.merge("RGB", (red, green, Image.new("L", delta.size)))
    heat.paste((70, 70, 70), mask=ImageChops.invert(mask))
    return heat, DiffStats(mean, over, threshold)


def _annotate(image: Image.Image, exclusions: list[Exclusion]) -> Image.Image:
    """在排除区画半透明灰框并写说明。"""
    if not exclusions:
        return image
    layer = image.convert("RGBA")
    overlay = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    font = _font(max(16, image.width // 48))
    for exclusion in exclusions:
        x, y, w, h = exclusion.box
        draw.rectangle(
            (x, y, x + w - 1, y + h - 1),
            fill=(40, 40, 40, 170),
            outline=(240, 200, 120, 255),
            width=max(2, image.width // 480),
        )
        draw.multiline_text(
            (x + w / 2, y + h / 2),
            exclusion.note,
            fill=(255, 235, 190, 255),
            font=font,
            anchor="mm",
            align="center",
        )
    return Image.alpha_composite(layer, overlay).convert("RGB")


def compose(
    mockup: Image.Image,
    shot: Image.Image,
    width: int = 960,
    threshold: int = 32,
    exclusions: list[Exclusion] | None = None,
) -> tuple[Image.Image, DiffStats]:
    exclusions = exclusions or []
    mockup = mockup.convert("RGB")
    shot = fit(shot, mockup.size)
    heat, stats = diff_map(mockup, shot, threshold, exclusions)
    mockup, shot, heat = (
        _annotate(image, exclusions) for image in (mockup, shot, heat)
    )
    column = (width, round(mockup.height * width / mockup.width))
    sheet = Image.new(
        "RGB", (column[0] * 3 + GAP * 4, column[1] + LABEL_H + GAP * 2), "#202020"
    )
    draw = ImageDraw.Draw(sheet)
    font = _font(22)
    labels = [
        "效果图",
        "实机截图",
        f"差异（平均 {stats.mean:.1f}，>{threshold} 占 {stats.over:.1%}）",
    ]
    for index, (image, label) in enumerate(
        zip([mockup, shot, heat], labels, strict=True)
    ):
        x = GAP + index * (column[0] + GAP)
        draw.text((x, GAP), label, fill="#f0f0f0", font=font)
        sheet.paste(image.resize(column, Image.Resampling.LANCZOS), (x, GAP + LABEL_H))
    return sheet, stats


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("mockup", type=Path)
    parser.add_argument("shot", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--width", type=int, default=960, help="每栏宽度（像素）")
    parser.add_argument(
        "--threshold", type=int, default=32, help="计入差异比例的通道差阈值（0–255）"
    )
    parser.add_argument(
        "--exclude",
        action="append",
        default=[],
        help="按决定不还原的区域，x,y,w,h:说明（效果图像素，可重复）",
    )
    args = parser.parse_args(argv)
    if not 0 <= args.threshold <= 254 or args.width <= 0:
        parser.error("阈值须在 0–254，栏宽须为正数")
    try:
        exclusions = [parse_exclusion(value) for value in args.exclude]
    except ValueError as error:
        parser.error(str(error))
    with Image.open(args.mockup) as mockup, Image.open(args.shot) as shot:
        sheet, stats = compose(mockup, shot, args.width, args.threshold, exclusions)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.out)
    print(
        f"MOCKUP_DIFF mean={stats.mean:.2f} over={stats.over * 100:.2f}% threshold={stats.threshold}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
