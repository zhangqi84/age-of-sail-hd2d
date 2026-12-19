"""T5a：从审定的有名字段声明生成严格 JSON Schema 和逐字段接口清单。"""

import json
from pathlib import Path
from tools.content.pack_policy import TABLES
from .pack_schema import PACK_SPEC
from .story_schema import runtime_slots_spec

from .model_contract import (
    COLLECTIONS,
    COLLECTION_LIMITS,
    MODELS,
    SINGLETONS,
    STATIC_FIELDS,
    STATIC_MODELS,
    VOYAGE_LOG,
    INVENTORY_SLOT_HEALTH,
)

ROOT = Path(__file__).resolve().parents[2]
EXTENSIBLE_COLLECTIONS = ("persons", "ports", "port_locations", "items", "discoveries")
ENTITY_ID = {"type": "integer", "minimum": 0, "maximum": 2147483647}
PACK_LIST = {
    "type": "array",
    "items": {
        "type": "object",
        "properties": {
            "id": {"type": "string", "pattern": "^[a-z][a-z0-9_]*$"},
            "version": {
                "type": "string",
                "pattern": r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$",
            },
            "sha256": {"type": "string", "pattern": "^[a-f0-9]{64}$"},
        },
        "required": ["id", "version", "sha256"],
        "additionalProperties": False,
    },
}


def object_schema(properties: dict) -> dict:
    return {
        "type": "object",
        "properties": properties,
        "required": list(properties),
        "additionalProperties": False,
    }


def field_schema(field: dict) -> dict:
    result = {
        key: field[key]
        for key in (
            "type",
            "minimum",
            "maximum",
            "enum",
            "minLength",
            "maxLength",
            "pattern",
        )
        if key in field
    }
    if "model" in field:
        result = {"$ref": "#/$defs/" + field["model"]}
    if field.get("reference") in TABLES:
        result["maximum"] = ENTITY_ID["maximum"]
    if "count" in field:
        result = {
            "type": "array",
            "items": result,
            "minItems": 0 if field.get("variable_length") else field["count"],
            "maxItems": field["count"],
        }
        if field.get("variable_length"):
            result["uniqueItems"] = True
    return result


def definitions() -> dict:
    result = {
        name: object_schema(
            {key: field_schema(field) for key, field in model["fields"].items()}
        )
        for name, model in MODELS.items()
    }
    # #67：可写港名缺省兼容旧档，空值不序列化。
    for name, model in MODELS.items():
        for key, field in model["fields"].items():
            if field.get("optional_empty") or field.get("optional_default"):
                result[name]["required"].remove(key)
    # K11 ST-2：旧数值bank继续可读；有名捕获引用/扩展槽使用可选覆盖记录。
    result["StoryState"]["properties"]["runtime_slots"] = runtime_slots_spec()
    result["Person"]["allOf"] = [
        {
            "if": {"properties": {"fleet_link": {"const": "fleet"}}},
            "then": {"properties": {"fleet_uid": {"minimum": 1}}},
            "else": {"properties": {"fleet_uid": {"const": -1}}},
        }
    ]
    result["FleetShip"]["allOf"] = [
        {
            "if": {"properties": {"ship_link": {"const": "dangling"}}},
            "then": {
                "properties": {
                    "ship_uid": {"const": -1},
                    "raw_ship_index": {"maximum": 254},
                }
            },
            "else": {"properties": {"ship_uid": {"minimum": 1}}},
        }
    ]
    result["ShipInventory"]["allOf"] = [
        {
            "if": {"properties": {"captain_id": {"const": -1}}},
            "then": {},
            "else": {"properties": {"delivery_port_id": {"const": -1}}},
        }
    ]
    for table, (name, source) in STATIC_MODELS.items():
        result[name] = object_schema(
            {
                key: field_schema(MODELS[source]["fields"][key])
                for key in STATIC_FIELDS[table]
            }
        )
    for table in EXTENSIBLE_COLLECTIONS:
        result[COLLECTIONS[table]]["properties"]["id"] = ENTITY_ID.copy()
    # #118：声明可选主角的显示键；没有声明的人物不会出现在新游戏菜单。
    result["PersonDef"]["properties"]["hero_choice_text_id"] = {
        "type": "string",
        "minLength": 1,
    }
    # RC-259：可选主角的性别，决定对主角的通用称呼（“先生”或“小姐”）；不写死人物 ID，扩展包的新主角照填（R9）。
    result["PersonDef"]["properties"]["hero_gender"] = {
        "type": "string",
        "enum": ["male", "female"],
    }
    result["PlayerState"]["properties"]["hero_id"] = ENTITY_ID.copy()
    for table in TABLES:
        if table not in STATIC_MODELS:
            continue
        spec = result[STATIC_MODELS[table][0]]
        spec["properties"]["id"] = ENTITY_ID.copy()
        spec["properties"]["key"] = {"type": "string", "minLength": 1}
        if "key" not in spec["required"]:
            spec["required"].append("key")
    result["TradeRegionDef"]["properties"]["sell_prices"] = {
        "type": "array",
        "items": object_schema(
            {
                "goods_id": ENTITY_ID.copy(),
                "price": {"type": "integer", "minimum": 0, "maximum": 65535},
            }
        ),
    }
    return result


def document(name: str, properties: dict) -> dict:
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "$defs": definitions(),
        **object_schema(
            {"schema": {"const": name}, "schema_version": {"const": 1}, **properties}
        ),
    }


TABLE_MODELS = {table: pair[0] for table, pair in STATIC_MODELS.items()}


def schemas() -> dict:
    props = {key: {"$ref": "#/$defs/" + name} for key, name in SINGLETONS.items()}
    props.update(
        {
            key: {
                "type": "array",
                "items": {"$ref": "#/$defs/" + name},
                "minItems": COLLECTION_LIMITS[key][0],
                "maxItems": COLLECTION_LIMITS[key][1],
            }
            for key, name in COLLECTIONS.items()
        }
    )
    props[VOYAGE_LOG[0]] = {
        "type": "array",
        "items": {"$ref": "#/$defs/" + VOYAGE_LOG[1]},
        "maxItems": VOYAGE_LOG[2],
    }
    residue = MODELS[INVENTORY_SLOT_HEALTH[1]]["fields"][INVENTORY_SLOT_HEALTH[2]]
    props[INVENTORY_SLOT_HEALTH[0]] = {
        "type": "array",
        "items": {
            "type": "integer",
            "minimum": residue["minimum"],
            "maximum": residue["maximum"],
        },
    }
    props["rng"] = object_schema(
        {
            name: {"type": "integer", "minimum": 0, "maximum": 4294967295}
            for name in ("main", "story")
        }
    )
    for table in EXTENSIBLE_COLLECTIONS:
        props[table].pop("minItems")
        props[table].pop("maxItems")
    props["rng"]["properties"]["ext"] = {
        "type": "integer",
        "minimum": 0,
        "maximum": 4294967295,
    }
    props["meta"] = object_schema(
        {
            "next_uid": {"type": "integer", "minimum": 1},
            "hero": ENTITY_ID.copy(),
            "data_version": {"type": "string"},
            "rules_version": {"enum": ["2", "1"]},
        }
    )
    props["meta"]["properties"]["content_packs"] = PACK_LIST
    result = {"initial_state": document("initial_state", props), "pack": PACK_SPEC}
    # #321：旧数据包与v3存档缺航海日志时按空列表（原版全FF）读入，故不列为必填。
    result["initial_state"]["required"].remove(VOYAGE_LOG[0])
    # 旧数据包与 v4 存档缺残留健康度表；读档时按当前数据包开局表补齐（SaveStore）。
    result["initial_state"]["required"].remove(INVENTORY_SLOT_HEALTH[0])
    for table, model in TABLE_MODELS.items():
        result[table] = document(
            table, {"entries": {"type": "array", "items": {"$ref": "#/$defs/" + model}}}
        )
    result["goods"] = document(
        "goods",
        {
            "entries": {
                "type": "array",
                "items": object_schema(
                    {
                        "id": ENTITY_ID.copy(),
                        "key": {"type": "string", "minLength": 1},
                        "name_text_id": {"type": "string"},
                        "category": {"type": "integer", "minimum": 0, "maximum": 9},
                    }
                ),
            }
        },
    )
    result["manifest"] = document(
        "manifest",
        {
            "data_version": {"type": "string", "minLength": 1},
            "verified": {"type": "boolean"},
            "files": {
                "type": "array",
                "items": object_schema(
                    {
                        "path": {
                            "type": "string",
                            "pattern": r"^(?:music/remaster/licenses/musescore_general_license\.md|(?:tables/[a-z_]+|initial_state)\.json|(?:maps|images|font|text|music|sfx|events|packs)/(?:[a-z0-9_-]+/)*[a-z0-9_-]+(?:\.idx)?\.(?:json|png|ogg))$",
                        },
                        "sha256": {"type": "string", "pattern": "^[a-f0-9]{64}$"},
                    }
                ),
            },
            "sources": {
                "type": "object",
                "additionalProperties": {"type": "string", "pattern": "^[a-f0-9]{64}$"},
            },
            "exceptions": {
                "type": "array",
                "items": object_schema(
                    {
                        "entity": {"type": "string"},
                        "field": {"type": "string"},
                        "raw": {},
                        "reason": {"type": "string"},
                    }
                ),
            },
            "limitations": {"type": "array", "items": {"type": "string"}},
        },
    )
    ending_line = object_schema(
        {
            "text_id": {"type": "string", "minLength": 1},
            "layout": {"type": "string", "enum": ["upper", "lower", "narration"]},
            "image": {"type": "integer", "minimum": -1},
            "source": object_schema(
                {
                    "file": {"type": "string", "enum": ["END.EXE"]},
                    "call_file_offset": {"type": "integer", "minimum": 0},
                }
            ),
        }
    )
    sequence = {"type": "array", "items": ending_line, "minItems": 1}
    result["ending_sequences"] = document(
        "ending_sequences",
        {
            "routes": {
                "type": "object",
                "minProperties": 1,
                "propertyNames": {"pattern": "^[0-9]+$"},
                "additionalProperties": sequence,
            },
            "history": sequence,
            "extra_175d": sequence,
        },
    )
    # #136：可选CI标记；正式清单无需新增字段。
    result["manifest"]["properties"]["synthetic"] = {"type": "boolean"}
    return result


def main() -> None:
    for name, schema in schemas().items():
        path = ROOT / "tools/schema" / (name.replace("_", "-") + ".schema.json")
        path.write_text(
            json.dumps(schema, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
            encoding="utf-8",
            newline="\n",
        )
    lines = [
        "# 逐字段模型契约",
        "",
        "M2-A #30 字段唯一归属（PR #29 裁决）：Person 姓名/头像由 dos-v3/fields/rules.json 通用水手 writer 写入，只留动态；PortLocation 名称有 dos-v2/lifecycle/five-string-writer-proof.json 的 SNR1:2AC8 写入，只留动态。港坐标无已证运行 writer，只留 PortDef。",
        "DiscoveryState.content 与 ItemState.rating_or_discovery 由 dos-v1/lifecycle/shared-initialization-loops.json 第三循环写入，只留动态。物品名称/图像/价格/类别及发现物坐标/难度/类别在现有目录无运行 writer，只留定义。后续若补证 writer，再按接口变更流程调整，不能维持两份可写真相。",
        "Person.DANGLING 与 RESERVED_FE 独立；FleetShip.ship_link=dangling（JSON 实际字符串 dangling）保留悬空目标，原始索引由 raw_fleet_index/raw_ship_index 保留；不伪造实体或运行行为。",
        "",
        "由 `tools/schema/model_contract.py` 生成。每个字段只有一个写入领域；JSON Schema 是结构与范围的机器版本。",
        "",
        "偏移只属于离线导入元数据。引用指向固定实体的 id 或可重用实体的 uid，空引用 -1。",
        "",
    ]
    for name, model in MODELS.items():
        lines.extend(
            [
                "## " + name,
                "",
                "原记录族：`" + model["family"] + "`。",
                "",
                "|字段|类型/表示范围|原记录偏移|写入者|",
                "|---|---|---|---|",
            ]
        )
        for key, field in model["fields"].items():
            typename = field.get("model", field["type"])
            if "count" in field:
                typename += "[" + str(field["count"]) + "]"
            if name == "TradeRegionDef" and key == "sell_prices":
                typename = "Array[{goods_id:int,price:int}]；按 goods_id 升序"
            bounds = str(field.get("enum", "")) or (
                f"{field['minimum']}..{field['maximum']}" if "minimum" in field else ""
            )
            if field.get("reference") in TABLES or (
                key == "id"
                and name
                in {COLLECTIONS[t] for t in EXTENSIBLE_COLLECTIONS}
                | {pair[0] for t, pair in STATIC_MODELS.items() if t in TABLES}
            ):
                bounds = f"{field.get('minimum', 0)}..2147483647；原导入位宽另保留"
            offset = field.get("offset")
            origin = field.get(
                "origin", "现代身份/派生" if offset is None else f"0x{offset:02X}"
            )
            if "mask" in field:
                origin += f" mask=0x{field['mask']:X}"
            if field.get("needs_research"):
                origin += "；needs-research：原样保留，不赋业务含义"
            lines.append(
                f"|`{key}`|{typename} {bounds}|{origin}|{field.get('owner') or model['owner']}|"
            )
        if name == "StoryState":
            lines.append(
                "|`runtime_slots`|可选 Array[{bank,name,kind,value,reference}]|有名实体/字段覆盖；缺省时仅数值槽；同一bank/name唯一。保留键 `system:sea_day_entry`（海上日入口同日去重：seen/year/month/day，缺省 0；读档后在海上补做一次当日检查，中文1B445→204C0，TIME-3）（CONTRACT 10）|K11|"
            )
        lines.append("")
    lines.extend(
        [
            "## 内容包与随机源（#42）",
            "",
            "## EndingSequences（#157，只读内容表）",
            "",
            "`tables/ending_sequences.json`：routes按原主角ID字符串索引；history与extra_175d均为有序数组。",
            "每项text_id引用文本包；layout为upper/lower/narration；image为END图号或-1（未绑定）；source保留END.EXE调用文件偏移。",
            "只存引用与顺序，不复制原文字。条数按内容遍历，不成为运行时上限。",
            "",
            "- `RngSet.ext`：main 算法的独立 uint32 状态，JSON `rng.ext`；新游戏取 main 初值 XOR `0x5A5A5A5A`，不推进 main。",
            "- `SaveMeta.content_packs`：`[{id,version,sha256}]`；保存已启用扩展包，原版由 `data_version` 绑定。",
            "- 新游戏写入上述字段；旧格式缺省时推导 ext，但未使用 ext 前保留旧序列化形状，确保原版状态回归。",
            "- 定义表的 `key` 是只读身份，动态记录继续仅使用 id，避免重复真相。",
            "- `ItemDef.permit_nation_id`：-1 表示非免税证，0..5 表示六国；MOD06 EN29EB7 的原版物品0x23..0x28仅在导入器判断。",
            "",
            "## StoryTextContext（事件临时视图，非 GameState 持久字段）",
            "",
            "|字段|类型|写入者/生命周期|",
            "|---|---|---|",
            "|`colony_name_text_id`|text_id|K11；绑定殖民地时加载共享临时名称，再次绑定替换同一内容；不是固定实体快照|",
            "",
            "原版 binding type18 的名称视图；来源 resource-catalog/dos-v1 fixed177-colony-record、binding-validity-ledger。",
            "type19 通过 `GoodsDef.name_text_id` 的名称引用单元读取；引用单元与解引用后的文本必须区分。",
            "",
        ]
    )
    (ROOT / "docs/architecture/data-fields.md").write_text(
        "\n".join(lines), encoding="utf-8", newline="\n"
    )


if __name__ == "__main__":
    main()
