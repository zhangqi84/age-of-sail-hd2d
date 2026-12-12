"""像素工具：字符图与 RGBA 数组互转、手臂错位摆动、读帧。

字符图每个字符是一个像素：“.”透明，空格不改（贴印章时保留底图），其余字符查 PALETTE 取颜色。
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image

OUTLINE = (66, 40, 21)
# 若昂行走帧的调色：轮廓、裤（a b c 亮到暗，远腿用 e f）、靴（h m n d 亮到暗）、腰带与衣服等。
PALETTE: dict[str, tuple[int, int, int] | None] = {
    ".": None,
    "#": OUTLINE,
    "a": (248, 219, 164),
    "b": (230, 200, 149),
    "c": (203, 177, 136),
    "h": (149, 96, 32),
    "m": (120, 70, 25),
    "n": (98, 51, 20),
    "d": (84, 45, 22),
    "g": (191, 142, 69),
    "G": (164, 116, 51),
    "k": (247, 198, 147),
    "B": (21, 48, 74),
    "T": (17, 136, 170),
    "e": (176, 152, 116),
    "f": (150, 128, 98),
}


def load(path: Path) -> np.ndarray:
    """读一帧为 RGBA uint8 数组（高 × 宽 × 4）。"""
    return np.array(Image.open(path).convert("RGBA"))


def to_text(frame: np.ndarray, y0: int, y1: int, x0: int, x1: int) -> list[str]:
    """把 [y0, y1) × [x0, x1) 区域转成字符图：每个不透明像素取 PALETTE 里最接近的颜色。"""
    rows = []
    for y in range(y0, y1):
        line = ""
        for x in range(x0, x1):
            if frame[y, x, 3] == 0:
                line += "."
                continue
            rgb = tuple(int(value) for value in frame[y, x, :3])
            line += min(
                (key for key, color in PALETTE.items() if color),
                key=lambda key: sum((a - b) ** 2 for a, b in zip(rgb, PALETTE[key])),
            )
        rows.append(line)
    return rows


def paint(frame: np.ndarray, rows: list[str], y0: int, x0: int) -> np.ndarray:
    """把字符图贴到 (x0, y0)：空格不改，“.”清成透明。返回新数组。"""
    out = frame.copy()
    for j, line in enumerate(rows):
        for i, char in enumerate(line):
            if char == " ":
                continue
            color = PALETTE[char]
            out[y0 + j, x0 + i] = (0, 0, 0, 0) if color is None else (*color, 255)
    return out


def shear_arm(
    upper: np.ndarray, arm_box: tuple[int, int, int, int], shift: int, pivot_y: int
) -> np.ndarray:
    """手臂摆动：arm_box（x0, y0, x1, y1，含端点）里 pivot_y 以下的行按比例水平错位，越往下错得越多；
    让出的位置用手臂左右最近的身体像素补。"""
    x0, y0, x1, y1 = arm_box
    out = upper.copy()
    arm = upper[y0 : y1 + 1, x0 : x1 + 1].copy()
    if shift == 0:
        return out
    for y in range(y0, y1 + 1):
        dx = int(round(shift * (y - pivot_y) / (y1 - pivot_y))) if y > pivot_y else 0
        if dx == 0:
            continue
        row = arm[y - y0]
        out[y, x0 : x1 + 1] = upper[y, x1 + 1] if dx < 0 else upper[y, x0 - 1]
        xs = np.arange(x0, x1 + 1) + dx
        solid = row[:, 3] > 0
        out[y, xs[solid]] = row[solid]
    return out
