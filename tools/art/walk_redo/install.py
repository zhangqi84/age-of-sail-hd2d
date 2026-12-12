"""把重做的行走帧（build_frames.py 的输出）装进主角素材目录，并改写该角色的 manifest.json。

重做帧的约定（行走专项，用户 2026-11-10 看 v8 录像后批准推广）：
- 每方向 idle 1 帧、walk 6 帧、run 6 帧，画布、锚点与原帧相同；起伏已画在帧里。
- 第 0、3 帧是并腿过渡帧；walk 的触地帧在 1、4，run 在 2、5（run 的 1、4 是迈腿中途，停步时也先落过渡帧）。
- 固定帧率播放：walk 每秒 20/3 帧、run 每秒 10 帧；换朝向或换动作从第 0 帧重播。

改写的 manifest 字段：states.<idle|walk|run> 的 frames_per_direction、frame_count、timing_by_direction
（fps、contact_frames、transition_frames、distance_per_cycle_px）与 directions（逐帧 SHA）；顶层 frame_count、
state_counts 与 gait（facing_side_bias、run_min_speed_mps、settle_transition_s）。其余字段原样保留。
运行时（game/views/hd2d/common/hd2d_character.gd）见到条目带 fps 与 transition_frames 就按新规则播，
没重做的角色与路人照旧。

用法（在仓库根目录）：
    python3 tools/pack/art_frames.py unpack
    python3 tools/art/walk_redo/install.py --slug joao --src <build_frames.py 的输出目录>
    python3 tools/pack/art_frames.py pack
    python3 tools/art/art_manifest.py && python3 tools/hd2d/build_art_index.py \
        && python3 tools/hd2d/build_desc_index.py
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
CHARACTERS = ROOT / "content/art/hd2d/characters"
STATES = ("idle", "walk", "run")
DIRECTIONS = ("down", "left", "right", "up")
FRAME_COUNTS = {"idle": 1, "walk": 6, "run": 6}


def _ints(text: str) -> list[int]:
    return [int(part) for part in text.split(",") if part.strip()]


def parse_args(argv: list[str] | None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--slug", required=True, help="主角目录名，如 joao")
    parser.add_argument("--src", required=True, type=Path, help="重做帧目录")
    parser.add_argument("--walk-fps", type=float, default=20.0 / 3.0)
    parser.add_argument("--run-fps", type=float, default=10.0)
    parser.add_argument("--walk-contacts", type=_ints, default=[1, 4])
    parser.add_argument("--run-contacts", type=_ints, default=[1, 2, 4, 5])
    parser.add_argument("--transitions", type=_ints, default=[0, 3])
    # 每循环移动量（每米 64 个单位）：只在没给秒数的旧调用（逐格补间）里按距离换帧时用，
    # 取主角 3.33 米/秒下一个循环走的距离（walk 0.9 秒约 3 米，run 0.6 秒约 2 米）。
    parser.add_argument("--walk-cycle-px", type=float, default=192.0)
    parser.add_argument("--run-cycle-px", type=float, default=128.0)
    parser.add_argument("--facing-side-bias", type=float, default=0.35)
    parser.add_argument("--run-min-speed", type=float, default=3.0)
    parser.add_argument("--settle-transition", type=float, default=0.08)
    return parser.parse_args(argv)


def _frames(folder: Path) -> list[Path]:
    return sorted(folder.glob("frame_[0-9][0-9][0-9].png"))


def check_source(src: Path) -> list[str]:
    errors = []
    for state in STATES:
        for direction in DIRECTIONS:
            found = _frames(src / state / direction)
            if len(found) != FRAME_COUNTS[state]:
                errors.append(
                    f"{state}/{direction}: 应有 {FRAME_COUNTS[state]} 帧，实有 {len(found)}"
                )
    return errors


def copy_frames(src: Path, target: Path) -> None:
    for state in STATES:
        for direction in DIRECTIONS:
            folder = target / state / direction
            folder.mkdir(parents=True, exist_ok=True)
            for old in folder.glob("frame_*.png*"):
                old.unlink()
            for frame in _frames(src / state / direction):
                shutil.copyfile(frame, folder / frame.name)


def state_spec(
    manifest: dict, target: Path, state: str, args: argparse.Namespace
) -> dict:
    count = FRAME_COUNTS[state]
    relative = target.relative_to(ROOT).as_posix()
    timing: dict = {}
    records = []
    for direction in DIRECTIONS:
        row: dict = {"frame_count": count}
        if state != "idle":
            row["distance_per_cycle_px"] = getattr(args, f"{state}_cycle_px")
            row["fps"] = round(getattr(args, f"{state}_fps"), 4)
            row["contact_frames"] = getattr(args, f"{state}_contacts")
            row["transition_frames"] = args.transitions
        timing[direction] = row
        for index, frame in enumerate(_frames(target / state / direction)):
            records.append(
                {
                    "asset_key": f"{manifest['entity_key']}:{state}:{direction}",
                    "file": f"{relative}/{state}/{direction}/{frame.name}",
                    "package_file": f"{state}/{direction}/{frame.name}",
                    "sha256": hashlib.sha256(frame.read_bytes()).hexdigest(),
                    "direction": direction,
                    "frame_index": index,
                    "frame_count": count,
                    "anchor": manifest["anchor"],
                    "canvas": manifest["canvas"],
                }
            )
    return {
        "frames_per_direction": count,
        "frame_count": count * len(DIRECTIONS),
        "hold": False,
        "loop": "time" if state == "idle" else "repeat",
        "playback_driver": (
            "time" if state == "idle" else "fixed fps; restart at frame 0 on turn"
        ),
        "timing_by_direction": timing,
        "directions": records,
    }


def rewrite_manifest(target: Path, args: argparse.Namespace) -> None:
    path = target / "manifest.json"
    manifest = json.loads(path.read_text(encoding="utf-8"))
    for state in STATES:
        manifest["states"][state] = state_spec(manifest, target, state, args)
    counts = {state: spec["frame_count"] for state, spec in manifest["states"].items()}
    manifest["state_counts"] = counts
    manifest["frame_count"] = sum(counts.values())
    manifest["gait"] = {
        "facing_side_bias": args.facing_side_bias,
        "run_min_speed_mps": args.run_min_speed,
        "settle_transition_s": args.settle_transition,
    }
    manifest["walk_redo"] = {
        "tool": "tools/art/walk_redo",
        "rule": "upper body fixed, legs redrawn; frames 0/3 transition",
    }
    path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    target = CHARACTERS / args.slug
    if not (target / "manifest.json").is_file():
        print(f"找不到 {target}/manifest.json", file=sys.stderr)
        return 1
    if not any(target.glob("*/*/frame_*.png")):
        print(
            "帧还在包里：先运行 python3 tools/pack/art_frames.py unpack",
            file=sys.stderr,
        )
        return 1
    errors = check_source(args.src)
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    copy_frames(args.src, target)
    rewrite_manifest(target, args)
    print(f"WALK_REDO_INSTALLED slug={args.slug}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
