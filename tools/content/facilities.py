"""#57：已批准设施数值；原版双语资源分别绑定SHA，不重标偏移。"""

from .evidence import Evidence, destination, json_bytes
from .sources import sha

MAIN_SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"
PRICES = [3, 4, 5, 6, 3, 3, 2, 2, 1, 1, 3, 2, 3, 2]


def drinks(main: bytes) -> list[dict]:
    """#60 comment6200217486 + pub.treat；指令起点按本机核对早2字节。"""
    if sha(main) != MAIN_SHA:
        raise ValueError("酒价MAIN版本不符")
    if main[0x2B12D:0x2B131] != bytes.fromhex("8a87be07"):
        raise ValueError("酒价消费指令不符")
    prices = list(main[0x3DB0E:0x3DB1C])
    if prices != PRICES:
        raise ValueError("酒价与批准oracle不符")
    return [
        {
            "id": i,
            "price": price,
            "name_text_id": "dos-zh:MAIN.EXE:byte:"
            + f"{0x3D350 + int.from_bytes(main[0x3DAF2 + i * 2 : 0x3DAF4 + i * 2], 'little'):08X}",
        }
        for i, price in enumerate(prices)
    ]


def catalog(main: bytes, rows: list[dict] | None) -> dict:
    result = {
        "schema": "facilities",
        "schema_version": 1,
        "drinks": drinks(main),
        "guns": guns(main),
    }
    specs = (
        ("used", "stock-local-models", 11, 8, 0x479CE),
        ("build", "build-yard-models", 11, 8, 0x485B8),
        ("shared", "stock-shared-models", 1, 18, 0x479CE + 88),
    )
    for key, family, count, width, offset in specs:
        entries = []
        for i in range(count):
            stable = f"MOD06:SHIPYARD:DOS-EN:{family}:{i:02d}"
            if rows is not None:
                matches = [r for r in rows if r["id"] == stable]
                if len(matches) != 1 or len(matches[0]["values"]) != width:
                    raise ValueError("船厂候选目录缺项：" + stable)
                values = matches[0]["values"]
            else:
                values = list(main[offset + i * width : offset + (i + 1) * width])
            if any(type(v) is not int or v not in [*range(25), 255] for v in values):
                raise ValueError("船厂候选越界")
            entries.append({"id": i, "source_id": stable, "values": values})
        result[key] = entries
    # PR61评论6201777982：Claude已核中文版DS:A67E/DS:B268，与英文表逐字节相同。
    for key, offset in (
        ("used", 0x479CE),
        ("shared", 0x479CE + 88),
        ("build", 0x485B8),
    ):
        expected = bytes(v for row in result[key] for v in row["values"])
        if main[offset : offset + len(expected)] != expected:
            raise ValueError("中文版船厂候选字节不符：" + key)
    return result


def guns(main: bytes) -> list[dict]:
    """#60 comment6200728727：炮重与战斗A/B不同表，原消费signed16。"""
    if sha(main) != MAIN_SHA:
        raise ValueError("炮重MAIN版本不符")
    if main[0xAFD3:0xAFD7] != bytes.fromhex("8b87dc07") or main[
        0xAFD9:0xAFDC
    ] != bytes.fromhex("b90a00"):
        raise ValueError("炮重消费指令不符")
    weights = [
        int.from_bytes(main[0x3DB2C + i * 2 : 0x3DB2E + i * 2], "little", signed=True)
        for i in range(8)
    ]
    prices = [
        int.from_bytes(main[0x3DB5C + i * 2 : 0x3DB5E + i * 2], "little")
        for i in range(8)
    ]
    if weights != [0, 20, 13, 10, 15, 11, 4, 15] or prices != [
        0,
        360,
        80,
        40,
        250,
        40,
        5,
        600,
    ]:
        raise ValueError("炮重或炮价与批准数值不符")
    return [
        {"id": i, "cargo_weight": weights[i], "price": prices[i]} for i in range(1, 8)
    ]


def build_facilities(project, original, research, repo) -> dict:
    evidence = Evidence(original, research, repo)
    rows = (
        evidence.document("economy-facilities/dos-v1/shipyard/tables.json")
        if research is not None
        else None
    )
    result = catalog(evidence.source("MAIN.EXE"), rows)
    protected = tuple(p for p in (original, research) if p is not None)
    destination(project, "data/tables/facilities.json", protected).write_bytes(
        json_bytes(result)
    )
    return evidence.used
