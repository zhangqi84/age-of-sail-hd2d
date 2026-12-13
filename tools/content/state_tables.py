"""T5：按有名字段契约导出模板与数值表，原始材料始终只读。"""

import json
from pathlib import Path

from jsonschema import Draft202012Validator

from tools.schema.generate import schemas, TABLE_MODELS
from tools.schema.model_contract import (
    COLLECTIONS,
    LAYOUTS,
    MODELS,
    SINGLETONS,
    STATIC_FIELDS,
    STATIC_MODELS,
    UID_BASES,
    SHIP_TEMPLATE_FIELDS,
)
from .ls11 import decode
from .sources import check_hashes, read_hashes, sha
from .pack_policy import SINGULAR
from .evidence import Evidence
from .maps import city_selection

# RC-259：原版六主角里的女性（卡特琳娜，人物 1；SNR2 剧情里称“小姐”）。
ORIGINAL_FEMALE_HEROES = frozenset({1})


def read_inputs(
    original: Path, research: Path | None, repo: Path, verify: bool
) -> tuple[bytes, bytes, dict]:
    expected = read_hashes(repo / "docs/inputs/original-files.sha256")
    sources = {name: expected[name] for name in ("MAIN.EXE", "DATA1.LZW")}
    check_hashes(original, sources)
    template = decode((original / "DATA1.LZW").read_bytes())[15].data
    if research is not None:
        research_sources = {
            name.removeprefix("exports/"): digest
            for name, digest in read_hashes(
                repo / "docs/inputs/research-exports.sha256"
            ).items()
            if name.startswith("exports/state-catalog/dos-v")
        }
        check_hashes(research, research_sources)
        contract = json.loads(
            (
                research
                / "state-catalog/dos-v1/lifecycle/initial-template-contract.json"
            ).read_text(encoding="utf-8")
        )
        if len(template) != contract["bytes"] or sha(template) != contract["sha256"]:
            raise ValueError("初态模板与生命周期合同不一致")
        if verify:
            records = json.loads(
                (research / "state-catalog/dos-v1/state/records.json").read_text(
                    encoding="utf-8"
                )
            )
            for record in records:
                expected_bytes = bytes.fromhex(record["M015_raw_hex"])
                offset = record["M015_offset"]
                if template[offset : offset + len(expected_bytes)] != expected_bytes:
                    raise ValueError(f"研究初态记录不一致：{record['DS_offset']}")
            layouts = json.loads(
                (research / "state-catalog/dos-v1/state/schemas.json").read_text(
                    encoding="utf-8"
                )
            )
            for family, layout in layouts.items():
                if LAYOUTS[family] != (
                    layout["DS_base"],
                    layout["count"],
                    layout["stride"],
                ):
                    raise ValueError(f"记录布局与研究不一致：{family}")
        sources.update(
            {"exports/" + key: value for key, value in research_sources.items()}
        )
    return template, (original / "MAIN.EXE").read_bytes(), sources


def decode_record(
    model_name: str,
    template: bytes,
    index: int,
    base: int | None = None,
    slot_uid: int = 0,
) -> dict:
    model = MODELS[model_name]
    ds, _, stride = LAYOUTS[model["family"]]
    position = ds - 0xCA4 + index * stride if base is None else base
    row = {}
    for name, field in model["fields"].items():
        if field.get("optional_empty"):
            # #67：原件的名称仍由name_text_id引用；只序列化运行时修改的名字。
            continue
        offset = field.get("offset")
        if name in ("id", "slot"):
            row[name] = index
            continue
        if name == "uid":
            row[name] = slot_uid
            continue
        if offset is None:
            row[name] = "" if field["type"] == "string" else -1
            continue
        if "model" in field:
            row[name] = [
                decode_record(
                    field["model"],
                    template,
                    n,
                    position + offset + n * field["stride"],
                    UID_BASES["fleet_ships"] + index * 10 + n,
                )
                for n in range(field["count"])
                if template[position + offset + n * field["stride"] + 7] != 255
                and template[position + offset + n * field["stride"] + 8] & 0x30
                in (0x10, 0x20)
            ]
            continue
        if field["type"] == "string" and "enum" not in field:
            row[name] = (
                f"dos-zh:MAIN.EXE:byte:{0x3D350 + position + 0xCA4 + offset:08X}"
            )
            continue
        width = field.get("width", 1)
        values = []
        for n in range(field.get("count", 1)):
            if field.get("bitmap"):
                value = bool(template[position + offset + n // 8] & (128 >> (n % 8)))
            else:
                start = (
                    position
                    + offset
                    + (0 if field.get("bit_array") else n * field.get("stride", width))
                )
                value = int.from_bytes(
                    template[start : start + width],
                    "little",
                    signed=field.get("signed", False),
                )
                mask = field.get("mask")
                if field.get("bit_array"):
                    mask <<= n
                if mask is not None:
                    value = (value & mask) >> field.get("shift", 0)
                if field["type"] == "boolean":
                    value = bool(value)
                if field.get("reference"):
                    if value == (1 << (width * 8)) - 1:
                        value = -1
                    elif field["reference"] in ("ships", "fleets"):
                        value += UID_BASES[field["reference"]]
            values.append(value)
        row[name] = values if "count" in field else values[0]
    if model_name == "FleetShip":
        row["ship_link"] = "ship"
    if model_name == "Person":
        raw = template[position + 44]
        row["fleet_link"] = (
            "none" if raw == 255 else "reserved_fe" if raw == 254 else "fleet"
        )
        row["fleet_uid"] = -1 if raw >= 254 else UID_BASES["fleets"] + raw
        row["post"] = model["fields"]["post"]["enum"][template[position + 46]]
        row["skills"] = [
            name
            for bit, name in enumerate(model["fields"]["skills"]["enum"])
            if template[position + 48] & (1 << bit)
        ]
    if model_name == "ShipInventory":
        raw = template[position + 27]
        # 库存按玩家/寄泊逻辑槽寻址；build_state 沿对应 FleetShip.+7 解析船实例。
        row["ship_uid"] = -1
        row["captain_id"] = raw if raw < 128 else -1
        row["delivery_port_id"] = (raw & 127) if 128 <= raw < 255 else -1
    if model_name == "PubNpc" and template[position + 16] == 255:
        row["investigation_target"] = -1
        row["investigation_class"] = -1
    return row


def build_state(
    template: bytes, version: str, exceptions: list[dict] | None = None
) -> dict:
    exceptions = [] if exceptions is None else exceptions
    state = {"schema": "initial_state", "schema_version": 1}
    for key, model in SINGLETONS.items():
        state[key] = decode_record(model, template, 0)
    for key, model in COLLECTIONS.items():
        ds, count, stride = LAYOUTS[MODELS[model]["family"]]

        def occupied(n: int) -> bool:
            position = ds - 0xCA4 + n * stride
            if key == "fleets":
                return template[position + 42] != 255
            if key == "ships":
                return template[position + 15] != 255
            if key == "reserve_ships":
                return template[position + 7] != 255 and template[
                    position + 8
                ] & 0x30 in (0x10, 0x20)
            return key != "inventories"

        state[key] = [
            decode_record(model, template, n, slot_uid=UID_BASES.get(key, 0) + n)
            for n in range(count)
            if occupied(n)
        ]
    fleet_uids = {row["uid"] for row in state["fleets"]}
    ship_uids = {row["uid"] for row in state["ships"]}
    for person in state["persons"]:
        if person["fleet_link"] == "fleet" and person["fleet_uid"] not in fleet_uids:
            exceptions.append(
                {
                    "entity": f"persons[{person['id']}]",
                    "field": "raw_fleet_index",
                    "raw": person["raw_fleet_index"],
                    "reason": "DANGLING，原版行为待查",
                }
            )
            person.update(fleet_link="dangling", fleet_uid=-1)
    groups = [
        (f"fleets[{fleet['slot']}].ships", fleet["ships"]) for fleet in state["fleets"]
    ]
    groups.append(("reserve_ships", state["reserve_ships"]))
    for group, rows in groups:
        for row in rows:
            if row["ship_uid"] not in ship_uids:
                exceptions.append(
                    {
                        "entity": f"{group}[{row['slot']}]",
                        "field": "raw_ship_index",
                        "raw": row["raw_ship_index"],
                        "reason": "DANGLING，原版行为待查",
                    }
                )
                row["ship_uid"] = -1
                row["ship_link"] = "dangling"
    hero = state["persons"][state["player"]["hero_id"]]
    player_fleet = next(
        (row for row in state["fleets"] if row["uid"] == hero["fleet_uid"]), None
    )
    logical_slots = {
        row["slot"]: row for row in (player_fleet["ships"] if player_fleet else [])
    }
    logical_slots.update({10 + row["slot"]: row for row in state["reserve_ships"]})
    for index, ship_slot in sorted(logical_slots.items()):
        if ship_slot["ship_uid"] == -1:
            continue  # 悬空船槽保留，但不虚构有效库存关联。
        row = decode_record(
            "ShipInventory", template, index, slot_uid=UID_BASES["inventories"] + index
        )
        row["ship_uid"] = ship_slot["ship_uid"]
        state["inventories"].append(row)
        if ship_slot["activity"] == 2:
            exceptions.append(
                {
                    "entity": f"logical_ship_slots[{index}]",
                    "field": "activity",
                    "raw": 2,
                    "reason": "pending20；保留对应船与库存，不解释自然交付时序",
                }
            )
    # #321 中文1BB90：新游戏把768字节航海日志全填FF，现代即空列表。
    state["voyage_log"] = []
    # 库存槽残留健康度：模板每个库存槽 +1C 原值（含没有船的槽）。中文 2FD9:AF82 建船不写 +1C，
    # 复用槽沿用旧值，所以空槽的模板值也要保留。槽数取记录族容量，不写死。
    inventory_slots = LAYOUTS[MODELS["ShipInventory"]["family"]][1]
    state["inventory_slot_health"] = [
        decode_record("ShipInventory", template, n)["crew_health"]
        for n in range(inventory_slots)
    ]
    # 研究rng-state-domains：BD88启动BSS清零；B890文件初态01000000。
    # 这属于原始模板导入种子，不宣称已执行新游戏/dispatch重播种。
    state["rng"] = {"main": 0, "story": 1}
    allocated = [
        row["uid"]
        for key in ("fleets", "ships", "inventories", "reserve_ships")
        for row in state[key]
    ]
    allocated.extend(row["uid"] for fleet in state["fleets"] for row in fleet["ships"])
    state["meta"] = {
        "data_version": version,
        "rules_version": "1",
        "hero": state["player"]["hero_id"],
        "next_uid": max(allocated, default=0) + 1,
    }
    return state


def goods_table(main: bytes) -> list[dict]:
    # 中文 MAIN 2962D 的 CMP [SI+0784],AL / JA；英文共同规则 29E94。
    # 确认版本后仍核查取表指令，避免把相邻十字节误当类别表。
    if main[0x2962D:0x29631] != bytes.fromhex("38848407"):
        raise ValueError("商品类别取表指令不匹配")
    bounds = main[0x3D350 + 0x784 : 0x3D350 + 0x78E]
    if list(bounds) != [6, 10, 17, 21, 26, 31, 33, 36, 40, 46]:
        raise ValueError("商品类别阈值与已核十类表不一致")
    result = []
    for identifier in range(46):
        pointer = int.from_bytes(
            main[0x3D350 + 0x728 + identifier * 2 : 0x3D350 + 0x72A + identifier * 2],
            "little",
        )
        result.append(
            {
                "id": identifier,
                "category": next(
                    n for n, bound in enumerate(bounds) if identifier < bound
                ),
                "name_text_id": f"dos-zh:MAIN.EXE:byte:{0x3D350 + pointer:08X}",
            }
        )
    return result


def ship_type_descriptions(main: bytes, message: bytes) -> list[str]:
    # 中文 MAIN 30E18（新造）/310D8（旧船）：PUSH [BX-4D40h] 取 DS:B2C0[船型] 的 MESSAGE 号，
    # 经 0:8F03 显示；MESSAGE.DAT 头部是大端 u16 记录偏移表。
    for offset in (0x30E18, 0x310D8):
        if main[offset : offset + 4] != bytes.fromhex("ffb7c0b2"):
            raise ValueError("船型介绍取表指令不匹配")
    result = []
    for identifier in range(25):
        start = 0x3D350 + 0xB2C0 + identifier * 2
        number = int.from_bytes(main[start : start + 2], "little")
        if number != 168 + identifier:
            raise ValueError("船型介绍表与已核 MESSAGE 168..192 不一致")
        record = int.from_bytes(message[number * 2 : number * 2 + 2], "big")
        result.append(f"dos-zh:MESSAGE.DAT:byte:{record:08X}")
    return result


def encode(document: dict) -> bytes:
    return (
        json.dumps(document, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    ).encode("utf-8")


def source_fingerprints(repo: Path) -> dict[str, str]:
    """所有决定导入表示的源文本以 LF 标准化；不依赖检出的平台。"""
    paths = (
        "tools/content/state_tables.py",
        "tools/content/ls11.py",
        "tools/content/ls_step.py",
        "tools/content/sources.py",
        "tools/schema/model_contract.py",
        "tools/schema/generate.py",
    )
    return {
        relative: sha(
            (repo / relative)
            .read_text(encoding="utf-8")
            .replace("\r\n", "\n")
            .encode("utf-8")
        )
        for relative in paths
    }


def write_documents(
    project: Path, original: Path, research: Path | None, documents: dict[str, dict]
) -> None:
    project = project.resolve()
    for relative in documents:
        destination = project / "data" / relative
        if destination.resolve() != destination or destination.exists():
            raise ValueError(f"输出已存在或经过链接：{relative}")
        if any(
            destination.is_relative_to(source.resolve())
            or source.resolve().is_relative_to(destination)
            for source in (original, research)
            if source is not None
        ):
            raise ValueError("输出与只读来源重叠")
    for relative, document in documents.items():
        Draft202012Validator(schemas()[document["schema"]]).validate(document)
    for relative, document in documents.items():
        destination = project / "data" / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(encode(document))


def build_tables(
    project: Path, original: Path, research: Path, verify: bool, repo: Path
) -> dict:
    template, main, _ = read_inputs(original, research, repo, verify)
    evidence = Evidence(original, research, repo)
    city_selectors = evidence.source("CHIP_NO.DAT")
    documents = {}
    for table in TABLE_MODELS:
        model = STATIC_MODELS[table][1]
        count = LAYOUTS[MODELS[model]["family"]][1]
        entries = [
            {
                key: value
                for key, value in decode_record(model, template, n).items()
                if key in STATIC_FIELDS[table]
            }
            for n in range(count)
        ]
        if table == "ship_types":
            for row in entries:
                # 中文22字节实例，40个可写实例后的25个船型模板；只在导入器用此布局。
                ship_template = decode_record("Ship", template, 40 + row["id"])
                for name in SHIP_TEMPLATE_FIELDS:
                    row["template_" + name] = ship_template[name]
                # 船型名称就是模板船的名字（MAIN.EXE 船型名表），引用原文 ID，不复制原文。
                row["name_text_id"] = row["template_name_text_id"]
            descriptions = ship_type_descriptions(main, evidence.source("MESSAGE.DAT"))
            for row in entries:
                row["description_text_id"] = descriptions[row["id"]]
        if table == "persons":
            # 中文1B764六项原版选择；仅导入原版集合，运行时读取显式元数据。
            original_hero_ids = (0, 1, 2, 3, 4, 5)
            for ordinal, identifier in enumerate(original_hero_ids):
                entries[identifier]["hero_choice_text_id"] = f"ui:hero.{ordinal}"
                entries[identifier]["hero_gender"] = (
                    "female" if identifier in ORIGINAL_FEMALE_HEROES else "male"
                )
        if table == "ports":
            for row in entries:
                row["map_id"], row["tileset_id"] = city_selection(
                    row["id"], city_selectors
                )
        if table in SINGULAR:
            for row in entries:
                row["key"] = f"original:{SINGULAR[table]}:{row['id']}"
        if table == "trade_regions":
            for row in entries:
                row["sell_prices"] = [
                    {"goods_id": n, "price": price}
                    for n, price in enumerate(row["sell_prices"])
                ]
        if table == "items":
            for row in entries:
                row["permit_nation_id"] = permit_nation(row["id"])
        documents[f"tables/{table}.json"] = {
            "schema": table,
            "schema_version": 1,
            "entries": entries,
        }
    documents["tables/goods.json"] = {
        "schema": "goods",
        "schema_version": 1,
        "entries": goods_table(main),
    }
    for row in documents["tables/goods.json"]["entries"]:
        row["key"] = f"original:goods:{row['id']}"
    write_documents(project, original, research, documents)
    return {
        "tables": {key: len(value["entries"]) for key, value in documents.items()},
        "sources": evidence.used,
        "verified": verify,
        "exceptions": [],
    }


def permit_nation(identifier: int) -> int:
    """MOD06 交易免税证：原六国证件 0x23..0x28，运行时改查显式字段。"""
    return identifier - 0x23 if 0x23 <= identifier < 0x29 else -1


def build_initial(
    project: Path, original: Path, research: Path, verify: bool, repo: Path
) -> dict:
    template, _, sources = read_inputs(original, research, repo, verify)
    # 版本绑定输入、字段/导入契约和静态表，避免同一模板的新映射复用旧版本。
    version_inputs = {"sources": sources, "schemas": schemas()}
    for path in sorted((project / "data/tables").glob("*.json")):
        version_inputs[path.name] = sha(path.read_bytes())
    # Git 可将 LF 转为 CRLF；源文本统一 LF 后计算，平台换行不改变数据版本。
    version_inputs.update(source_fingerprints(repo))
    version = "m1-" + sha(encode(version_inputs))[:24]
    limitations = [
        "原始M015模板导入，未运行新游戏初始化；空槽不分配UID。",
        "RNG初态来自dos-v1/rng/rng-state-domains.json：BD88启动BSS为0；B890文件初值1；未执行dispatch重播种。",
        "地图/航路位图MSB依据dos-v1/lifecycle/shared-initialization-loops.json及dos-v4/prefix/prefix-subregions.json；剧情flag位序单独待证。",
    ]
    exceptions: list[dict] = []
    documents = {"initial_state.json": build_state(template, version, exceptions)}
    write_documents(project, original, research, documents)
    files = [
        {
            "path": path.relative_to(project / "data").as_posix(),
            "sha256": sha(path.read_bytes()),
        }
        for path in sorted((project / "data").rglob("*.json"))
        if path.name != "manifest.json"
    ]
    manifest = {
        "schema": "manifest",
        "schema_version": 1,
        "data_version": version,
        "files": files,
        "sources": sources,
        "verified": verify,
        "exceptions": exceptions,
        "limitations": limitations,
    }
    write_documents(project, original, research, {"manifest.json": manifest})
    return {
        "verified": verify,
        "errors": [],
        "exceptions": exceptions,
        "limitations": limitations,
        "data_version": version,
    }
