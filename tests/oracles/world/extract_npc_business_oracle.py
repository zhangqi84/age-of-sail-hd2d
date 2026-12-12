"""中文NPC经济/自动战数值转录，合成输入，不是原机历史回放。"""

import argparse
import hashlib
import json
import struct
from pathlib import Path

SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"


def signed(n):
    return (n + 32768) % 65536 - 32768


def trunc(a, b):
    return abs(a) // abs(b) * (-1 if a * b < 0 else 1)


def build(raw):
    # 独立从已锁中文指令立即数读取，不导出指令字节。
    addresses = {
        "cargo_divisor": 0x1FB02,
        "cargo_cap": 0x1FB0E,
        "money_divisor": 0x1FB2E,
        "money_cap": 0x1FB3B,
        "quantity_cap": 0x39202,
        "rate_base": 0x391A9,
    }
    constants = {k: struct.unpack_from("<H", raw, at)[0] for k, at in addresses.items()}
    loot = []
    for ca in [-32768, -1, 0, 999, 1000, 1001, 32767]:
        for cb in [-32768, -1, 0, 4, 5, 100, 32767]:
            for ma, mb in [(0, 100), (59999, 65535), (60000, 4), (65535, 65535)]:
                q, money = (
                    trunc(cb, constants["cargo_divisor"]),
                    mb // constants["money_divisor"],
                )
                loot.append(
                    dict(
                        before=[ca, cb, ma, mb],
                        after=[
                            signed(
                                ca
                                + min(q % 65536, (constants["cargo_cap"] - ca) % 65536)
                            ),
                            signed(cb - q),
                            (ma + min(money, (constants["money_cap"] - ma) % 65536))
                            % 65536,
                            (mb - money) % 65536,
                        ],
                    )
                )
    trade = []
    for cash in [0, 1, 100, 65535]:
        for rate in [0, 50, 100, 255]:
            for base in [-32768, -1, 1, 100, 32767]:
                price = trunc(base * (rate + constants["rate_base"]), 100)
                if price == 0:
                    continue
                for roll in [0, 2]:
                    after = [cash, -1, 0, rate]
                    buys = cash * 100 >= price
                    if buys:
                        quantity = min(
                            constants["quantity_cap"], trunc(cash * 100, price) % 65536
                        )
                        after = [
                            (cash + trunc(quantity * price, -100)) % 65536,
                            10,
                            quantity,
                            (rate + min((100 - rate) % 65536, roll + 3)) % 256,
                        ]
                    trade.append(
                        dict(
                            cash=cash,
                            rate=rate,
                            base=base,
                            roll=roll,
                            buys=buys,
                            after=after,
                        )
                    )
    return dict(
        source_sha256=SHA,
        source="MAIN.EXE:39148..39276;1FABD..1FB45",
        evidence_kind="synthetic_independent_contract_transcription",
        immediate_offsets=addresses,
        constants=constants,
        loot=loot,
        trade=trade,
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    source = args.source.read_bytes()
    if hashlib.sha256(source).hexdigest() != SHA:
        raise ValueError("中文原件SHA不符")
    with args.out.open("x", encoding="utf-8") as stream:
        json.dump(build(source), stream, ensure_ascii=False, indent=2)
        stream.write("\n")
