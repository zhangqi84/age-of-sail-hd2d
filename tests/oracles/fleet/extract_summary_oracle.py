"""#98 FL-5 独立公式向量提取器；非原版运行 oracle，不导入实现代码。"""

import argparse
import hashlib
import json
from pathlib import Path

MAIN_SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"
OVERLAY_SHA = "996f2c362fe43e917ef21f74788aaf2d1958986361cb3e62d0dbb79604e55601"
GUN_BYTES = bytes.fromhex(
    "00000300020002000500050002000500000014000e000a000a00040004001400"
)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def u16(n):
    return n % 65536


def s16(n):
    return (n + 32768) % 65536 - 32768


def trunc(n, d):
    return (-1 if (n < 0) != (d < 0) else 1) * (abs(n) // abs(d))


def battle(ship, gun_a, gun_b):
    signed_product = s16(
        (100 - ship["navigation_percent"] - ship["lookout_percent"]) * ship["crew"]
    )
    quotient = trunc(signed_product, 100)
    available = min(300, u16(quotient))
    factor = u16(2 * gun_a[ship["gun_type"]] + gun_b[ship["gun_type"]])
    gun_term = u16(min(ship["guns"], available) * factor) // 10
    return dict(
        product_s16=signed_product,
        quotient=quotient,
        available=available,
        factor=factor,
        gun_term=gun_term,
        contribution=u16(2 * ship["durability"] + available + gun_term),
    )


def ship(uid=1, **kwargs):
    value = dict(
        uid=uid,
        flags=16,
        crew=120,
        health=80,
        navigation_percent=50,
        lookout_percent=25,
        guns=20,
        gun_type=1,
        durability=70,
        tacking=60,
        power=65,
        panel_score=12,
    )
    value.update(kwargs)
    return value


def summary(ships, gun_a, gun_b):
    active = [s for s in ships if s["flags"] & 48 == 16]
    assert active, "Empty-active behavior is an API policy, not proved by this family"
    crew = u16(sum(s["crew"] for s in active))
    numerator = sum(s["crew"] * s["health"] for s in active) % 4294967296
    limiting = min(
        enumerate(active), key=lambda item: (s16(item[1]["panel_score"]), item[0])
    )[1]
    return dict(
        crew=crew,
        guns=u16(sum(s["guns"] for s in active)),
        durability=min(s["durability"] for s in active),
        battles=u16(sum(battle(s, gun_a, gun_b)["contribution"] for s in active)),
        health=numerator // max(crew, 1),
        health_numerator_u32=numerator,
        tacking=limiting["tacking"],
        power=limiting["power"],
        limiting_ship_uid=limiting["uid"],
    )


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument(
        "--original", type=Path, required=True, help="中文原件目录或 MAIN.EXE"
    )
    p.add_argument("--research", type=Path, required=True, help="研究目录，含 exports/")
    p.add_argument("--output", type=Path, required=True, help="新的JSON文件；拒绝覆盖")
    a = p.parse_args()
    if a.output.exists():
        raise ValueError("输出已存在；隔离核验使用新文件")
    original = a.original / "MAIN.EXE" if a.original.is_dir() else a.original
    data = original.read_bytes()
    if digest(data) != MAIN_SHA:
        raise ValueError("中文 MAIN.EXE SHA不符")
    overlay = (
        a.research
        / "exports/people-fleet/dos-v1/overlays/summary-arithmetic-overlay-final.json"
    )
    if digest(overlay.read_bytes()) != OVERLAY_SHA:
        raise ValueError("已核覆盖层SHA不符")
    hits = [
        n
        for n in range(len(data) - len(GUN_BYTES) + 1)
        if data[n : n + len(GUN_BYTES)] == GUN_BYTES
    ]
    if hits != [0x3DB3C]:
        raise ValueError(f"炮表不是已核唯一锚点: {hits}")
    raw = data[hits[0] : hits[0] + 32]
    values = [int.from_bytes(raw[n : n + 2], "little") for n in range(0, 32, 2)]
    gun_a, gun_b = values[:8], values[8:]
    battles = []
    for ident, value, domain in [
        ("normal", ship(), "original_normal"),
        (
            "signed_negative_quotient",
            ship(crew=500, navigation_percent=0, lookout_percent=0),
            "original_normal",
        ),
        (
            "signed_product_below_wrap",
            ship(crew=327, navigation_percent=0, lookout_percent=0),
            "original_normal",
        ),
        (
            "signed_product_above_wrap",
            ship(crew=328, navigation_percent=0, lookout_percent=0),
            "original_normal",
        ),
        (
            "negative_trunc_toward_zero",
            ship(crew=333, navigation_percent=0, lookout_percent=0),
            "original_normal",
        ),
        ("no_equipped_guns", ship(gun_type=0), "original_normal"),
        ("zero_crew", ship(crew=0), "original_normal"),
        (
            "contribution_u16_wrap",
            ship(durability=40000),
            "synthetic_width_boundary_outside_original_normal",
        ),
    ]:
        battles.append(
            dict(
                id=ident,
                domain=domain,
                input=value,
                expected=battle(value, gun_a, gun_b),
            )
        )
    cases = [
        ("one_ship", [ship()]),
        (
            "ignore_inactive",
            [
                ship(),
                ship(
                    2,
                    flags=0,
                    crew=500,
                    guns=150,
                    health=1,
                    durability=1,
                    panel_score=0,
                ),
            ],
        ),
        (
            "flags_mask_exact",
            [
                ship(),
                ship(2, flags=48, crew=500, panel_score=0),
                ship(3, flags=17, crew=10),
            ],
        ),
        ("zero_crew", [ship(crew=0)]),
        (
            "weighted_health_floor",
            [ship(crew=3, health=99), ship(2, crew=2, health=50)],
        ),
        (
            "tie_keeps_first_active",
            [
                ship(1, flags=0, panel_score=0),
                ship(2, panel_score=8, tacking=72, power=63),
                ship(3, panel_score=8, tacking=41, power=90),
            ],
        ),
        (
            "tacking_and_power_same_limiting_ship",
            [
                ship(1, panel_score=20, tacking=20, power=20),
                ship(2, panel_score=4, tacking=70, power=80),
            ],
        ),
        (
            "minimum_current_durability",
            [ship(1, durability=80), ship(2, durability=12)],
        ),
        (
            "crew_guns_and_battles_u16_wrap",
            [
                ship(i, crew=500, guns=150, navigation_percent=0, lookout_percent=0)
                for i in range(140)
            ],
        ),
    ]
    document = dict(
        schema="fleet-summary-formula-vectors",
        schema_version=1,
        oracle_kind="independent_formula_vectors_not_original_runtime_oracle",
        source_sha256=MAIN_SHA,
        rule_id="MOD07:C:DOS-EN:RULE:fleet-summary",
        overlay_id="MOD07:C:DOS-EN:OVERLAY:summary-arithmetic",
        overlay_sha256=OVERLAY_SHA,
        gun_tables=dict(
            chinese_file_offset=hits[0], span_sha256=digest(raw), a=gun_a, b=gun_b
        ),
        scope_notes=[
            "Battles继承上游合同；本脚本纯公式，不声称原版运行验证或逐式重新核验。",
            "panel_score是限速选择测试输入；实际估速仍复用K07独立向量，不以手工score验证估速。",
            "140船总和仅检验u16聚合；超出原版10槽分母，不能作为原版自然状态。",
            "空active集合的API默认值不属于本oracle。",
        ],
        battle_vectors=battles,
        summary_vectors=[
            dict(
                id=ident,
                domain="synthetic_extension_width_boundary"
                if len(ships) > 10
                else "original_normal",
                ships=ships,
                expected=summary(ships, gun_a, gun_b),
            )
            for ident, ships in cases
        ],
    )
    a.output.parent.mkdir(parents=True, exist_ok=True)
    a.output.write_text(
        json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf8"
    )
    print(
        json.dumps(
            dict(
                output=str(a.output),
                battle_vectors=len(battles),
                summary_vectors=len(cases),
                sha256=digest(a.output.read_bytes()),
            )
        )
    )


if __name__ == "__main__":
    main()
