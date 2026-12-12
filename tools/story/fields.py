"""离线字段翻译；原版偏移不进入事件执行器的字段访问接口。

有名视图可由几个已命名位域组成，不能把一个位域误当整个原始字节。
本文只建立绑定时的字段，不替代后续控制流中的引用传播与类型校验。
"""

from tools.schema.model_contract import MODELS


# 原版类型码只属于导入器；不用于划分新内容的实体 ID 区间。
BINDING_MODELS = {
    0: ("NationState",),
    1: ("HeroFame",),
    2: ("PlayerState",),
    3: ("Person", "PersonDef"),
    4: ("Notable",),
    5: ("PubNpc",),
    6: ("PartyState",),
    7: ("FleetShip",),
    8: ("Fleet",),
    9: ("ShipInventory",),
    10: ("Ship",),
    11: ("ShipTypeDef",),
    12: ("PortLocation", "PortDef"),
    13: ("PortState",),
    14: ("TradeRegionDef",),
    15: ("UsedShipStock",),
    16: ("DiscoveryState", "DiscoveryDef"),
    17: ("ItemState", "ItemDef"),
}


# #322：剧情把字段引用当普通数值运算时，按原版 DC 处理函数 3710B 换算 DS 地址。
# 只登记已核类别（跳表第 8 项 371D4..371DF：DS:2E76 + 0x85*槽）与已核字段 world_x/world_y（+0/+2，
# SNR6:13FC..140F 的坐标复制）；全剧本实际走到的只有 SNR6:158C（见 docs/research/reference-address.md）。
# 其余组合执行时仍报错。
REFERENCE_ADDRESSES = {
    8: {
        "kind": "fleet",
        "base": 0x2E76,
        "stride": 0x85,
        "fields": ("world_x", "world_y"),
        "source": "中文MAIN 3710B 跳表第8项 371D4..371DF",
    },
}


def reference_address_table() -> dict:
    """实体类别 → 原 DS 基址、步长与有名字段原偏移；偏移取自模型合同。"""
    table = {}
    for binding_type, spec in REFERENCE_ADDRESSES.items():
        (model,) = BINDING_MODELS[binding_type]
        fields = {}
        for name in spec["fields"]:
            offset = MODELS[model]["fields"][name].get("offset")
            if offset is None:
                raise ValueError(f"地址表字段缺原偏移：{model}.{name}")
            fields[f"{model}.{name}"] = offset
        table[spec["kind"]] = {
            "base": spec["base"],
            "stride": spec["stride"],
            "fields": fields,
        }
    return table


def entity_ref(kind: str, value: int | str | dict, registry: dict[str, int]) -> dict:
    """人工事件 key 和原版 ID 共用唯一解析入口；未知 key 不补号。"""
    if isinstance(value, dict):
        if (
            set(value) != {"capture_variable"}
            or not isinstance(value["capture_variable"], str)
            or not value["capture_variable"]
        ):
            raise ValueError("动态实体必须显式捕获命名变量")
        return {
            "kind": kind,
            "capture_id": {
                "kind": "variable",
                "name": value["capture_variable"],
                "truncate_bits": 8,
            },
        }
    if isinstance(value, str):
        pieces = value.split(":", 2)
        if len(pieces) != 3 or pieces[1] != kind or not all(pieces):
            raise ValueError(f"实体 key 类别不符：{value}")
        if value not in registry:
            raise ValueError(f"未登记实体 key：{value}")
        value = registry[value]
    if type(value) is not int or value < 0:
        raise ValueError("实体 ID 必须是非负整数")
    return {"kind": kind, "_id": value}


def field_view(binding_type: int, offset: int) -> dict:
    """从模型生成有名投影，保留数值位宽/符号与位域掩码，不创建内存镜像。"""
    if binding_type == 18 and offset == 0:
        # resource-catalog/dos-v1: fixed177-colony-record 的 0..15 名称；
        # binding-validity-ledger: 再次绑定替换同一临时内容，不能伪装固定实体引用。
        return {
            "owner_policy": "shared_loaded_colony",
            "parts": [
                {"field": "StoryTextContext.colony_name_text_id", "value_kind": "text"}
            ],
        }
    if binding_type == 19 and offset == 0:
        # MOD09:A:opcode:04：绑定的是名称引用单元，不是隐式解引用后的文本。
        return {
            "owner_policy": "goods_name_reference_cell",
            "parts": [
                {"field": "GoodsDef.name_text_id", "value_kind": "text_reference"}
            ],
        }
    parts = []
    for model in BINDING_MODELS.get(binding_type, ()):
        for name, description in MODELS[model]["fields"].items():
            base = description.get("offset")
            if base is None or offset < base:
                continue
            # 变长技能字符串列表等并非原版连续数值数组。
            numeric_array = (
                "count" in description
                and description["type"] in ("integer", "boolean")
                and not description.get("bit_array")
            )
            width = description.get("width", 1)
            count = description["count"] if numeric_array else 1
            delta = offset - base
            if delta >= width * count or delta % width:
                continue
            # FleetLink 与 ShipLink 的派生 UID/标签不与原始槽号并列打包。
            if model == "Person" and name in ("fleet_link", "fleet_uid"):
                continue
            if model == "FleetShip" and name == "ship_uid":
                continue
            path = f"{model}.{name}"
            if numeric_array:
                path += f"[{delta // width}]"
            if description["type"] == "string":
                part = {
                    "field": path,
                    "value_kind": "text" if name.endswith("text_id") else "enum",
                }
            else:
                part = {
                    "field": path,
                    "width_bits": width * 8,
                    "signed": description.get("signed", False),
                }
            if "mask" in description:
                part.update(mask=description["mask"], shift=description.get("shift", 0))
            if description["type"] == "boolean":
                part["value_kind"] = "boolean"
            if description.get("bit_array"):
                part.update(bit_array_count=description["count"])
            if description.get("needs_research"):
                part.update(
                    semantics="needs-research",
                    diagnostic="研究明确保留的未知条件位，不赋业务含义",
                )
            if model == "Person" and name == "post":
                # 与 state_tables.decode_record 的已用原版枚举编码一致；不推广到其他枚举。
                part.update(
                    width_bits=8,
                    codes={key: index for index, key in enumerate(description["enum"])},
                )
            parts.append(part)
    if not parts:
        raise ValueError(f"字段无有名映射：类型 {binding_type} / 偏移 0x{offset:02X}")
    return {
        "owner_policy": "capture_fleet_or_reserve_slot"
        if binding_type == 7
        else "singleton"
        if binding_type in (2, 6)
        else "capture_entity",
        "parts": sorted(parts, key=lambda part: part["field"]),
    }


def translate_bindings(nodes: list[dict]) -> tuple[dict, list[dict]]:
    """收集全部失败，禁止留下半成功的无诊断转换。"""
    result, errors = {}, []
    for node in nodes:
        raw = bytes.fromhex(node["raw_hex"])
        if raw[0] not in (0xD0, 0xDC):
            continue
        try:
            if len(raw) != 5:
                raise ValueError("截断的绑定指令")
            result[node["node_id"]] = {
                "destination_slot": raw[1],
                "entity_selection": {
                    "capture": "u8_slot_value" if raw[0] == 0xD0 else "literal",
                    "value": raw[3],
                },
                "view": field_view(raw[2], raw[4]),
            }
        except ValueError as exc:
            errors.append({"id": node["node_id"], "reason": str(exc)})
    return result, errors


def shifted_view(binding_type: int, offset: int) -> dict:
    """游标允许数组末后一位，但不因此允许解引用；读写仍走 field_view。"""
    try:
        return field_view(binding_type, offset)
    except ValueError:
        candidates = []
        for model in BINDING_MODELS.get(binding_type, ()):
            for name, field in MODELS[model]["fields"].items():
                if (
                    field["type"] == "integer"
                    and "count" in field
                    and "offset" in field
                    and offset
                    == field["offset"] + field.get("width", 1) * field["count"]
                ):
                    candidates.append(f"{model}.{name}")
        if len(candidates) != 1:
            raise
        return {
            "owner_policy": "retain_captured_owner",
            "parts": [{"field": candidates[0] + "[length]", "value_kind": "array_end"}],
        }
