"""中文1751F..17690独立算术转录；合成输入，不称原机运行。"""
import argparse
import hashlib
import struct
import json
from pathlib import Path
from extract_oracles import next_rng, ZH_SHA


def signed(v):
    return (v + 32768) % 65536 - 32768


def trunc(v, d):
    return abs(v) // d * (-1 if v < 0 else 1)


def build():
    cases = []
    for i in range(36):
        a, d, pa, pd = i % 3, (i // 3) % 3, (i // 9) % 3, i % 3
        sword, level = (27 + i * 7) % 101, (9 + i * 11) % 101
        weapon, armor, family = [0, 15, 30, 40][i % 4], [0, 20, 40, 70][i % 4], i % 4
        defender_level = i % 25
        base = sword // 2 + trunc(signed(sword * level), 50)
        scale = (25 * a + (50 if weapon else 0) + (weapon if family == a + 1 else 0)) & 65535
        attack = (((((base + weapon) & 65535) * (4 - pa)) & 65535) >> 2) * scale & 65535
        attack //= 100
        defense = (5 * (2 - d) + armor + min(defender_level, 20)) & 65535
        threshold = ((2 * d + 5) * 2 * (4 - pd) - (armor >> 1)) & 65535
        seed = 42 + i
        mid, bonus = next_rng(seed, level >> 1)
        finish, roll = next_rng(mid, 100)
        ordinary = trunc(signed((100 - defense) * attack), 100)
        damage = (min(ordinary, 50) + bonus) & 65535
        if threshold >= roll:
            damage = 0
        cases.append(dict(sword=sword, level=level, weapon=weapon, armor=armor,
                          family=family, defender_level=defender_level, action=a,
                          defense_action=d, previous=pa, defense_previous=pd,
                          seed=seed, seed_after=finish, damage=damage))
    return dict(source_sha256=ZH_SHA, source='MAIN.EXE:1751F-17690',
                evidence_kind='synthetic_independent_contract_transcription', cases=cases)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--source', required=True, type=Path)
    parser.add_argument('--out', required=True, type=Path)
    args = parser.parse_args()
    raw = args.source.read_bytes()
    if hashlib.sha256(raw).hexdigest() != ZH_SHA:
        raise ValueError("source SHA mismatch")
    output = build()
    output["npc_weapons"] = [raw[0x17698 + 4 * i + 3] for i in range(6)]
    output["npc_armors"] = [raw[0x176B3], raw[0x176B7], raw[0x176B9], raw[0x176B9]]
    output["attack_text_offsets"] = [0x3D350 + x for x in struct.unpack_from("<3H", raw, 0x3D350 + 0xA086)]
    output["defense_text_offsets"] = [0x3D350 + x for x in struct.unpack_from("<3H", raw, 0x3D350 + 0xA0BA)]
    output["items"] = [dict(id=i, rating=raw[0x3D350+0x8248+20*i+18],
                            category=raw[0x3D350+0x8248+20*i+19] & 15) for i in range(100)]
    with args.out.open('x', encoding='utf-8') as stream:
        json.dump(output, stream, ensure_ascii=False, indent=2)
        stream.write('\n')
