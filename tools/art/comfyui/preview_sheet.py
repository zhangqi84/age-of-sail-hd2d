"""为 16:9 插画样张生成联系表：每张图给出安全区叠加版与两种裁切（docs/art/endings.md §3、§5）。

用法：
    python3 tools/art/comfyui/preview_sheet.py <图1.png> [<图2.png> ...] --out <联系表.png>

每张图一行，三栏：
1. 全图叠加安全区：黄色虚线为手机 19.5:9 可见区（纵向中间 82%），青色为四周 6% 推拉余量，
   底部 28% 半透明遮罩表示对话框或旁白区；
2. 1280×720 并盖上底部 28% 旁白区；
3. 2532×1170 手机横屏裁切（按宽铺满，上下裁掉）。
"""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROW_W = 640  # 每栏预览宽度
FONT_CANDIDATES = [
    "/System/Library/Fonts/Hiragino Sans GB.ttc",
    "C:/Windows/Fonts/msyh.ttc",
]


def _font(size: int) -> ImageFont.ImageFont:
    for path in FONT_CANDIDATES:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def _dashed_rect(
    draw: ImageDraw.ImageDraw,
    box: tuple[int, int, int, int],
    color: str,
    dash: int = 10,
) -> None:
    x0, y0, x1, y1 = box
    for x in range(x0, x1, dash * 2):
        draw.line([(x, y0), (min(x + dash, x1), y0)], fill=color, width=2)
        draw.line([(x, y1), (min(x + dash, x1), y1)], fill=color, width=2)
    for y in range(y0, y1, dash * 2):
        draw.line([(x0, y), (x0, min(y + dash, y1))], fill=color, width=2)
        draw.line([(x1, y), (x1, min(y + dash, y1))], fill=color, width=2)


def overlay_panel(image: Image.Image) -> Image.Image:
    panel = image.resize((ROW_W, ROW_W * 9 // 16), Image.LANCZOS).convert("RGBA")
    w, h = panel.size
    shade = Image.new("RGBA", panel.size, (0, 0, 0, 0))
    ImageDraw.Draw(shade).rectangle([0, int(h * 0.72), w, h], fill=(0, 0, 0, 110))
    panel = Image.alpha_composite(panel, shade)
    draw = ImageDraw.Draw(panel)
    _dashed_rect(draw, (0, int(h * 0.09), w - 1, int(h * 0.91)), "#FFD24A")
    _dashed_rect(
        draw,
        (int(w * 0.06), int(h * 0.06), int(w * 0.94), int(h * 0.94)),
        "#9FE0FF",
        dash=6,
    )
    return panel.convert("RGB")


def narration_panel(image: Image.Image) -> Image.Image:
    panel = image.resize((1280, 720), Image.LANCZOS).convert("RGBA")
    shade = Image.new("RGBA", panel.size, (0, 0, 0, 0))
    ImageDraw.Draw(shade).rectangle([0, 560, 1280, 720], fill=(0, 0, 0, 140))
    panel = Image.alpha_composite(panel, shade).convert("RGB")
    return panel.resize((ROW_W, ROW_W * 9 // 16), Image.LANCZOS)


def phone_panel(image: Image.Image) -> Image.Image:
    target_w, target_h = 2532, 1170
    scaled_h = round(image.height * target_w / image.width)
    scaled = image.resize((target_w, scaled_h), Image.LANCZOS)
    top = (scaled_h - target_h) // 2
    crop = scaled.crop((0, top, target_w, top + target_h))
    return crop.resize((ROW_W, round(ROW_W * target_h / target_w)), Image.LANCZOS)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("images", nargs="+", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()

    label_h, gap, head_h = 34, 12, 40
    row_h = ROW_W * 9 // 16 + label_h
    sheet = Image.new(
        "RGB",
        (ROW_W * 3 + gap * 4, head_h + (row_h + gap) * len(args.images) + gap),
        "#1E2328",
    )
    draw = ImageDraw.Draw(sheet)
    font = _font(20)
    for col, title in enumerate(
        [
            "安全区（黄=手机可见 82%，青=推拉余量 6%，暗=底部 28%）",
            "1280×720 + 旁白区",
            "2532×1170 手机裁切",
        ]
    ):
        draw.text(
            (gap + col * (ROW_W + gap), 10), title, fill="#F6EBC8", font=_font(16)
        )
    for row, path in enumerate(args.images):
        image = Image.open(path).convert("RGB")
        y = head_h + row * (row_h + gap)
        draw.text(
            (gap, y + 4),
            f"{path.stem}  {image.width}×{image.height}",
            fill="#F6EBC8",
            font=font,
        )
        for col, panel in enumerate(
            [overlay_panel(image), narration_panel(image), phone_panel(image)]
        ):
            sheet.paste(panel, (gap + col * (ROW_W + gap), y + label_h))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.out)
    print(f"联系表：{args.out}（{sheet.width}×{sheet.height}）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
