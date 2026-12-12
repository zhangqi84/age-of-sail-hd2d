"""#106 中文1BB49/1BA54：独立数值参考；不读取GDScript，不运行原游戏。"""

import argparse
import json
from pathlib import Path
from tools.reference.rng import step

SOURCE_SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"


def generate(seed: int) -> dict:
    state = seed
    draws = []

    def roll(bound: int) -> int:
        nonlocal state
        state, value = step("main", state, bound)
        draws.append({"bound": bound, "value": value, "after": state})
        return value

    luck = roll(101)
    excluded = [True] * 98
    selected = 0
    while selected < 50:
        item = roll(98)
        if excluded[item]:
            excluded[item] = False
            selected += 1
    content = [0] * 98
    maps = []
    while len(maps) < 10:
        item = roll(98)
        if excluded[item] and content[item] < 90:
            content[item] = 90 + len(maps)
            maps.append(item)
    return dict(
        seed=seed,
        luck=luck,
        draws=draws,
        excluded=excluded,
        content=content,
        maps=maps,
        final_seed=state,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    result = {
        "source_sha256": SOURCE_SHA,
        "source": "CH1BB49/1BA54",
        "scope": "numeric reference, zero-content template; not original runtime replay",
        "vectors": [generate(seed) for seed in [0, 1, 12345, 0xFFFFFFFF]],
    }
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(
        json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main()
