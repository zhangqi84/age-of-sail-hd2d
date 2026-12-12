"""从主角的待机帧生成重做行走帧：每方向 idle 1 帧、walk 6 帧、run 6 帧（固定上半身、只换腿）。

输出目录结构与 content/art/hd2d/characters/<slug>/ 相同：<out>/<idle|walk|run>/<down|left|right|up>/frame_NNN.png；
第 0、3 帧是并腿过渡帧，walk 的触地帧在 1、4，run 在 2、5（与 install.py 的缺省一致）。

用法（在仓库根目录；待机帧在包里时先 python3 tools/pack/art_frames.py unpack）：
    python3 -m tools.art.walk_redo.build_frames --idle-dir content/art/hd2d/characters/joao/idle \
        --out local/walk-redo/joao [--sheet local/walk-redo/joao_sheet.png]
--idle-dir 下要有 down、left、right、up 四个目录，各取 frame_000.png 作待机帧。
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from . import front_back_legs, pixels, side_legs

DIRECTIONS = ("down", "left", "right", "up")
# 摆臂区域（x0, y0, x1, y1，侧面朝左帧）。
ARM_BOX = (31, 34, 36, 45)
# 佩剑起始列：朝左待机帧 35；右向待机帧翻成朝左后 38。
SWORD_X = {"left": 35, "right": 38}
# 生成顺序里第一帧是触地帧；轮转让第 0 帧变成并腿过渡帧（walk 转 2 帧，run 转 1 帧）。
ROTATE = {"walk": 2, "run": 1}


def _side(idle: np.ndarray, state: str, sword_x: int) -> list[np.ndarray]:
    if state == "walk":
        return side_legs.frames(
            idle, side_legs.WALK, side_legs.WALK_ARMS, ARM_BOX, sword_x=sword_x
        )
    return side_legs.frames(
        idle, side_legs.RUN, side_legs.RUN_ARMS, ARM_BOX, lean=-1, sword_x=sword_x
    )


def build(idle: dict[str, np.ndarray]) -> dict[str, list[np.ndarray]]:
    """idle：方向 → 待机帧。返回 "<动作>/<方向>" → 帧列表。"""
    result: dict[str, list[np.ndarray]] = {}
    for state in ("walk", "run"):
        result[f"{state}/left"] = _side(idle["left"], state, SWORD_X["left"])
        mirrored = idle["right"][:, ::-1]
        result[f"{state}/right"] = [
            frame[:, ::-1] for frame in _side(mirrored, state, SWORD_X["right"])
        ]
        poses = front_back_legs.WALK if state == "walk" else front_back_legs.RUN
        for direction in ("down", "up"):
            result[f"{state}/{direction}"] = front_back_legs.frames(
                idle[direction], direction, poses
            )
    for key in list(result):
        shift = ROTATE[key.split("/")[0]]
        result[key] = result[key][shift:] + result[key][:shift]
    for direction in DIRECTIONS:
        result[f"idle/{direction}"] = [idle[direction]]
    return result


def save(frames: dict[str, list[np.ndarray]], out: Path) -> None:
    for key, sequence in frames.items():
        folder = out / key
        folder.mkdir(parents=True, exist_ok=True)
        for old in folder.glob("frame_*.png"):
            old.unlink()
        for index, frame in enumerate(sequence):
            Image.fromarray(frame).save(folder / f"frame_{index:03d}.png")


def sheet(frames: dict[str, list[np.ndarray]], path: Path, scale: int = 5) -> None:
    """预览：每行一个“动作/方向”，放大 scale 倍。"""
    keys = [f"{s}/{d}" for s in ("walk", "run") for d in DIRECTIONS]
    size = 66 * scale
    image = Image.new("RGB", (size * 6, size * len(keys)), (70, 72, 84))
    for row, key in enumerate(keys):
        for column, frame in enumerate(frames[key]):
            tile = Image.fromarray(frame).resize((size, size), Image.NEAREST)
            image.paste(tile, (column * size, row * size), tile)
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--idle-dir", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--sheet", type=Path)
    args = parser.parse_args(argv)
    idle = {}
    for direction in DIRECTIONS:
        path = args.idle_dir / direction / "frame_000.png"
        if not path.is_file():
            print(f"缺待机帧：{path}", file=sys.stderr)
            return 1
        idle[direction] = pixels.load(path)
    frames = build(idle)
    save(frames, args.out)
    if args.sheet:
        sheet(frames, args.sheet)
    print(f"WALK_REDO_BUILT out={args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
