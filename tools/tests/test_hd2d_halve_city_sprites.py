"""需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
城市镜头 D 档人物帧减半（tools/hd2d/halve_city_sprites.py，hd2d.md §5）：画布、鞋底行、描边与库内清单。
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

from tools.hd2d import halve_city_sprites

ROOT = Path(__file__).resolve().parents[2]
OUTLINE = (66, 40, 21)


def _figure() -> Image.Image:
    """128×128 的方块人：第 17–112 行、第 41–86 列不透明，内部填浅色，鞋底行 112。"""
    pixels = np.zeros((128, 128, 4), np.uint8)
    pixels[17:113, 41:87] = (200, 180, 150, 255)
    return Image.fromarray(pixels)


def test_halve_keeps_shoe_row_and_redraws_outline():
    small = np.array(halve_city_sprites.halve(_figure(), OUTLINE))
    assert small.shape == (66, 66, 4), "64×64 加 1 像素透明边"
    rows = np.where(small[..., 3] == 255)[0]
    assert rows.max() == 57, "鞋底行 112 → 56，加边后 57，着地下沿 58"
    # 面积平均后边缘是混色；重画后左右边缘一圈都是描边色，内部量化回原色。
    opaque = np.where(small[30, :, 3] == 255)[0]
    assert tuple(small[30, opaque.min(), :3]) == OUTLINE
    assert tuple(small[30, opaque.max(), :3]) == OUTLINE
    assert tuple(small[30, opaque.min() + 2, :3]) == (200, 180, 150)
    assert set(np.unique(small[..., 3])) <= {0, 255}
    assert not small[0].any() and not small[-1].any(), "上下边一行全透明"
    assert not small[:, 0].any() and not small[:, -1].any(), "左右边一列全透明"


def test_repository_city_sprites_are_halved():
    assert halve_city_sprites.pending() == [], "城市人物清单都已是 32 像素/米"
    for kind in ("characters", "npc"):
        for path in sorted((ROOT / "content/art/hd2d" / kind).glob("*/manifest.json")):
            manifest = json.loads(path.read_text(encoding="utf-8"))
            assert manifest["canvas"] == [66, 66]
            assert manifest["anchor"] == [32.5, 57]
