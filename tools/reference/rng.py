"""K01 F-2：直接按 DOS 随机合同生成独立算例，不读取 GDScript。"""

import argparse
import hashlib
import json
from pathlib import Path

# rng-contract.json 两个游戏随机族；不包含表现或音效随机。
FAMILIES = {"main": (0x41C64E6D, 0x3039, 16), "story": (0x5D588B65, 1, 8)}
CONTRACT_SHA = "4e7d19b20b5c4f5825aca0a7fc7d7e66af13adacc284d0fcfe33e2d4b950514f"
VECTORS_SHA = "9c38b0c68dae7f23da7ea8092f39dcc25a4fe8d821b7dfd3cd73415e02184973"


def step(source: str, state: int, bound: int) -> tuple[int, int]:
    """无符号16位输入；零上界不消耗；用 Python 无限精度整数独立求模。"""
    bound %= 2**16
    state %= 2**32
    if bound == 0:
        return state, 0
    multiplier, increment, shift = FAMILIES[source]
    state = (state * multiplier + increment) % 2**32
    return state, ((state // 2**shift) % 2**15) % bound


def generate(source: str, seed: int, count: int) -> dict:
    bounds = [0, 1, 2, 3, 100, 32767, 32768, 65535, 65536, -1]
    state = seed
    events = []
    for index in range(count):
        bound = bounds[index % len(bounds)]
        before = state
        state, value = step(source, state, bound)
        events.append(
            {"before": before, "after": state, "bound": bound, "value": value}
        )
    return {
        "source": source,
        "seed": seed,
        "contract_sha256": CONTRACT_SHA,
        "count": count,
        "events": events,
    }


def verify_research(research: Path) -> int:
    base = research / "state-catalog/dos-v1/rng"
    for name, digest in [
        ("rng-contract.json", CONTRACT_SHA),
        ("math-reference-vectors.json", VECTORS_SHA),
    ]:
        if hashlib.sha256((base / name).read_bytes()).hexdigest() != digest:
            raise ValueError(f"研究 SHA 不一致：{name}")
    vectors = json.loads(
        (base / "math-reference-vectors.json").read_text(encoding="utf-8")
    )
    checked = 0
    for vector in vectors["vectors"]:
        source = "main" if vector["family"] == "LCG41C64E6D" else "story"
        if step(source, vector["seed"], vector["bound_u16"]) != (
            vector["post_state"],
            vector["result"],
        ):
            raise ValueError("参考算法与研究边界算例不一致")
        checked += 1
    for sequence in vectors["sequences"]:
        source = "main" if sequence["family"] == "LCG41C64E6D" else "story"
        for event in sequence["events"]:
            if step(source, event["before"], event["bound"]) != (
                event["after"],
                event["value"],
            ):
                raise ValueError("参考算法与研究算例不一致")
            checked += 1
    return checked


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--research", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    checked = verify_research(args.research)
    args.out.mkdir(parents=True, exist_ok=True)
    # main BSS 初值0；story 文件初值1。剧情实际分发会另行重设，非通用新游戏初态。
    for source, seed in [("main", 0), ("story", 1)]:
        result = generate(source, seed, 1200)
        (args.out / f"rng_{source}.json").write_text(
            json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
            encoding="utf-8",
        )
    print(f"研究算例核对 {checked} 项；两种算法各生成1200项。")


if __name__ == "__main__":
    main()
