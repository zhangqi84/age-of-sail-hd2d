"""#67 预批准世界静态表：绑定中文版资源，研究输入逐字节核对。"""

import struct

from .evidence import Evidence, destination, json_bytes
from .sources import sha
from .ls11 import decode


def regions(raw: bytes, records: list[dict]) -> list[dict]:
    """MOD08 wind-season；450为原版文件完整性，运行时按坐标查询。"""
    if len(raw) != 1350 or len(records) != 450:
        raise ValueError("区域表范围不完整")
    digest = sha(raw)
    result = []
    for index, row in enumerate(records):
        offsets = [index, index + 450, index + 900]
        values = [raw[offset] for offset in offsets]
        if (
            row["stable_id"] != f"MOD03:DOS-CH:WEATHER:region:{index:03d}"
            or row["source_sha256"] != digest
            or row["offsets"] != offsets
            or bytes.fromhex(row["raw_hex"]) != bytes(values)
            or [row["summer"], row["winter"], row["current"]] != values
        ):
            raise ValueError(f"区域表与中文版字节不符：{index}")
        result.append(
            dict(id=index, summer=values[0], winter=values[1], current=values[2])
        )
    return result


def build_world(project, original, research, repo) -> dict:
    evidence = Evidence(original, research, repo)
    result = {
        "schema": "world",
        "schema_version": 1,
        "regions": regions(
            evidence.source("WINDCUR.DAT"),
            evidence.document("world-simulation/dos-v1/world/regions.json"),
        ),
        "event_queue": event_queue(
            evidence.source("MAIN.EXE"),
            evidence.source("MONSTER.DAT"),
            evidence.document("world-simulation/dos-v1/world/event-positions.json"),
        ),
        "npc": npc_tables(evidence),
    }
    destination(project, "data/tables/world.json", (original, research)).write_bytes(
        json_bytes(result)
    )
    return evidence.used


def npc_tables(evidence: Evidence) -> dict:
    """MOD08 NPC selector与MOD05图节点：中文原件逐字节绑定英文已核表示。"""
    main = evidence.source("MAIN.EXE")
    selectors = evidence.document("world-simulation/dos-v1/npc/selectors.json")
    words = []
    for strategy in range(9):
        rows = [row for row in selectors if row["strategy"] == strategy]
        # 中文MAIN 48BEC：#67补证确认的9策略word；与MOD08 npc/selectors.json
        # 每策略10行展开值逐项核对。英文机制地址不改标签套用；原件SHA由Evidence锁定。
        word = struct.unpack_from("<H", main, 0x48BEC + strategy * 2)[0]
        if len(rows) != 10 or any(row["word"] != word for row in rows):
            raise ValueError("NPC战略选择表中文版绑定不符")
        words.append(word)
    members = decode(evidence.source("DATA1.LZW"))
    raw, count = members[4].data, members[5].data
    for alias in evidence.document(
        "city-navigation/dos-v1/navigation/resource-aliases.json"
    ):
        member = int(alias["resource_id"].rsplit("M", 1)[1])
        if sha(members[member].data) != alias["representation_sha256"]:
            raise ValueError("NPC图数据与已核跨版本资源别名不符")
    rows = evidence.document("city-navigation/dos-v1/navigation/nodes.json")
    nodes = bind_nodes(raw, rows)
    return {
        "selectors": words,
        "nearest_last": struct.unpack("<H", count)[0],
        "nodes": nodes,
    }


def bind_nodes(raw: bytes, rows: list[dict]) -> list[dict]:
    if len(raw) != 768 * 16 or len(rows) != 768:
        raise ValueError("NPC节点范围不完整")
    nodes = []
    digest = sha(raw)
    for index, row in enumerate(rows):
        span = raw[index * 16 : (index + 1) * 16]
        if (
            row["index"] != index
            or row["file_offset"] != index * 16
            or row["source_sha256"] != digest
            or bytes.fromhex(row["raw_hex"]) != span
        ):
            raise ValueError("NPC节点字节绑定失败")
        x, y, *neighbors = struct.unpack_from("<6H", span)
        costs = list(span[12:16])
        if (x & 0x7FFF, y, neighbors, costs) != (
            row["x"],
            row["y"],
            row["neighbors"],
            row["costs"],
        ):
            raise ValueError("NPC节点语义与字节不符")
        nodes.append(dict(x=x & 0x7FFF, y=y, neighbors=neighbors, costs=costs))
    return nodes


def event_queue(main: bytes, monster: bytes, records: list[dict]) -> list[dict]:
    """MOD08 DOS-CH SEA-EVENT：初始化10项和队列40项分别绑定各自原件。"""
    if len(records) != 50 or len(monster) != 200:
        raise ValueError("海上事件目录或MONSTER范围不完整")
    result = []
    for index, row in enumerate(records):
        initial = index < 10
        source = main if initial else monster
        ordinal = index if initial else index - 10
        category = "INITIAL" if initial else "QUEUE"
        offset = row["file_offset"]
        span = source[offset : offset + (4 if initial else 5)]
        if (
            row["stable_id"] != f"MOD08:DOS-CH:SEA-EVENT:{category}:{ordinal:02d}"
            or row["source_sha256"] != sha(source)
            or span != bytes.fromhex(row["raw_hex"])
            or len(span) != (4 if initial else 5)
        ):
            raise ValueError(f"海上事件字节绑定失败：{index}")
        x, y = struct.unpack_from("<HH", span)
        if initial:
            kind_span = source[row["type_file_offset"] : row["type_file_offset"] + 1]
            if len(kind_span) != 1 or kind_span != bytes.fromhex(row["type_raw_hex"]):
                raise ValueError(f"初始事件类型绑定失败：{index}")
            kind = kind_span[0]
        else:
            if offset != ordinal * 5:
                raise ValueError(f"事件队列顺序错误：{index}")
            kind = span[4]
        if (x, y, kind) != (row["x"], row["y"], row["type"]) or kind > 9:
            raise ValueError(f"事件数值与字节不一致：{index}")
        if not initial:
            result.append({"id": ordinal, "x": x, "y": y, "kind": kind})
    return result
