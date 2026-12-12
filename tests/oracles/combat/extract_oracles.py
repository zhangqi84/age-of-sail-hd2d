"""#72/#73：只读来源，导出数值/ID/SHA；不执行原程序或既有探针。"""

import argparse
import hashlib
import json
import struct
from pathlib import Path

ZH_SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"
WIN_SHA = "6c2739bb452178416472a61940ac67f672e7d8e6a1b6f1d8c25d67cafd60beaf"
SOURCES = {
    "first-round": "ff70b0c15426c9feb7e3821d5576223d7841de37ff4c7d0d08dfb0be3e9d1224",
    "multiround": "c6447e235bef13d7bda2685a1718534f9133f9097a0fdcfebb2616027d4d7731",
    "deployment": "50f6b64a256daef8f813f1f972b0d104c49279fc6af96160e96a56caa8d8874d",
}


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def next_rng(seed, bound):
    if bound == 0:
        return seed, 0
    value = (seed * 0x41C64E6D + 0x3039) & 0xFFFFFFFF
    return value, ((value >> 16) & 32767) % bound


def coast(mask):
    """中文13E77..13FDC经全256分支核对；四个单斜邻与英文不同。"""
    groups = [
        [208, 212, 240, 244],
        [64, 96, 192, 224],
        [104, 105, 232, 233],
        [16, 20, 144, 148],
        [8, 9, 40, 41],
        [22, 23, 150, 151],
        [2, 3, 6, 7],
        [1, 4, 11, 15, 32, 43, 47, 128],
    ]
    return next((0x85 + i for i, group in enumerate(groups) if mask in group), 0x84)


def terrain(samples, seed):
    """中文14005..14222合同的独立Python算例，不宣称原程序执行观测。"""
    classes = [value >= 0x34 for value in samples] + [False]
    grid = [[1] * 52 for _ in range(48)]
    for y in range(48):
        for x in range(2, 50):
            grid[y][x] = 132 if classes[(y // 8) * 6 + (x - 2) // 8] else 1
    draws = 0
    for row in range(6):
        for column in range(6):
            if classes[row * 6 + column]:
                continue
            for y in range(max(row * 8 - 4, 0), min(row * 8 + 12, 48)):
                for x in range(
                    max(column * 8 - 4, 0) + 2, min(column * 8 + 12, 48) + 2
                ):
                    value = 1
                    if classes[y // 8 * 6 + x // 8]:
                        seed, roll = next_rng(seed, 2)
                        draws += 1
                        value = 1 - roll
                    grid[y][x] = value
    for row in grid:
        row[:2] = [row[2]] * 2
        row[50:] = [row[49]] * 2
    for y in range(48):
        for x in range(52):
            if not grid[y][x] & 128:
                continue
            bits = []
            for dy in [-1, 0, 1]:
                for dx in [-1, 0, 1]:
                    if dx or dy:
                        bits.append(
                            not grid[min(47, max(0, y + dy))][min(51, max(0, x + dx))]
                            & 128
                        )
            mask = sum(int(bit) << (7 - i) for i, bit in enumerate(bits))
            grid[y][x] = coast(mask)
    return {
        "seed_after": seed,
        "draws": draws,
        "tiles": [cell for row in grid for cell in row],
    }


def extract_rng(root):
    docs = {}
    for family, expected in SOURCES.items():
        raw = (root / f"parallel-combat-{family}-probes.json").read_bytes()
        if digest(raw) != expected:
            raise ValueError(f"来源SHA不匹配：{family}")
        docs[family] = json.loads(raw)
        if docs[family]["source_sha256"] != WIN_SHA:
            raise ValueError("原PE来源不匹配")
    cases = []
    for family in ["first-round", "multiround"]:
        for case in docs[family]["cases"]:
            if case.get("mode") != "fight" or case["active"] not in [8, 9]:
                continue
            matched = [
                d
                for d in docs["deployment"]["cases"]
                if (d["mode"], d["active"], d["seed"], d["tick"])
                == ("fight", case["active"], case["seed"], 30)
            ]
            if len(matched) != 1:
                raise ValueError("部署前缀不是唯一匹配")
            prefix = matched[0]["rng"]
            if case["rng"][: len(prefix)] != prefix:
                raise ValueError("原观测部署前缀不一致")
            trace = case["rng"][len(prefix) :]
            seed = matched[0]["final_seed"]
            start = seed
            rows = []
            for event in trace:
                if event["n"] < 2 or event["seed"] != seed:
                    raise ValueError("本段含版本差异边界或随机链断裂")
                after, value = next_rng(seed, event["n"])
                rows.append(
                    {
                        "bound": event["n"],
                        "before": seed,
                        "after": after,
                        "value": value,
                    }
                )
                seed = after
            if seed != case["final_seed"]:
                raise ValueError("末seed未闭合")
            cases.append(
                {
                    "id": f"WIN:{family}:{case['active']}:{case['seed']}",
                    "initial_seed": start,
                    "final_seed": seed,
                    "draws": rows,
                }
            )
    return {
        "source_sha256": WIN_SHA,
        "evidence_sha256": SOURCES,
        "scope": "原冻结bound和before观测；value按已核LCG派生并核下一seed；仅随机链非完整AI回放",
        "cases": cases,
    }


def effect_table(raw, table_offset, count):
    """读取near跳表，再从各叶mov byte [bp-1],imm读取掩码；非抄写掩码数组。"""
    targets = [0x5200 + value for value in struct.unpack_from(f"<{count}H", raw, table_offset)]
    masks = []
    for target in targets:
        if raw[target:target + 3] != bytes.fromhex("c646ff"):
            raise ValueError(f"附损跳表叶不是预期字节写入：{target:X}")
        masks.append(raw[target + 3])
    return {"table_offset": table_offset, "targets": targets, "masks": masks}


def observed_cannon_subpaths(vectors):
    """只复用真实连续bound子链；公式初态明确为合成，不推测原回合初态。"""
    paths = []
    for case in vectors["cases"]:
        draws = case["draws"]
        for index in range(len(draws) - 3):
            window = draws[index:index + 4]
            if [d["bound"] for d in window] != [35, 5, 5, 3] or window[2]["value"] == 0:
                continue
            paths.append({"source_case": case["id"], "draw_index": index,
                          "draws": window, "initial_seed": window[0]["before"],
                          "final_seed": window[-1]["after"], "damage": 1,
                          "target_crew": 100 - window[3]["value"]})
    if not any(p["source_case"].endswith(":42") for p in paths) or not any(
        p["source_case"].endswith(":7") for p in paths
    ):
        raise ValueError("未找到两个冻结种子的自洽炮击子链")
    return {"kind": "observed_rng_segment_with_explicit_synthetic_damage_inputs",
            "requested_25_10_5_3": "absent_from_all_eight_retained_chains",
            "inputs": {"crew": 2, "combat_share": 100, "cannons": 2,
                       "firepower": 1, "leadership": 100, "battle_level": 100,
                       "swordplay": 70, "own_battle_level": 10, "gunnery": True},
            "cases": paths}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--evidence-dir", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args()
    raw = args.source.read_bytes()
    if digest(raw) != ZH_SHA:
        raise ValueError("中文MAIN SHA不匹配")
    if args.output_dir.exists() and any(args.output_dir.iterdir()):
        raise ValueError("输出目录必须为空，不能覆盖冻结证据")
    tables = {
        "source_sha256": ZH_SHA,
        "ranges": list(struct.unpack_from("<8H", raw, 0x3DB3C)),
        "strengths": list(struct.unpack_from("<8H", raw, 0x3DB4C)),
        "kind": "static_numeric_tables_except_explicitly_derived_fields",
        "neighbors": [list(row) for row in struct.iter_unpack("<3h", raw[0x46F56:0x46F7A])],
        "neighbors_offset": 0x46F56,
        "r19": effect_table(raw, 0x13982, 19),
        "r7": effect_table(raw, 0x139EA, 7),
        "ai16": {"table_offset": 0x45FE6,
                 "pointer_kind": "far16_offset_segment",
                 "targets": [0x5200 + segment * 16 + ip for ip, segment in
                             struct.iter_unpack("<HH", raw[0x45FE6:0x46026])]},
        "wind": {"kind": "formula_derived_not_static_table", "weights": [i + 1 if i <= 3 else 7 - i for i in range(6)],
                 "function_start": 0x14222, "function_end_exclusive": 0x1428A,
                 "strength_roll": 0x14229, "strength_write": 0x1422E,
                 "direction_roll": 0x14236, "direction_multiply": 0x1423C,
                 "direction_divide": 0x14243, "direction_write": 0x14247,
                 "weights_write": 0x1427B,
                 "function_sha256": digest(raw[0x14222:0x1428A]),
                 "formula": "strength=1+R8; direction=(R8*5)//7; weights[(direction+i)%6]=i+1 if i<=3 else 7-i"},
    }
    mixed = []
    for seed in [42, 7]:
        samples = [0x34 if (i % 6 + i // 6) % 3 == 0 else 0x33 for i in range(36)]
        mixed.append(
            {
                "id": f"ZH:CONTRACT:TERRAIN:{seed}",
                "source_sha256": ZH_SHA,
                "seed": seed,
                "samples": samples,
                **terrain(samples, seed),
            }
        )
    vectors = extract_rng(args.evidence_dir)
    tables["cannon_subpaths"] = observed_cannon_subpaths(vectors)
    outputs = {
        "zh_tables.json": tables,
        "rng_vectors.json": vectors,
        "mixed_terrain.json": {
            "kind": "独立合同算例，非原指令执行观测",
            "cases": mixed,
        },
    }
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for name, value in outputs.items():
        (args.output_dir / name).write_text(
            json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )


if __name__ == "__main__":
    main()
