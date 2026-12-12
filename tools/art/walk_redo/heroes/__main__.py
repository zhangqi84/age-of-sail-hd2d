"""生成五主角（otto、ernst、ali、pietro、catalina）的重做行走帧。

输入是各人的原待机帧（四方向 idle/<方向>/frame_000.png）。缺省从 git 历史里重做之前的 .nkp 包读取
（ORIGINAL_REV，#1118 打包时的原帧），所以素材装进仓库以后仍能逐像素重新生成；也可以 --idle-dir 指定散放目录。
输出目录结构与 content/art/hd2d/characters/<slug>/ 相同，交给 ../install.py 装进素材。

用法（仓库根目录）：
    python3 -m tools.art.walk_redo.heroes --slug ali --out local/walk-redo/ali [--sheet local/walk-redo/ali.png]
    python3 -m tools.art.walk_redo.heroes --slug all --out local/walk-redo
"""

from __future__ import annotations

import argparse
import io
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from .. import build_frames
from . import ali, catalina, ernst, otto, pietro

ROOT = Path(__file__).resolve().parents[4]
# 原帧所在的提交：#1118 把六主角行走帧打进 .nkp，此后到行走重做之前没有再改过五人的帧
ORIGINAL_REV = "2e4acfa1219e8bde2a52e312708832a3c72e4493"
MODULES = {m.SLUG: m for m in (otto, ernst, ali, pietro, catalina)}
DIRECTIONS = ("down", "left", "right", "up")


def _rgba(data: bytes) -> np.ndarray:
    return np.array(Image.open(io.BytesIO(data)).convert("RGBA"))


def idle_from_rev(slug: str, rev: str = ORIGINAL_REV) -> dict[str, np.ndarray]:
    """从 git 历史里该角色的 .nkp 读四方向待机帧（git cat-file --filters 走 LFS 取出包本体）。"""
    sys.path.insert(0, str(ROOT / "tools/pack"))
    import nkp  # noqa: PLC0415

    path = f"content/art/hd2d/characters/{slug}.nkp"
    data = subprocess.run(
        ["git", "-C", str(ROOT), "cat-file", "--filters", f"{rev}:{path}"],
        check=True,
        capture_output=True,
    ).stdout
    pack = nkp.Pack(path, data)
    return {d: _rgba(pack.read(f"idle/{d}/frame_000.png")) for d in DIRECTIONS}


def idle_from_dir(folder: Path) -> dict[str, np.ndarray]:
    return {d: _rgba((folder / d / "frame_000.png").read_bytes()) for d in DIRECTIONS}


def build(
    slug: str, idle: dict[str, np.ndarray], folds: bool = True
) -> dict[str, list[np.ndarray]]:
    module = MODULES[slug]
    if slug in ("ali", "pietro"):
        return module.build(idle, folds=folds)
    return module.build(idle)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--slug", required=True, choices=[*MODULES, "all"])
    parser.add_argument(
        "--out",
        required=True,
        type=Path,
        help="单人：输出目录；all：其下每人一个子目录",
    )
    parser.add_argument("--rev", default=ORIGINAL_REV, help="读原帧 .nkp 的提交")
    parser.add_argument(
        "--idle-dir", type=Path, help="改从散放目录读原待机帧（只用于单人）"
    )
    parser.add_argument("--sheet", type=Path, help="单人：出一张预览图")
    parser.add_argument(
        "--no-folds",
        action="store_true",
        help="阿里、皮耶特罗背面只在 idle 与 walk 第 0、3 帧用褶线印章（试验成品 v6，核对用）",
    )
    args = parser.parse_args(argv)
    slugs = list(MODULES) if args.slug == "all" else [args.slug]
    for slug in slugs:
        idle = (
            idle_from_dir(args.idle_dir)
            if args.idle_dir
            else idle_from_rev(slug, args.rev)
        )
        frames = build(slug, idle, folds=not args.no_folds)
        out = args.out / slug if args.slug == "all" else args.out
        build_frames.save(frames, out)
        if args.sheet and args.slug != "all":
            build_frames.sheet(frames, args.sheet)
        print(f"WALK_REDO_BUILT slug={slug} out={out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
