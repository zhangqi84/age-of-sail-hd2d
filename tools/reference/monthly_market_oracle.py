"""独立月行情算例：不导入Godot/项目实现。

规则出处：economy-facilities/dos-v1/economy/static/instructions.txt
EN 1CBA2–1CBD2：港口0..99、类别0..9依次R5+1，>50减，否则加。
主LCG：state-catalog/dos-v1/rng/rng-contract.json algorithm_families。
默认种子0和交替50/51是显式测试输入，不声称是原版初始化。
复现：python tools/reference/monthly_market_oracle.py --seed 0
"""

import argparse
import json


def generate(seed: int, rates: list[int]) -> dict:
    """用Python无界整数逐步截断计算期望，返回每次种子和R5。"""
    draws = []
    after = []
    for rate in rates:
        seed = (seed * 1103515245 + 12345) % (2**32)
        value = ((seed // 65536) % 32768) % 5
        draws.append({"seed": seed, "r5": value})
        after.append(rate + (-1 if rate > 50 else 1) * (value + 1))
    return {"rates": after, "draws": draws, "final_seed": seed}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=lambda value: int(value, 0), default=0)
    parser.add_argument("--rates", type=int, nargs=10, default=[50, 51] * 5)
    args = parser.parse_args()
    print(json.dumps(generate(args.seed, args.rates), indent=2))


if __name__ == "__main__":
    main()
