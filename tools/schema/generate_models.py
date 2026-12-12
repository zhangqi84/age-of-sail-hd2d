"""T6：根据字段契约生成强类型数据类，不生成任何业务规则。"""

import json
import re
import subprocess
import sys
from pathlib import Path

from .generate import schemas
from tools.content.pack_policy import TABLES
from .model_contract import (
    MODELS,
    COLLECTIONS,
    COLLECTION_LIMITS,
    SINGLETONS,
    STATIC_FIELDS,
    STATIC_MODELS,
    ORIGINAL_NONE_BYTE,
)

ROOT = Path(__file__).resolve().parents[2]


def snake(name: str) -> str:
    return re.sub(r"(?<!^)(?=[A-Z])", "_", name).lower()


def main() -> None:
    definitions = schemas()["initial_state"]["$defs"]
    catalog = (
        "# gdlint: disable=max-file-lines,max-line-length\n# K03/C-8：无 K02 依赖的纯结构契约；正则保留单行，由 tools/schema/generate_models.py 生成。\nclass_name ContentSpecs\nextends RefCounted\n\nconst DEFINITIONS: Dictionary = "
        + json.dumps(definitions, ensure_ascii=False, indent=2)
        + "\n\nconst INITIAL: Dictionary = "
        + json.dumps(
            {
                k: v
                for k, v in schemas()["initial_state"].items()
                if k not in ("$defs", "$schema")
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n"
    )
    (ROOT / "core/model").mkdir(parents=True, exist_ok=True)
    catalog += (
        "\nconst CITY_MAP: Dictionary = "
        + json.dumps(
            json.loads((ROOT / "tools/schema/city-map.schema.json").read_text("utf-8")),
            ensure_ascii=False,
            indent=2,
        )
        + "\n"
    )
    catalog += (
        "\nconst DOCUMENTS: Dictionary = "
        + json.dumps(
            {
                name: {k: v for k, v in spec.items() if k not in ("$defs", "$schema")}
                for name, spec in schemas().items()
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n"
    )
    (ROOT / "core/data/content_specs.gd").write_text(
        catalog
        + "\n# 仅校验原版保留 ID 集合，扩展不受此数量限制。\nconst ORIGINAL_COLLECTION_COUNTS: Dictionary = "
        + json.dumps(
            {
                k: v[1]
                for k, v in COLLECTION_LIMITS.items()
                if k in ("persons", "items", "ports", "port_locations", "discoveries")
            }
        )
        + "\n",
        encoding="utf-8",
        newline="\n",
    )
    references = {
        name: {
            key: {
                "target": field["reference"],
                "array": "count" in field,
                **(
                    {"default": field["default"]}
                    if field.get("optional_default")
                    else {}
                ),
                **({"none_byte": True} if field.get("none_byte") else {}),
                **(
                    {"sentinel_values": field["sentinel_values"]}
                    if field.get("sentinel_values")
                    else {}
                ),
            }
            for key, field in model["fields"].items()
            if "reference" in field
        }
        for name, model in MODELS.items()
    }
    reference_text = "# K02：由字段契约生成的外键声明。\nclass_name StateReferenceSpecs\nextends RefCounted\n\n"
    reference_text += f"## #251：原版字节空引用；只适用于字段显式声明的 none_byte。\nconst NONE_BYTE: int = {ORIGINAL_NONE_BYTE}\n\n"
    for name, value in (
        ("COLLECTIONS", COLLECTIONS),
        ("SINGLETONS", SINGLETONS),
        ("REFERENCES", references),
    ):
        reference_text += (
            "const "
            + name
            + ": Dictionary = "
            + json.dumps(value, ensure_ascii=False, indent=2)
            + "\n"
        )
    (ROOT / "core/model/state_reference_specs.gd").write_text(
        reference_text, encoding="utf-8", newline="\n"
    )
    (ROOT / "core/data").mkdir(parents=True, exist_ok=True)
    for table, (class_name, source) in STATIC_MODELS.items():
        static_fields = {
            key: MODELS[source]["fields"][key] for key in STATIC_FIELDS[table]
        }
        if table in TABLES:
            static_fields["key"] = {"type": "string"}
        lines = [
            "# C-8：静态定义只读副本；字段来自数据契约。",
            "class_name " + class_name,
            "extends RefCounted",
            "",
            "",
        ]
        for key, field in static_fields.items():
            if table == "trade_regions" and key == "sell_prices":
                lines.extend(
                    [
                        "var sell_prices: Array[Dictionary]:",
                        "\tget:",
                        "\t\tvar result: Array[Dictionary] = []",
                        '\t\tvar values: Array = _values["sell_prices"]',
                        "\t\tresult.assign(values.duplicate(true))",
                        "\t\treturn result",
                        "",
                    ]
                )
                continue
            kind = {"integer": "int", "boolean": "bool", "string": "String"}[
                field["type"]
            ]
            if "count" in field:
                lines.extend(
                    [
                        f"var {key}: Array[{kind}]:",
                        "\tget:",
                        f'\t\tvar values: Array = _values["{key}"]',
                        f"\t\tvar result: Array[{kind}] = []",
                        "\t\tresult.assign(values)",
                        "\t\treturn result",
                        "",
                    ]
                )
            else:
                lines.extend(
                    [
                        f"var {key}: {kind}:",
                        "\tget:",
                        f'\t\treturn _values["{key}"]',
                        "",
                    ]
                )
        name_key = "first_name_text_id" if source == "Person" else "name_text_id"
        if name_key in static_fields:
            lines.extend(
                [
                    "var name: TextRef:",
                    "\tget:",
                    f"\t\treturn TextRef.of(StringName({name_key}))",
                    "",
                ]
            )
        lines.extend(
            [
                "var _values: Dictionary = {}",
                "",
                "",
                "func _init(values: Dictionary = {}) -> void:",
                "\t_values = values.duplicate(true)",
                "",
            ]
        )
        if class_name == "ShipTypeDef":
            lines.extend(
                [
                    "",
                    "## MOD03:DOS-CH:FIELD:ship-types:04；原单位十人。",
                    "func max_crew_count() -> int:",
                    "\treturn max_crew_tens * 10",
                    "",
                ]
            )
        if class_name == "TradeRegionDef":
            lines.extend(
                [
                    "",
                    "## ID 集合查找，不把稀疏商品 ID 当数组下标。",
                    "func sell_price(goods_id: int) -> int:",
                    "\tfor row: Dictionary in sell_prices:",
                    '\t\tif row["goods_id"] == goods_id:',
                    '\t\t\treturn row["price"]',
                    '\tDiagnostics.error(&"data.region_price_missing", {"goods_id": goods_id})',
                    "\treturn -1",
                    "",
                ]
            )
        (ROOT / "core/data" / (snake(class_name) + ".gd")).write_text(
            "\n".join(lines), encoding="utf-8", newline="\n"
        )
    for name, model in MODELS.items():
        if name.endswith("Def"):
            continue
        fields = model["fields"]
        lines = [
            "# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。",
            "# 原记录族：MOD03:DOS-CH:FIELD:" + model["family"],
            "class_name " + name,
            "extends RefCounted",
            "",
        ]
        if name == "StoryState":
            lines.append(
                "# K11：有名引用与扩展变量的持久覆盖；旧数值槽格式保持兼容。\nvar runtime_slots: Array[Dictionary] = []"
            )
        if name == "Person":
            lines.extend(
                [
                    "enum FleetLink { NONE, FLEET, RESERVED_FE, DANGLING }",
                    "enum Post { UNEMPLOYED, ADMIRAL, CAPTAIN, FIRST_MATE, ACCOUNTANT, CHIEF_NAVIGATOR, UNASSIGNED }",
                    'const FLEET_LINK_KEYS: Array[String] = ["none", "fleet", "reserved_fe", "dangling"]',
                    'const POST_KEYS: Array[String] = ["unemployed", "admiral", "captain", "first_mate", "accountant", "chief_navigator", "unassigned"]',
                    "",
                ]
            )
        for key, field in fields.items():
            kind = field.get(
                "model",
                {
                    "integer": "int",
                    "boolean": "bool",
                    "string": "String",
                    "object": "Dictionary",
                }[field["type"]],
            )
            if "count" in field:
                kind = "Array[" + kind + "]"
            default = (
                "[]"
                if "count" in field
                else {"int": "0", "bool": "false", "String": '""'}.get(kind, "null")
            )
            if field.get("optional_default"):
                default = str(field["default"])
            if name == "Person" and key in ("fleet_link", "post"):
                kind = "FleetLink" if key == "fleet_link" else "Post"
                default = "FleetLink.NONE" if key == "fleet_link" else "Post.UNEMPLOYED"
            offset = field.get("offset")
            origin = field.get(
                "origin",
                "现代身份/派生"
                if offset is None
                else f"{model['family']}:{offset:02X}",
            )
            lines.extend(
                [
                    "## "
                    + origin
                    + "；写入者 "
                    + (field.get("owner") or model["owner"])
                    + (
                        "；TODO(needs-research)：未知条件位原样保留，不赋业务含义"
                        if field.get("needs_research")
                        else ""
                    ),
                    f"var {key}: {kind} = {default}",
                ]
            )
        if name == "Person":
            lines.extend(
                [
                    "",
                    "var first_name: TextRef:",
                    "\tget:",
                    "\t\treturn TextRef.of(StringName(first_name_text_id))",
                ]
            )
        lines.extend(
            ["", "", "func to_dict() -> Dictionary:", "\tvar result: Dictionary = {}"]
        )
        for key, field in fields.items():
            if name == "Person" and key in ("fleet_link", "post"):
                keys = "FLEET_LINK_KEYS" if key == "fleet_link" else "POST_KEYS"
                lines.append(f'\tresult["{key}"] = {keys}[{key}]')
            elif field.get("optional_default"):
                lines.extend(
                    [
                        f"\tif {key} != {field['default']}:",
                        f'\t\tresult["{key}"] = {key}',
                    ]
                )
            elif field.get("optional_empty"):
                lines.extend(
                    [f"\tif not {key}.is_empty():", f'\t\tresult["{key}"] = {key}']
                )
            elif "model" in field:
                lines.extend(
                    [
                        f"\tvar {key}_rows: Array[Dictionary] = []",
                        f"\tfor entry: {field['model']} in {key}:",
                        f"\t\t{key}_rows.append(entry.to_dict())",
                        f'\tresult["{key}"] = {key}_rows',
                    ]
                )
            else:
                lines.append(
                    f'\tresult["{key}"] = {key}'
                    + (".duplicate()" if "count" in field else "")
                )
        if name == "StoryState":
            lines.extend(
                [
                    "\tif not runtime_slots.is_empty():",
                    '\t\tresult["runtime_slots"] = runtime_slots.duplicate(true)',
                ]
            )
        lines.extend(
            [
                "\treturn result",
                "",
                "",
                f"static func from_dict(data: Dictionary) -> {name}:",
                f'\tvar spec: Dictionary = ContentSpecs.DEFINITIONS["{name}"]',
                "\tif not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):",
                "\t\treturn null",
            ]
        )
        if name == "Person":
            lines.extend(
                [
                    '\tvar link: String = data["fleet_link"]',
                    '\tvar fleet: int = data["fleet_uid"]',
                    '\tif (link == "fleet" and fleet < 1) or (link != "fleet" and fleet != -1):',
                    '\t\tDiagnostics.error(&"model.fleet_link")',
                    "\t\treturn null",
                ]
            )
        lines.append(f"\tvar result: {name} = {name}.new()")
        for key, field in fields.items():
            if name == "Person" and key in ("fleet_link", "post"):
                enum_name = "FleetLink" if key == "fleet_link" else "Post"
                keys = "FLEET_LINK_KEYS" if key == "fleet_link" else "POST_KEYS"
                lines.extend(
                    [
                        f'\tvar {key}_key: String = data["{key}"]',
                        f"\tresult.{key} = {keys}.find({key}_key) as {enum_name}",
                    ]
                )
            elif field.get("optional_default"):
                lines.append(f'\tresult.{key} = data.get("{key}", {field["default"]})')
            elif field.get("optional_empty"):
                lines.append(f'\tresult.{key} = data.get("{key}", "")')
            elif "count" in field:
                lines.append(f'\tvar {key}_values: Array = data["{key}"]')
                if "model" in field:
                    lines.extend(
                        [
                            f"\tfor entry: Dictionary in {key}_values:",
                            f"\t\tresult.{key}.append({field['model']}.from_dict(entry))",
                        ]
                    )
                else:
                    lines.append(f"\tresult.{key}.assign({key}_values)")
            else:
                lines.append(f'\tresult.{key} = data["{key}"]')
        if name == "StoryState":
            lines.extend(
                [
                    '\tvar slots: Array = data.get("runtime_slots", [])',
                    "\tvar seen: Dictionary = {}",
                    "\tfor slot: Dictionary in slots:",
                    '\t\tvar identity: String = JSON.stringify([slot["bank"], slot["name"]])',
                    "\t\tif seen.has(identity):",
                    '\t\t\tDiagnostics.error(&"story.duplicate_slot")',
                    "\t\t\treturn null",
                    "\t\tseen[identity] = true",
                    "\tvar normalized: Array = _slot_json(slots)",
                    "\tresult.runtime_slots.assign(normalized)",
                ]
            )
        lines.extend(["\treturn result", ""])
        if name == "StoryState":
            lines.extend(
                [
                    "",
                    "# Schema校验后的引用JSON只含整数；恢复静态数值类型，避免字典身份受float影响。",
                    "static func _slot_json(value: Variant) -> Variant:",
                    "\tif value is float:",
                    "\t\tvar number: float = value",
                    "\t\treturn int(number)",
                    "\tif value is Array:",
                    "\t\tvar result: Array = []",
                    "\t\tfor child: Variant in value: result.append(_slot_json(child))",
                    "\t\treturn result",
                    "\tif value is Dictionary:",
                    "\t\tvar result: Dictionary = {}",
                    "\t\tvar record: Dictionary = value",
                    "\t\tfor key: String in record: result[key] = _slot_json(record[key])",
                    "\t\treturn result",
                    "\treturn value",
                    "",
                ]
            )

        (ROOT / "core/model" / (snake(name) + ".gd")).write_text(
            "\n".join(lines), encoding="utf-8", newline="\n"
        )

    generated = ["core/data/content_specs.gd", "core/model/state_reference_specs.gd"]
    generated += [
        "core/data/" + snake(pair[0]) + ".gd" for pair in STATIC_MODELS.values()
    ]
    generated += [
        "core/model/" + snake(name) + ".gd"
        for name in MODELS
        if not name.endswith("Def")
    ]
    subprocess.run(
        [sys.executable, "-m", "gdtoolkit.formatter", *generated], cwd=ROOT, check=True
    )


if __name__ == "__main__":
    main()
