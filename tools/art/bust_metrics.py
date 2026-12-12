"""半身立绘 bust_512 的眼、嘴高度表（RC-379：海战单挑卡按头高归一，主导 11-26 定）。

输出 content/art/shared/portraits/bust_metrics.json：{"portraits/<slug>/bust_512.png": [眼 y, 嘴 y, 内容底 y]}，
都是 512 图里的像素行。单挑卡按“眼到嘴”的竖直距离统一头的大小（帽子、头巾不影响），内容底用来判断要不要渐隐。

来源：
- 非主角：art_source/characters/face_landmarks.json（YuNet 关键点，源图坐标），经各自 manifest.json 里 bust 的
  input_crop_box_original_pixels / alpha_bbox_in_input_crop / scaled_size / destination_offset 换到 512 图；
- 六主角：没有关键点，用人工在 4 倍放大图上读的眼、嘴行（HEROES，线 5 2026-11-26 读）。
内容底：alpha > 32 的最低一行。
bust_tall.png（11-26 主导定：美术往下补长、原像素原位不动、画布加高，单挑卡专用）与 bust 同一套眼、嘴行，只重量内容底。

用法：python tools/art/bust_metrics.py [--check]
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SHARED = ROOT / "content/art/shared"
LANDMARKS = ROOT / "art_source/characters/face_landmarks.json"
OUT = SHARED / "portraits/bust_metrics.json"
HEROES = {
    "joao": (63, 95),
    "catalina": (96, 134),
    "otto": (70, 106),
    "ernst": (71, 107),
    "pietro": (79, 113),
    "ali": (86, 121),
}


def bust_paths() -> list[str]:
    index = json.loads((SHARED / "index.json").read_text(encoding="utf-8"))
    assets = index.get("assets", index)
    return sorted(
        {
            v
            for k, v in assets.items()
            if k.endswith((":bust", ":bust_tall")) and isinstance(v, str)
        }
    )


def content_bottom(path: Path) -> int:
    alpha = (
        Image.open(path)
        .convert("RGBA")
        .getchannel("A")
        .point(lambda v: 255 if v > 32 else 0)
    )
    box = alpha.getbbox()
    return box[3] - 1 if box else alpha.height - 1


def mapped(slug: str, landmarks: dict) -> tuple[float, float] | None:
    if slug in HEROES:
        return HEROES[slug]
    mark = landmarks.get(slug)
    manifest = json.loads(
        (SHARED / "portraits" / slug / "manifest.json").read_text(encoding="utf-8")
    )
    bust = (
        manifest.get("assets", {}).get("bust", {})
        if isinstance(manifest.get("assets"), dict)
        else {}
    )
    transform = bust.get("transform", {})
    if mark is None or "input_crop_box_original_pixels" not in transform:
        return None
    x0, y0, x1, y1 = transform["input_crop_box_original_pixels"]
    inner = transform.get("alpha_bbox_in_input_crop", [0, 0, x1 - x0, y1 - y0])
    scale = transform["scaled_size"][1] / (inner[3] - inner[1])
    top = transform["destination_offset"][1]

    def row(y: float) -> float:
        return round(top + (y - y0 - inner[1]) * scale, 1)

    return row(mark["eye"][1]), row(mark["mouth"][1])


def landmarks_text() -> str:
    """工作树稀疏检出跳过 art_source/ 时，从 git 读同一份关键点。"""
    if LANDMARKS.exists():
        return LANDMARKS.read_text(encoding="utf-8")
    rel = LANDMARKS.relative_to(ROOT).as_posix()
    return subprocess.run(
        ["git", "show", f"HEAD:{rel}"],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    ).stdout


def build() -> dict:
    landmarks = json.loads(landmarks_text())
    table = {}
    for rel in bust_paths():
        slug = rel.split("/")[1]
        rows = mapped(slug, landmarks)
        if rows is None:
            continue
        table[rel] = [rows[0], rows[1], content_bottom(SHARED / rel)]
    return table


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    text = json.dumps(build(), ensure_ascii=False, indent=1, sort_keys=True) + "\n"
    if args.check:
        same = OUT.exists() and OUT.read_text(encoding="utf-8") == text
        print("bust_metrics.json 最新" if same else "bust_metrics.json 过期，请重跑")
        return 0 if same else 1
    OUT.write_text(text, encoding="utf-8")
    print(f"写出 {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
