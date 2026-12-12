"""生成 content/hd2d/port_sizes.json：港口 → 海上港镇档位（hd2d.md §11.4 V3，草稿待主导审定）。

档位只管海上视图里港镇标记与模型的大小，不影响任何规则。依据是原版开局的港口经济
（内容构建产物 initial_state.json 的 ports：commerce 商业值 + industry 工业值）：
- 合计 ≥ LARGE_MIN 为 large（大港，约前两成，如里斯本、塞维利亚）；
- 合计 < SMALL_MIN 为 small（小港，约后三成）；
- 其余为 medium（中港）；
- 港口表里有、开局经济里没有的港为 supply（补给港：只能补给，没有交易所等设施）。
投资会改变商业值与工业值，档位只按开局值定一次，游戏中不变。
用法：python3 tools/hd2d/build_port_sizes.py --data <内容目录>
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "content/hd2d/port_sizes.json"
LARGE_MIN = 1000
SMALL_MIN = 300
SIZES = ["supply", "small", "medium", "large"]


def size(economy: dict | None) -> str:
    if economy is None:
        return "supply"
    total = economy["commerce"] + economy["industry"]
    if total >= LARGE_MIN:
        return "large"
    return "small" if total < SMALL_MIN else "medium"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, type=Path)
    args = parser.parse_args()
    ports = json.loads((args.data / "tables/ports.json").read_text(encoding="utf-8"))[
        "entries"
    ]
    state = json.loads((args.data / "initial_state.json").read_text(encoding="utf-8"))
    economy = {row["id"]: row for row in state["ports"]}
    rows = sorted(ports, key=lambda row: row["id"])
    result = {
        "schema": 1,
        "note": (
            "港口 → 海上港镇档位（hd2d.md 第 11.4 节 V3，草稿待主导审定）。由 tools/hd2d/build_port_sizes.py 生成："
            f"按原版开局商业值 + 工业值分档，≥ {LARGE_MIN} 为 large，< {SMALL_MIN} 为 small，其余 medium；"
            "开局经济里没有的港为 supply（补给港）。只管海上标记与港镇模型的大小，不影响规则；投资后不重新分档。"
        ),
        "sizes": SIZES,
        "ports": {port["key"]: size(economy.get(port["id"])) for port in rows},
    }
    OUT.write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    counts = {name: list(result["ports"].values()).count(name) for name in SIZES}
    print(f"PORT_SIZES ports={len(result['ports'])} {counts}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
