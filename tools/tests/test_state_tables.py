"""需求：REQ-M03-STATE   验收：ACC-M03-STATE
ACC-M03-STATE：手工构造小端记录，期望值不取自转换器。
"""

import copy
import struct
import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator

from tools.content.state_tables import decode_record, build_state, source_fingerprints
from tools.schema.model_contract import LAYOUTS
from tools.schema.model_contract import STATIC_FIELDS
from tools.content import state_tables
from tools.schema.generate import schemas


## ACC-M03-STATE-C03
@pytest.mark.parametrize(
    "model_name,offset,length,bits",
    [
        ("DiscoveryState", 6, 7, [8]),
        ("ItemState", 19, 20, [32, 64, 128]),
        ("PubNpc", 18, 19, [2, 4, 128]),
    ],
)
def test_research_unknown_bits_survive_initial_import(model_name, offset, length, bits):
    for raw in range(256):
        record = bytearray(length)
        record[offset] = raw
        row = decode_record(model_name, record, 0, base=0)
        for bit in bits:
            assert row[f"unresolved_condition_{bit:02x}"] == bool(raw & bit)


## ACC-M07-PEOPLE-C34、ACC-M03-STATE-C01、ACC-M03-STATE-C06
def test_person_signed_experience_reserved_fleet_and_unused_skill_bits() -> None:
    record = bytearray(50)
    record[28:38] = bytes(range(10, 20))
    struct.pack_into("<hh", record, 38, -32768, 32767)
    record[42:50] = bytes([44, 80, 254, 255, 3, 0xC3, 0xE5, 0xA2])
    result = decode_record("Person", record, 7, base=0)
    assert result["leadership"] == 10
    assert result["battle_level"] == 19
    assert result["nav_exp"] == -32768
    assert result["battle_exp"] == 32767
    assert (result["fleet_link"], result["fleet_uid"], result["port_id"]) == (
        "reserved_fe",
        -1,
        -1,
    )
    assert result["post"] == "first_mate"
    assert result["skills"] == ["negotiation", "gunnery"]
    assert result["nation_id"] == 2
    assert result["wage_arrears"] is True


## ACC-M03-STATE-C02
def test_person_levels_preserve_entire_byte_under_6210342008() -> None:
    for value in [0, 100, 101, 102, 254, 255]:
        record = bytearray(50)
        record[36] = value
        record[37] = value
        row = decode_record("Person", record, 1, base=0)
        assert row["nav_level"] == value
        assert row["battle_level"] == value
    spec = schemas()["initial_state"]["$defs"]["Person"]["properties"]
    assert spec["nav_level"]["maximum"] == spec["battle_level"]["maximum"] == 255
    assert spec["swordplay"]["maximum"] == 100


## ACC-M03-STATE-C01、ACC-M03-STATE-C04
def test_ship_inventory_captain_delivery_union() -> None:
    record = bytearray(30)
    struct.pack_into("<h", record, 0, -32768)
    struct.pack_into("<H", record, 12, 65535)
    record[22:27] = bytes([45, 255, 255, 255, 255])
    record[27] = 0x80 | 42
    result = decode_record("ShipInventory", record, 3, base=0, slot_uid=3003)
    assert result["water"] == -32768
    assert result["cargo_amounts"] == [65535, 0, 0, 0, 0]
    assert result["cargo_goods_ids"] == [45, -1, -1, -1, -1]
    assert result["ship_uid"] == -1  # 单条库存不能推断船实例身份。
    assert result["captain_id"] == -1
    assert result["delivery_port_id"] == 42


## ACC-M03-STATE-C05
def test_ship_type_keeps_original_units() -> None:
    record = (
        bytes([9, 80, 7, 6, 12, 15])
        + struct.pack("<h", 500)
        + bytes([20, 3])
        + struct.pack("<h", -8)
    )
    result = decode_record("ShipTypeDef", record, 2, base=0)
    assert result["max_crew_tens"] == 12
    assert result["base_price_units"] == -8
    assert result["capacity"] == 500


## ACC-M03-STATE-C12
def test_schemas_are_valid_and_full_synthetic_template_validates() -> None:
    for schema in schemas().values():
        Draft202012Validator.check_schema(schema)
    sample = build_state(bytes(32117), "synthetic")
    Draft202012Validator(schemas()["initial_state"]).validate(sample)
    assert len(sample["persons"]) == 120
    assert len(sample["fleets"]) == 70
    assert sample["fleets"][69]["ships"] == []
    assert sample["reserve_ships"] == []
    assert sample["inventories"] == []
    assert sample["meta"]["next_uid"] == 2065


## ACC-M03-STATE-C08
@pytest.mark.parametrize(
    "key,value",
    [
        ("leadership", 101),
        ("nav_exp", -32769),
        ("age", True),
        ("post", "modern_role"),
        ("fleet_uid", -1),
    ],
)
def test_person_schema_rejects_corruption(key: str, value: object) -> None:
    sample = build_state(bytes(32117), "synthetic")
    bad = copy.deepcopy(sample)
    bad["persons"][0][key] = value
    assert not Draft202012Validator(schemas()["initial_state"]).is_valid(bad)


## ACC-M03-STATE-C14
def test_world_event_coordinate_stride():
    """手写两条XY/类型，不能将交错坐标当连续X数组。"""
    template = bytearray(32117)
    template[0x36E:0x376] = bytes.fromhex("0100020003000400")
    template[0x396:0x398] = bytes([7, 8])
    record = decode_record("WorldState", bytes(template), 0)
    assert record["event_x"][:2] == [1, 3]
    assert record["event_y"][:2] == [2, 4]
    assert record["event_types"][:2] == [7, 8]


def empty_template() -> bytearray:
    template = bytearray(32117)
    for family, offset in (("persons", 44), ("fleets", 42), ("ship-instances", 15)):
        base, count, stride = LAYOUTS[family]
        for index in range(count):
            template[base - 0xCA4 + index * stride + offset] = 255
    return template


## ACC-M03-STATE-C06、ACC-M03-LIFETIME-C14
def test_empty_reusable_slots_do_not_allocate_identity() -> None:
    state = build_state(empty_template(), "empty")
    for key in ("fleets", "ships", "inventories", "reserve_ships"):
        assert state[key] == []
    assert state["meta"]["next_uid"] == 1
    Draft202012Validator(schemas()["initial_state"]).validate(state)


## ACC-M03-STATE-C07
def test_dangling_indices_are_preserved_and_reported() -> None:
    template = empty_template()
    template[0x12B6 - 0xCA4 + 44] = 6
    template[0x5784 - 0xCA4 + 7] = 12
    template[0x5784 - 0xCA4 + 8] = 0x10
    exceptions = []
    state = build_state(template, "dangling", exceptions)
    assert state["persons"][0]["fleet_link"] == "dangling"
    assert state["persons"][0]["raw_fleet_index"] == 6
    assert state["persons"][0]["fleet_uid"] == -1
    assert state["reserve_ships"][0]["raw_ship_index"] == 12
    assert state["reserve_ships"][0]["ship_uid"] == -1
    assert any(
        entry["field"] == "raw_fleet_index" and entry["raw"] == 6
        for entry in exceptions
    )
    assert any(
        entry["field"] == "raw_ship_index" and entry["raw"] == 12
        for entry in exceptions
    )
    Draft202012Validator(schemas()["initial_state"]).validate(state)


## ACC-M03-STATE-C11
def test_static_dynamic_fields_have_one_owner() -> None:
    definitions = schemas()["initial_state"]["$defs"]
    for dynamic, static in [
        ("Person", "PersonDef"),
        ("PortLocation", "PortDef"),
        ("DiscoveryState", "DiscoveryDef"),
        ("ItemState", "ItemDef"),
    ]:
        assert set(definitions[dynamic]["properties"]) & set(
            definitions[static]["properties"]
        ) == {"id"}
    # 新通用水手写姓名和头像；新游戏十张藏宝图写两侧映射。
    assert "portrait_selector" in definitions["Person"]["properties"]
    assert "content" in definitions["DiscoveryState"]["properties"]
    assert "rating_or_discovery" in definitions["ItemState"]["properties"]


## ACC-M03-LIFETIME-C14
def test_inventory_follows_logical_slot_and_pending_ship_is_retained() -> None:
    template = empty_template()
    person = 0x12B6 - 0xCA4
    template[person + 44] = 2
    fleet = 0x2E76 - 0xCA4 + 2 * 133
    template[fleet + 42] = 0
    template[fleet + 43 + 3 * 9 + 7] = 9
    template[fleet + 43 + 3 * 9 + 8] = 0x10
    # 空槽残留船ID不得产生船槽对象或库存。
    template[fleet + 43 + 4 * 9 + 7] = 9
    for ship in (9, 12):
        template[0x5892 - 0xCA4 + ship * 22 + 15] = 0
    reserve = 0x5784 - 0xCA4 + 7 * 9
    template[reserve + 7] = 12
    template[reserve + 8] = 0x20
    struct.pack_into("<h", template, 0x52D4 - 0xCA4 + 3 * 30, 111)
    struct.pack_into("<h", template, 0x52D4 - 0xCA4 + 17 * 30, 222)
    exceptions = []
    state = build_state(template, "sparse", exceptions)
    assert [
        (row["slot"], row["ship_uid"], row["water"]) for row in state["inventories"]
    ] == [(3, 2009, 111), (17, 2012, 222)]
    assert [(row["slot"], row["uid"]) for row in state["fleets"][0]["ships"]] == [
        (3, 4023)
    ]
    assert state["reserve_ships"][0]["uid"] == 5007
    assert state["meta"]["next_uid"] == 5008
    assert any("pending20" in message["reason"] for message in exceptions)
    Draft202012Validator(schemas()["initial_state"]).validate(state)


## ACC-M03-STATE-C15
def test_source_fingerprint_ignores_checkout_newlines_but_tracks_contract(
    tmp_path: Path,
) -> None:
    repo = Path(__file__).resolve().parents[2]
    baseline = source_fingerprints(repo)
    for relative in baseline:
        destination = tmp_path / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(
            (repo / relative)
            .read_text(encoding="utf-8")
            .replace("\n", "\r\n")
            .encode("utf-8")
        )
    assert source_fingerprints(tmp_path) == baseline
    contract = tmp_path / "tools/schema/model_contract.py"
    contract.write_bytes(contract.read_bytes() + b"\r\n# changed contract\r\n")
    assert source_fingerprints(tmp_path) != baseline


## ACC-M03-STATE-C06
def test_pub_investigation_ff_is_whole_byte_sentinel() -> None:
    record = bytearray(19)
    record[16] = 255
    result = decode_record("PubNpc", record, 0, base=0)
    assert result["investigation_target"] == result["investigation_class"] == -1
    record[16] = 0xF1
    result = decode_record("PubNpc", record, 0, base=0)
    assert result["investigation_target"] == 1
    assert result["investigation_class"] == 15


## ACC-M03-STATE-C11
def test_static_tables_exclude_runtime_fields(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    main = bytearray(0x50000)
    main[0x2962D:0x29631] = bytes.fromhex("38848407")
    main[0x3D350 + 0x784 : 0x3D350 + 0x78E] = bytes(
        [6, 10, 17, 21, 26, 31, 33, 36, 40, 46]
    )
    # RC-156 中文 30E18/310D8：PUSH [BX-4D40h] 取 DS:B2C0[船型] 的介绍 MESSAGE 号 168..192。
    for offset in (0x30E18, 0x310D8):
        main[offset : offset + 4] = bytes.fromhex("ffb7c0b2")
    for identifier in range(25):
        struct.pack_into(
            "<H", main, 0x3D350 + 0xB2C0 + identifier * 2, 168 + identifier
        )
    message = bytearray(2 * 1022)
    struct.pack_into(">H", message, 168 * 2, 0x17BD)
    template = empty_template()
    # 中文第40实例为型号0模板：明确字节，不借用被测字段生成器写期望。
    start = 0x5892 - 0xCA4 + 40 * 22
    template[start + 16] = 0xB2
    struct.pack_into("<h", template, start + 18, 123)
    monkeypatch.setattr(
        state_tables, "read_inputs", lambda *args: (template, bytes(main), {})
    )
    monkeypatch.setattr(
        state_tables.Evidence,
        "source",
        lambda _self, name: bytes(message) if name == "MESSAGE.DAT" else bytes(100),
    )
    state_tables.build_tables(
        tmp_path / "project",
        tmp_path / "original",
        tmp_path / "research",
        False,
        Path(__file__).resolve().parents[2],
    )
    for table, names in STATIC_FIELDS.items():
        document = json.loads(
            (tmp_path / "project/data/tables" / (table + ".json")).read_text(
                encoding="utf-8"
            )
        )
        for row in document["entries"]:
            # 可选主角是静态菜单元数据；其余字段继续逐项严格限制，防止运行态污染。
            expected = set(names)
            if table == "persons" and row["id"] in (0, 1, 2, 3, 4, 5):
                expected.add("hero_choice_text_id")
                assert row["hero_choice_text_id"] == f"ui:hero.{row['id']}"
                # RC-259：可选主角带性别；原版六人里只有卡特琳娜（人物 1）是女性。
                expected.add("hero_gender")
                assert row["hero_gender"] == ("female" if row["id"] == 1 else "male")
            assert set(row) == expected
    persons = json.loads(
        (tmp_path / "project/data/tables/persons.json").read_text(encoding="utf-8")
    )
    assert not (
        {"fleet_uid", "loyalty", "wage_arrears", "skills"}
        & persons["entries"][0].keys()
    )
    ships = json.loads(
        (tmp_path / "project/data/tables/ship_types.json").read_text(encoding="utf-8")
    )
    first = ships["entries"][0]
    assert first["template_crew_capacity"] == 123
    assert first["template_material"] == 2
    assert first["template_wind_floor_disabled"] is True
    assert first["template_navigation_condition_32"] is True
    assert first["template_navigation_condition_128"] is True
    assert first["template_navigation_condition_8"] is False
    # MESSAGE.DAT 头部为大端记录偏移表。
    assert first["description_text_id"] == "dos-zh:MESSAGE.DAT:byte:000017BD"


## ACC-M03-STATE-C10
def test_nation_event_ports_preserve_all_seven_raw_bytes():
    """#84 中文国家+19..1F：外交记录，不再按运输填充丢弃。"""
    record = bytearray(32)
    record[25:32] = bytes([0, 41, 99, 129, 200, 254, 255])
    result = decode_record("NationState", record, 3, base=0)
    assert result["event_port_ids"] == [0, 41, 99, 129, 200, 254, 255]
    spec = schemas()["initial_state"]["$defs"]["NationState"]
    validator = Draft202012Validator(spec)
    assert validator.is_valid(result)
    for bad in ([-1] * 7, [256] * 7, [0] * 6, [0] * 8):
        assert not validator.is_valid({**result, "event_port_ids": bad})
