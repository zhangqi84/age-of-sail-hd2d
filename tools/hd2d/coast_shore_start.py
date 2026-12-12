"""RC-450：量海战整张海岸绘制图的“岸边特征起点”（格），写进各区 content/art/hd2d/battle/coast/{biome}/manifest.json。

版式约定（docs/art/hd2d-battle-coast-paintings.md §5）：对齐线（东图 x=384、西图 x=1664、北图 y=900、南图 y=124）
外侧是由深到浅的浅水与浪。北欧、东亚等部分图海水是一整片平色，岸边从对齐线上甚至线内才开始；着色器淡入段
取到的是平色深海，与海面着色器的浅水在规则岸线上接成一条直线。记了 shore_start_cells 的图，运行时把海侧透明度
淡入段往陆侧加宽 clamp(起点 − 0.1, 0, 0.6) 格（BattleCoastPaint.shore_fade），只淡掉起点以外的平色海水，淡入终点
不越过礁石或崖脚的起点；礁石、房屋、陆地取图一概不动。

量法：沿离岸方向取整列（东西图）或整行（南北图）的平均色，远海色取离岸 −2.5 格（东西）/ −1.6 格（南北）；
从 −2 格起每 1/8 格往内陆走，第一处与远海色任一通道相差超过 22 的位置记为“岸边特征起点” start。
start 在对齐线外不足 0.5 格（start > −0.5）即对齐线外没有画浅水渐变，记 shore_start_cells: start；其余图不记。

用法：
    python3 tools/hd2d/coast_shore_start.py           # 量取并写回各 manifest（只改 shore_start_cells 字段）
    python3 tools/hd2d/coast_shore_start.py --check   # 只核对 manifest 与量取结果一致，不一致退出 1
    python3 tools/hd2d/coast_shore_start.py --list    # 列出每张图的 start 与是否记录
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
COAST = ROOT / "content/art/hd2d/battle/coast"
FIELD = "shore_start_cells"
THRESHOLD = 22.0
LIMIT = -0.5
STEP = 0.125


def _line(img: np.ndarray, direction: str, a: float) -> np.ndarray:
    """离岸 a 格（正向内陆）处整列 / 整行的平均色。"""
    if direction == "east":
        return img[:, int(np.clip(384 + a * 128, 0, 2047))].mean(0)
    if direction == "west":
        return img[:, int(np.clip(1664 - a * 128, 0, 2047))].mean(0)
    if direction == "north":
        return img[int(np.clip(900 - a * 72, 0, 1023))].mean(0)
    return img[int(np.clip(124 + a * 72, 0, 1023))].mean(0)


def measure(path: Path, direction: str) -> float | None:
    img = np.asarray(Image.open(path).convert("RGB")).astype(float)
    far = _line(img, direction, -1.6 if direction in ("north", "south") else -2.5)
    for i in range(-16, 41):
        a = i * STEP
        if np.abs(_line(img, direction, a) - far).max() > THRESHOLD:
            return a
    return None


def flat(start: float | None) -> bool:
    return start is None or start > LIMIT


def results() -> dict[Path, dict[str, tuple[float | None, bool]]]:
    out: dict[Path, dict[str, tuple[float | None, bool]]] = {}
    for manifest in sorted(COAST.glob("*/manifest.json")):
        doc = json.loads(manifest.read_text(encoding="utf-8"))
        rows: dict[str, tuple[float | None, bool]] = {}
        for key, row in sorted(doc["assets"].items()):
            start = measure(manifest.parent / row["file"], row["direction"])
            rows[key] = (start, flat(start))
        out[manifest] = rows
    return out


def main(argv: list[str]) -> int:
    found = results()
    if "--list" in argv:
        for manifest, rows in found.items():
            for key, (start, is_flat) in rows.items():
                mark = "  记录" if is_flat else ""
                print(f"{manifest.parent.name}/{key}: start={start}{mark}")
        return 0
    stale: list[str] = []
    for manifest, rows in found.items():
        text = manifest.read_text(encoding="utf-8")
        doc = json.loads(text)
        for key, (start, is_flat) in rows.items():
            row = doc["assets"][key]
            row.pop("flat_sea", None)
            if is_flat:
                row[FIELD] = start if start is not None else 0.0
            else:
                row.pop(FIELD, None)
        new_text = json.dumps(doc, ensure_ascii=False, indent=2) + "\n"
        if new_text != text:
            stale.append(manifest.relative_to(ROOT).as_posix())
            if "--check" not in argv:
                manifest.write_text(new_text, encoding="utf-8")
    if "--check" in argv:
        if stale:
            print(
                "岸边特征起点与量取结果不符，请运行 tools/hd2d/coast_shore_start.py："
                + "、".join(stale)
            )
            return 1
        return 0
    for name in stale:
        print("已写入 " + name)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
