"""生成 content/hd2d/port_climate.json：港口 → 气候（RC-147，用户 2026-10-31 定“哪些补给港用寒带版按纬度定一张表”）。

只管设施画面（补给港背景与守备兵立绘的寒带版 facility:supply_port_3_cold*、modern:clerk:supply_port:3_cold），
不影响规则。补给港（港 100 起）全部是图块组 3，原版只有一张热带海湾背景；按真实纬度，|纬度| ≥ COLD_LATITUDE
的港用寒带版（cold），其余沿用原图。门槛取 40°：温带及更高纬的港口不该出现棕榈沙滩（线 4 定，可议）。
游戏世界坐标的 y 与真实纬度不成比例（圣约翰 y=372 与里斯本 y=358 相近），所以逐港记真实纬度，不按坐标推算。
普通港各有本区图块组背景，不在表里。
用法：python3 tools/hd2d/build_port_climate.py，再运行 build_desc_index.py 更新登记。
"""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "content/hd2d/port_climate.json"
COLD_LATITUDE = 40.0
# 补给港 → 真实纬度（度，南纬为负）。港名与位置同 build_culture_regions.py 的 SUPPLY_GEOGRAPHY。
SUPPLY_LATITUDE = {
    100: 55.0,  # 赫努克：爱尔兰西北的北大西洋
    101: 68.4,  # 纳尔维克
    102: -33.9,  # 开普敦
    103: 44.8,  # 贝尔格莱德
    104: -18.1,  # 塔马塔夫
    105: 73.5,  # 季克森
    106: 38.8,  # 旅顺
    107: -8.3,  # 来巴求（拉兰图卡）
    108: 6.9,  # 棉兰老（三宝颜）
    109: 71.6,  # 季克西
    110: 41.8,  # 北海道（函馆）
    111: -38.1,  # 吉朗
    112: 13.4,  # 关岛
    113: -9.4,  # 莫尔兹比港
    114: 60.3,  # 科尔夫（堪察加）
    115: -41.3,  # 惠灵顿
    116: -18.1,  # 苏瓦
    117: 64.5,  # 诺姆
    118: 21.3,  # 瓦胡岛
    119: -17.5,  # 塔希提
    120: 58.3,  # 朱诺
    121: 71.3,  # 巴伊阿：原版位置在诺姆以北的阿拉斯加北岸（世界坐标 y=122），按巴罗角纬度推定
    122: 34.4,  # 圣巴巴拉
    123: 58.8,  # 丘吉尔
    124: -12.1,  # 卡亚俄
    125: -33.0,  # 瓦尔帕莱索
    126: -17.0,  # 莫延多
    127: 47.6,  # 圣约翰（RCW-0074 报的热带背景）
    128: -34.9,  # 蒙得维的亚
    129: 59.8,  # 法韦尔角
}


def main() -> int:
    keys = {port: f"original:port:{port}" for port in sorted(SUPPLY_LATITUDE)}
    result = {
        "schema": 1,
        "note": (
            "港口 → 气候（RC-147）。由 tools/hd2d/build_port_climate.py 生成：补给港按真实纬度，"
            f"|纬度| ≥ {COLD_LATITUDE:g}° 用寒带版设施画面（cold）；未列出的港沿用本区图块组的原画面。只管画面，不影响规则。"
        ),
        "climates": ["cold"],
        "cold_latitude": COLD_LATITUDE,
        "ports": {
            keys[port]: "cold"
            for port, latitude in SUPPLY_LATITUDE.items()
            if abs(latitude) >= COLD_LATITUDE
        },
        "latitudes": {keys[port]: SUPPLY_LATITUDE[port] for port in keys},
    }
    OUT.write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"PORT_CLIMATE cold={len(result['ports'])} of {len(keys)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
