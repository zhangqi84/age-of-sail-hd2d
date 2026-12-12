"""批量用 PixelLab 为城市 NPC 生成走路（#284）：以各路人同方向的待机成品帧为起始帧。

用法：python3 tools/art/pixellab/batch_walk.py <方向 left|down|up> [<区>/<角色> …]   不给角色时为 9 区全部走动路人
输出 art_source/hd2d/npc/pixellab/<区>/<角色>/walk_<方向>/frame_000.png 起（frame_000 是起始帧本身，frame_008 回到起始姿势）。已有输出的跳过。
起始、结束帧都用待机帧，生成首尾闭合的走路循环；open_walk_* 是第一轮不闭合的结果，仅作记录。
"""

from __future__ import annotations

import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
REGIONS = [
    "south_europe",
    "north_europe",
    "islamic",
    "americas",
    "africa",
    "southeast_asia",
    "china",
    "japan",
    "india",
]
ACTION = {
    "left": "walking to the left, side view, one complete walk cycle that returns to the starting pose, legs stepping forward and back, arms swinging",
    "down": "walking toward the viewer, front view, a calm normal walk: the left and right feet take turns stepping, feet stay close to the ground, no hopping, head stays level, body not swaying sideways; the left and right arms take turns swinging slightly forward and back, each arm moving opposite to the leg on the same side; one complete walk cycle that returns to the starting pose",
    "up": "walking away from the viewer, back view, a calm normal walk: the left and right feet take turns stepping, feet stay close to the ground, no hopping, head stays level, body not swaying sideways; the left and right arms take turns swinging slightly forward and back, each arm moving opposite to the leg on the same side; one complete walk cycle that returns to the starting pose",
}


def run(d: str, reg_role: str) -> str:
    reg, role = reg_role.split("/")
    out = REPO / f"art_source/hd2d/npc/pixellab/{reg}/{role}/walk_{d}"
    if (out / "request.json").exists():
        return f"跳过 {reg_role}"
    first = REPO / f"content/art/hd2d/npc/{reg}/{role}/idle/{d}/frame_000.png"
    # 起始帧与结束帧都用待机帧：一次生成首尾闭合的循环（用户 2026-10-19 指出循环接缝跳变；每段 2 次额度）
    r = subprocess.run(
        [
            sys.executable,
            str(REPO / "tools/art/pixellab/animate.py"),
            str(first),
            str(out),
            "--action",
            ACTION[d],
            "--last",
            str(first),
        ],
        capture_output=True,
        text=True,
    )
    return f"{reg_role}：{(r.stdout or r.stderr).strip()[-200:]}"


def main() -> int:
    d = sys.argv[1]
    targets = sys.argv[2:] or [
        f"{g}/{r}" for g in REGIONS for r in ("walker_a", "walker_b")
    ]
    with ThreadPoolExecutor(3) as ex:
        for msg in ex.map(lambda t: run(d, t), targets):
            print(msg, flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
