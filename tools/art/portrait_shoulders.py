"""剧情立绘的肩宽表（用户 12-09：剧情立绘头顶留白一致、人物宽度一致；主导 12-09：按肩宽统一）。

输出 content/art/shared/portraits/shoulder_metrics.json：{"portraits/<slug>/bust_512.png": [肩左 x, 肩右 x]}，
都是 512 图里的像素列。StoryStandFit 按肩宽把每张立绘缩放到同一屏幕宽度；表里没有的图（内容包新增）运行时
退回按上半身不透明像素量宽。

量法（只覆盖 original:portrait:* 的剧情立绘）：
- 从头顶起沿“与中心相连的不透明段”逐行取宽度（离体的手臂、道具不算），9 行中值平滑；
- 肩线：第一行其下 8 行宽度涨到 1.45 倍以上（颈到肩的跳变）；没有就取最大跳变；
- 肩宽：肩线往下 12 行里各行宽度的中位那一行的左右沿。
自动量法在长发、大胡子、帽檐、宽袍上会错（约四成），12-09 线 1 在 4 倍检查图上逐张核过，错的写进 OVERRIDES：
(肩线行, None) 只改肩线；(肩线行, (左, 右)) 直接给左右沿（大胡子、长发盖住肩的）。

用法：python tools/art/portrait_shoulders.py [--check]
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SHARED = ROOT / "content/art/shared"
OUT = SHARED / "portraits/shoulder_metrics.json"
ALPHA_MIN = 41
OVERRIDES: dict[str, tuple[int, tuple[int, int] | None]] = {
    "catalina": (225, None),
    "portrait_7": (125, None),
    "portrait_8": (135, None),
    "portrait_12": (141, None),
    "portrait_13": (132, None),
    "portrait_14": (145, None),
    "portrait_19": (160, None),
    "portrait_20": (203, None),
    "portrait_22": (128, None),
    "portrait_29": (245, None),
    "portrait_35": (124, None),
    "portrait_36": (111, None),
    "portrait_39": (203, (100, 380)),
    "portrait_42": (154, None),
    "portrait_43": (132, None),
    "portrait_44": (145, None),
    "portrait_49": (154, None),
    "portrait_52": (145, None),
    "portrait_54": (141, None),
    "portrait_55": (149, None),
    "portrait_56": (132, None),
    "portrait_58": (166, None),
    "portrait_60": (139, None),
    "portrait_65": (141, None),
    "portrait_68": (134, None),
    "portrait_70": (149, None),
    "portrait_71": (145, None),
    "portrait_72": (132, None),
    "portrait_73": (132, None),
    "portrait_78": (124, None),
    "portrait_81": (141, None),
    "portrait_88": (141, (110, 400)),
    "portrait_90": (149, None),
    "portrait_94": (139, None),
    "portrait_98": (160, None),
    "portrait_100": (132, None),
    "portrait_103": (154, None),
    "portrait_105": (145, None),
    "portrait_108": (145, None),
    "portrait_111": (149, None),
    "portrait_112": (154, None),
    "portrait_114": (177, None),
    "portrait_115": (139, None),
    "portrait_116": (145, None),
    "portrait_119": (166, None),
    "portrait_124": (132, None),
    "portrait_126": (149, None),
}


def story_paths() -> list[str]:
    index = (SHARED / "index.json").read_text(encoding="utf-8")
    found = re.findall(r'"original:portrait:\d+": "(portraits/[^"]+)"', index)
    return sorted(set(found))


def _segment(row: np.ndarray, center: int) -> tuple[int, int] | None:
    if not row[center]:
        solid = np.where(row)[0]
        if len(solid) == 0:
            return None
        center = int(solid[np.argmin(np.abs(solid - center))])
    left = center
    while left > 0 and row[left - 1]:
        left -= 1
    right = center
    while right < len(row) - 1 and row[right + 1]:
        right += 1
    return left, right


def measure(
    path: Path, override: tuple[int, tuple[int, int] | None] | None
) -> list[float]:
    alpha = np.array(Image.open(path).convert("RGBA"))[:, :, 3] >= ALPHA_MIN
    height = alpha.shape[0]
    top = int(np.where(alpha.any(1))[0][0])
    center = int(np.median(np.where(alpha[top : top + 12])[1]))
    segments: list[tuple[int, int] | None] = []
    for y in range(height):
        segment = _segment(alpha[y], center)
        segments.append(segment)
        if segment:
            center = (segment[0] + segment[1]) // 2
    width = np.array([(s[1] - s[0] + 1) if s else 0 for s in segments], float)
    smooth = np.array([np.median(width[max(0, i - 4) : i + 5]) for i in range(height)])
    low, high = top + int(height * 0.08), top + int(height * 0.6)
    jumps = [
        y
        for y in range(low, high)
        if smooth[y] > 0 and smooth[y + 8] >= 1.45 * smooth[y]
    ]
    if jumps:
        line = jumps[0] + 8
    else:
        line = (
            low
            + int(np.argmax([smooth[y + 8] - smooth[y] for y in range(low, high)]))
            + 8
        )
    if override is not None:
        line = override[0]
        if override[1] is not None:
            return [float(override[1][0]), float(override[1][1])]
    band = [s for s in segments[line : line + 12] if s]
    band.sort(key=lambda s: s[1] - s[0])
    left, right = band[len(band) // 2]
    return [float(left), float(right)]


def build() -> dict[str, list[float]]:
    table: dict[str, list[float]] = {}
    for rel in story_paths():
        slug = rel.split("/")[1]
        table[rel] = measure(SHARED / rel, OVERRIDES.get(slug))
    return table


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="只比对，不写文件")
    args = parser.parse_args()
    text = json.dumps(build(), ensure_ascii=False, indent=1, sort_keys=True) + "\n"
    if args.check:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
            print(
                f"{OUT.relative_to(ROOT)} 过期，请重跑 tools/art/portrait_shoulders.py"
            )
            return 1
        print("肩宽表一致")
        return 0
    OUT.write_text(text, encoding="utf-8")
    print(f"写出 {OUT.relative_to(ROOT)}：{text.count('bust_512')} 张")
    return 0


if __name__ == "__main__":
    sys.exit(main())
