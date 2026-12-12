"""生成 content/hd2d/culture_regions.json：港口 → 文化区（hd2d-city.md 第 1.2 节，DEC-HD2D-DETAILS 第 2 条）。

每港的图块组 id 读自内容构建产物 tables/ports.json（与共用地图 maps/city/*.json 的 tileset_id 一致）。
图块组 0、1、2、4、5、6 各对应一个文化区（sources 记 tileset）；图块组 3（殖民地港）由用户
2026-10-18 决定拆为新大陆、非洲、南洋三区，图块组本身不能区分，按世界坐标拆分：x ≥ 1700 为新大陆，
700 ≤ x < 1700 为南洋，其余为非洲。普通港的拆分与 hd2d-city.md 第 1.2 节的港号表一致
（sources 记 tileset_split）；补给港（港 100 起）全部是图块组 3、共用地图 100，图块组区分不了，
按用户 2026-10-20 决定（方案 B）逐港按真实地理指定到就近的现有文化区（SUPPLY_GEOGRAPHY，sources 记 geography）。
provisional 留作待复核港的列表，目前为空。
用法：python3 tools/hd2d/build_culture_regions.py --data <内容目录>
"""

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "content/hd2d/culture_regions.json"
REGIONS = [
    "south_europe",
    "north_europe",
    "islamic",
    "americas",
    "africa",
    "southeast_asia",
    "china",
    "japan",
    "india",
]
BY_TILESET = {
    0: "south_europe",
    1: "north_europe",
    2: "islamic",
    4: "china",
    5: "japan",
    6: "india",
}
FIRST_SUPPLY_PORT = 100
# 补给港 → 文化区：按真实地理归到就近的现有文化区（用户 2026-10-20 方案 B，主导逐行核对）。
# 主导 2026-11-11：寒带补给港（亚寒带、极地气候）用热带或日式外观不对，改北欧；温带港不改。
# 129 法韦尔角保留用户 2026-11-08 的“新大陆早期据点”，等新大陆补给港出寒带样式再处理。
SUPPLY_GEOGRAPHY = {
    100: "north_europe",  # 赫努克：爱尔兰西北的北大西洋（最近都柏林）
    101: "north_europe",  # 纳尔维克：挪威北部
    102: "africa",  # 开普敦：非洲南端
    103: "south_europe",  # 贝尔格莱德：巴尔干（最近拉古萨）；1521 年后属奥斯曼，可议
    104: "africa",  # 塔马塔夫：马达加斯加东岸
    105: "north_europe",  # 季克森：西伯利亚北冰洋岸，无俄罗斯区，归北欧
    106: "china",  # 旅顺：辽东半岛
    107: "southeast_asia",  # 来巴求：小巽他群岛（最近帝力）
    108: "southeast_asia",  # 棉兰老：菲律宾南部
    109: "north_europe",  # 季克西：西伯利亚北冰洋岸，无俄罗斯区，归北欧
    110: "japan",  # 北海道：日本北部
    111: "southeast_asia",  # 吉朗：澳大利亚东南，无大洋洲区，归南洋
    112: "southeast_asia",  # 关岛：马里亚纳群岛
    113: "southeast_asia",  # 莫尔兹比港：新几内亚
    114: "north_europe",  # 科尔夫：堪察加，北纬 60°；主导 2026-11-11 按纬度改北欧（原就近为日本）
    115: "southeast_asia",  # 惠灵顿：新西兰，无大洋洲区，归南洋（南纬 41°，温带海洋性；2026-11-11 未列入寒带改动）
    116: "southeast_asia",  # 苏瓦：斐济，太平洋岛屿归南洋
    117: "north_europe",  # 诺姆：阿拉斯加西岸，北纬 64°；主导 2026-11-11 按纬度改北欧（原新大陆热带样式）
    118: "southeast_asia",  # 瓦胡岛：夏威夷，太平洋岛屿归南洋
    119: "southeast_asia",  # 塔希提：法属波利尼西亚，太平洋岛屿归南洋
    120: "north_europe",  # 朱诺：阿拉斯加东南，北纬 58°；主导 2026-11-11 按纬度改北欧
    121: "north_europe",  # 巴伊阿：北纬 71°；主导 2026-11-11 按纬度改北欧
    122: "americas",  # 圣巴巴拉：加利福尼亚
    123: "north_europe",  # 丘吉尔：哈德孙湾，北纬 59°；主导 2026-11-11 改北欧
    124: "americas",  # 卡亚俄：秘鲁
    125: "americas",  # 瓦尔帕莱索：智利
    126: "americas",  # 莫延多：秘鲁南部
    127: "north_europe",  # 圣约翰：纽芬兰，北纬 48°；主导 2026-11-11 改北欧
    128: "americas",  # 蒙得维的亚：拉普拉塔河口
    129: "americas",  # 法韦尔角：格陵兰南端；用户 2026-11-08 定按新大陆早期据点做
}


def source(port: dict) -> str:
    if port["tileset_id"] in BY_TILESET:
        return "tileset"
    return "geography" if port["id"] >= FIRST_SUPPLY_PORT else "tileset_split"


def region(port: dict) -> str:
    tileset = port["tileset_id"]
    if port["id"] >= FIRST_SUPPLY_PORT:
        return SUPPLY_GEOGRAPHY[port["id"]]
    if tileset in BY_TILESET:
        return BY_TILESET[tileset]
    x = port["world_x"]
    if x >= 1700:
        return "americas"
    return "southeast_asia" if x >= 700 else "africa"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, type=Path)
    args = parser.parse_args()
    ports = json.loads((args.data / "tables/ports.json").read_text(encoding="utf-8"))[
        "entries"
    ]
    result = {
        "schema": 1,
        "note": (
            "港口 → 文化区（hd2d-city.md 第 1.2 节）。由 tools/hd2d/build_culture_regions.py 按图块组生成；"
            "sources 记每港依据（tileset 图块组直接对应、tileset_split 图块组 3 按坐标拆分、geography 补给港按真实地理逐港指定），provisional 为待复核的港。几何按图块组，外观（材质、贴花、道具、植被、NPC）按文化区。"
        ),
        "regions": REGIONS,
        "ports": {
            port["key"]: region(port)
            for port in sorted(ports, key=lambda row: row["id"])
        },
        "sources": {
            port["key"]: source(port)
            for port in sorted(ports, key=lambda row: row["id"])
        },
        "provisional": [],
    }
    OUT.write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"CULTURE_REGIONS ports={len(result['ports'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
