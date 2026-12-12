"""中文国家链独立数值转录；合成输入，不是原机执行或完整月份回放。"""

import argparse
import hashlib
import json
import struct
from pathlib import Path

SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"


def signed(value):
    return (value + 32768) % 65536 - 32768


def trunc(value, denominator):
    return abs(value) // abs(denominator) * (-1 if value * denominator < 0 else 1)


def target_vectors():
    rows = []
    for seed in [42, 123456789, 4294967295]:
        for nation in range(7):
            for friendship in [0, 100, 200]:
                for profits in [[100] * 7, [0, 500, 1000, -1, 32767, -32768, 100]]:
                    relations = [30, 40, 50, 60, 70, 80, 90]
                    best, target = (0, 0) if nation == 6 else (65535, 7)
                    for candidate in range(6 if nation == 6 else 7):
                        if candidate == nation:
                            continue
                        score = (
                            ((100 - relations[candidate]) * signed(profits[candidate]))
                            if nation == 6
                            else trunc(
                                relations[candidate] * signed(profits[candidate]), 100
                            )
                        ) % 65536
                        if (score > best) if nation == 6 else (score < best):
                            best, target = score, candidate
                    bound = 50 if nation == 6 else 180 - 179
                    after = (seed * 0x41C64E6D + 0x3039) % 2**32
                    roll = ((after >> 16) & 32767) % bound
                    if roll + 100 < abs(signed(200 - friendship)):
                        target = 7
                    rows.append(
                        dict(
                            seed=seed,
                            nation=nation,
                            friendship=friendship,
                            profits=profits,
                            relations=relations,
                            target=target,
                            after=after,
                        )
                    )
    return rows


def regeneration_vectors():
    rows = []
    for seed in [42, 123456789, 4294967295]:
        for old_nav, old_battle in [(0, 0), (20, 30), (100, 100)]:
            current, bounds = seed, []

            def roll(n):
                nonlocal current
                current = (current * 0x41C64E6D + 0x3039) % 2**32
                bounds.append(n)
                return ((current >> 16) & 32767) % n

            first, last, age = roll(16), roll(16), roll(16) + 20
            attributes = [roll(35) + 60 for _ in range(8)]
            nav = min(100, max(roll(5) + 8, old_nav + roll(4) + 2))
            battle = min(100, max(roll(5) + 8, old_battle + roll(4) + 2))
            personality, skills, portrait = (
                roll(16) * 16 + 2,
                roll(16),
                roll(0x3FFF) | 0xC000,
            )
            rows.append(
                dict(
                    seed=seed,
                    old_nav=old_nav,
                    old_battle=old_battle,
                    first=first,
                    last=last,
                    age=age,
                    attributes=attributes,
                    nav=nav,
                    battle=battle,
                    personality=personality,
                    skills=skills,
                    portrait=portrait,
                    bounds=bounds,
                    after=current,
                )
            )
    return rows


def build(raw):
    table = list(raw[0x4774E : 0x4774E + 36])
    classes = []
    for relation in [0, 40, 80]:
        for own, other in [(500, 100), (100, 500), (150, 100), (100, 150)]:
            power = (
                0
                if trunc(own, 2) > other
                else 1
                if trunc(other, 2) > own
                else 2
                if own > other
                else 3
            )
            for flags in [32, 16, 0]:
                group = 0 if flags & 32 else 1 if flags & 16 else 2
                code = table[(4 * ((relation + 9) // 40) + power) * 3 + group]
                for seed in [42, 123456789, 4294967295]:
                    bound = {7: 100, 8: 100, 9: 20, 10: 10}.get(code, 0)
                    after = (seed * 0x41C64E6D + 0x3039) % 2**32 if bound else seed
                    roll = ((after >> 16) & 32767) % bound if bound else 0
                    result = code
                    if code == 7:
                        result = 3 if roll < relation else 0
                    elif code == 8:
                        result = 2 if roll > relation else 0
                    elif code in (9, 10):
                        result = 2 if roll + 30 > relation else 0
                    classes.append(
                        dict(
                            relation=relation,
                            own=own,
                            other=other,
                            flags=flags,
                            seed=seed,
                            after=after,
                            bound=bound,
                            result=result,
                        )
                    )
    aid = []
    for friend in [0, 69, 70, 129, 130, 255]:
        for rank in [0, 9, 255]:
            for profit in [0, 2999, 4000, 32767, 32768, 65535]:
                old = [250, 253, 7, 254]
                result = old.copy()
                if friend < 70:
                    result = [0, 0, -1, 0]
                elif friend >= 130:
                    value = rank * signed(profit)
                    count = trunc(value, 4000) % 65536
                    result = [
                        min(100, (250 + trunc(value, 3000)) % 256),
                        min(100, (253 + trunc(value, 1000)) % 256),
                        min(7, count),
                        (254 + min(10, count)) % 256,
                    ]
                aid.append(
                    dict(
                        friend=friend, rank=rank, profit=profit, old=old, result=result
                    )
                )
    return dict(
        source_sha256=SHA,
        source="MAIN.EXE:1D1CF-1D438;1DBF6-1DCC8",
        evidence_kind="synthetic_independent_contract_transcription",
        diplomacy_table=table,
        upgrade_table=list(raw[0x477F0:0x477F4]),
        upgrade_vectors=[
            dict(
                kind=k,
                rank=r,
                slot=49 + ((raw[0x477F0 + k] >> ((4 * (r // 5)) & 31)) & 15),
            )
            for k in range(4)
            for r in range(256)
        ],
        target_vectors=target_vectors(),
        regeneration_vectors=regeneration_vectors(),
        profit_divisors=list(raw[0x4772A:0x47732]),
        classifications=classes,
        aid=aid,
        refill_tables=[
            list(struct.unpack_from("<21H", raw, at))
            for at in [0x47772, 0x4779C, 0x477C6]
        ],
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
