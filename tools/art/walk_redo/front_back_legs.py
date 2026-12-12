"""正面、背面走、跑帧：从待机帧出发，抬起的腿＝从待机腿里抽掉若干行（透视缩短、靴底上移）；
触地帧身体整体下沉 1 像素（含头顶、佩剑等腿以外的部分），两腿各再抽 1 行。
"""

from __future__ import annotations

import numpy as np

# 腿从第 47 行起；L、R 是左右腿占的列 [起, 止)；drop 是抬腿时依次抽掉的行（若昂）。
CONFIG = {
    "down": {"top": 47, "L": (26, 34), "R": (34, 40), "drop": [47, 48, 52, 53, 51]},
    "up": {"top": 47, "L": (25, 32), "R": (32, 40), "drop": [47, 48, 53, 54, 49]},
}
# 每帧 (左腿抬几行, 右腿抬几行, 下沉像素)；下沉 1 的是触地帧。
WALK = [(0, 2, 1), (0, 4, 0), (0, 2, 0), (2, 0, 1), (4, 0, 0), (2, 0, 0)]
RUN = [(0, 3, 1), (0, 2, 0), (0, 5, 0), (3, 0, 1), (2, 0, 0), (5, 0, 0)]


def leg(idle: np.ndarray, columns: tuple[int, int], dropped: list[int]) -> np.ndarray:
    """一条腿抽掉 dropped 各行后从第 47 行起往下排（靴底随之上移）。"""
    x0, x1 = columns
    rows = [y for y in range(47, 58) if y not in dropped]
    out = np.zeros((idle.shape[0], x1 - x0, 4), np.uint8)
    for k, y in enumerate(rows):
        out[47 + k] = idle[y, x0:x1]
    return out


def frame(
    idle: np.ndarray, direction: str, lift_left: int, lift_right: int, bob: int
) -> np.ndarray:
    config = CONFIG[direction]
    out = idle.copy()
    for columns, lift in ((config["L"], lift_left), (config["R"], lift_right)):
        count = lift + bob
        out[47:, columns[0] : columns[1]] = leg(idle, columns, config["drop"][:count])[
            47:
        ]
    if bob:
        # 第 47 行以上整体下移 1 像素（顶行清空），腿已各缩 1 行。
        upper = out[:47].copy()
        leg_row = out[47].copy()
        out[:48] = 0
        out[47] = leg_row
        out[1:48] = np.where(upper[..., 3:] > 0, upper, out[1:48])
        # 佩剑等腿以外的列也随身体下移。
        outside = list(range(0, config["L"][0])) + list(range(config["R"][1], 66))
        for x in outside:
            column = idle[47:, x].copy()
            out[47:, x] = 0
            out[48:, x] = column[:-1]
    return out


def frames(
    idle: np.ndarray, direction: str, poses: list[tuple[int, int, int]]
) -> list[np.ndarray]:
    return [frame(idle, direction, *pose) for pose in poses]
