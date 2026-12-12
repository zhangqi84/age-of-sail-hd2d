"""事件格式的机器契约与图引用验证，原版转换和人工事件共用。"""

import json
from pathlib import Path

from jsonschema import Draft202012Validator

from .ops import NATIVES
from .schema_parts import definitions, native_contracts, ref


def schema() -> dict:
    string = {"type": "string", "minLength": 1}
    obj = {"type": "object"}
    integer = {"type": "integer", "minimum": 0}
    expression = {
        "type": "object",
        "required": ["kind"],
        "properties": {
            "kind": {
                "enum": ["literal", "variable", "flag", "state", "reference_value"]
            },
            "value": {"type": "integer"},
            "name": string,
            "variable": string,
            "cases": {"type": "array", "minItems": 1, "items": ref("access_case")},
            "on_unmatched": {"const": "diagnostic_error"},
        },
        "additionalProperties": False,
        "allOf": [
            {
                "if": {"properties": {"kind": {"const": kind}}},
                "then": {"required": required},
            }
            for kind, required in (
                ("literal", ["value"]),
                ("variable", ["name"]),
                ("flag", ["name"]),
                ("state", ["name"]),
                ("reference_value", ["variable", "cases", "on_unmatched"]),
            )
        ],
    }
    expr = {"$ref": "#/$defs/expression"}
    required = {
        "assign": ["target", "value", "width_bits", "value_width_bits"],
        "assign_text": ["target", "value"],
        "arithmetic": ["target", "operator", "value", "width_bits", "signed"],
        "if": ["condition"],
        "jump": [],
        "end": [],
        "native": ["command", "args"],
        "capture_array_index": [
            "target",
            "index",
            "array",
            "initial_index",
            "index_modulus",
            "guard",
            "capture_key",
        ],
        "select_array_element": [
            "target",
            "index",
            "array",
            "initial_index",
            "index_modulus",
            "guard",
        ],
        "say": ["text_id"],
        "choose": ["options", "target"],
        "call_service": ["service", "method", "args"],
    }
    node = {
        "type": "object",
        "required": ["op", "successors"],
        "dependentRequired": {
            "reference_cases": ["reference_policy"],
            "reference_policy": ["reference_cases"],
        },
        "additionalProperties": False,
        "properties": {
            "op": {"enum": list(required)},
            "successors": {"type": "array", "items": string},
            "metadata": obj,
            "target": ref("writable"),
            "value": expr,
            "index": expr,
            "operator": {
                "enum": ["add", "subtract", "multiply", "divide", "bit_or", "bit_and"]
            },
            "width_bits": {"enum": [1, 8, 16]},
            "value_width_bits": {"enum": [8, 16]},
            "signed": {"const": False},
            "condition": {
                "type": "object",
                "required": ["operator", "left", "right", "width_bits", "signed"],
                "additionalProperties": False,
                "properties": {
                    "operator": {
                        "enum": [
                            "equal",
                            "not_equal",
                            "greater_or_equal",
                            "less_or_equal",
                        ]
                    },
                    "left": expr,
                    "right": expr,
                    "width_bits": {"enum": [1, 8, 16]},
                    "left_width_bits": {"enum": [8, 16]},
                    "right_width_bits": {"enum": [8, 16]},
                    "signed": {"const": False},
                },
            },
            "command": {"enum": [f"{code:02x}" for code in NATIVES]},
            "args": obj,
            "reference_cases": {
                "type": "array",
                "minItems": 1,
                "items": ref("shift_case"),
            },
            "reference_policy": {"const": "retain_captured_owner_or_diagnostic_error"},
            "array": string,
            "initial_index": integer,
            "index_modulus": {"enum": [32768, 65536]},
            "guard": {"const": "integer_index_and_actual_array_bounds"},
            "capture_key": string,
            "paired": {"const": True},
            "diagnostic": string,
            "semantics": {"const": "needs-research"},
            "text_id": string,
            "options": {
                "type": "array",
                "minItems": 1,
                "items": {
                    "type": "object",
                    "required": ["text_id", "value"],
                    "additionalProperties": False,
                    "properties": {"text_id": string, "value": {"type": "integer"}},
                },
            },
            "service": string,
            "method": string,
        },
        "allOf": [
            {"if": {"properties": {"op": {"const": op}}}, "then": {"required": keys}}
            for op, keys in required.items()
        ]
        + [
            {
                "if": {"properties": {"op": {"const": op}}},
                "then": {
                    "properties": {"successors": {"minItems": count, "maxItems": count}}
                },
            }
            for op, count in (("if", 2), ("end", 0), ("jump", 1))
        ]
        + native_contracts(),
    }
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "$id": "https://newkoukai2.local/schemas/event-script.schema.json",
        "title": "项目事件脚本",
        "type": "object",
        "additionalProperties": False,
        "required": ["format_version", "script", "entries", "nodes"],
        "$defs": {"expression": expression, "node": node, **definitions()},
        "properties": {
            "format_version": {"const": 1},
            "script": string,
            # #322：引用当数值运算时的原 DS 地址换算表（实体类别 → 基址、步长、字段原偏移）。
            "reference_addresses": {
                "type": "object",
                "additionalProperties": {
                    "type": "object",
                    "additionalProperties": False,
                    "required": ["base", "stride", "fields"],
                    "properties": {
                        "base": {"type": "integer", "minimum": 0, "maximum": 65535},
                        "stride": {"type": "integer", "minimum": 1, "maximum": 65535},
                        "fields": {
                            "type": "object",
                            "minProperties": 1,
                            "additionalProperties": {
                                "type": "integer",
                                "minimum": 0,
                                "maximum": 255,
                            },
                        },
                    },
                },
            },
            "entries": {
                "type": "array",
                "items": {
                    "type": "object",
                    "required": [
                        "id",
                        "trigger",
                        "scope",
                        "chapter",
                        "section",
                        "start",
                    ],
                    "additionalProperties": False,
                    "properties": {
                        "id": string,
                        "scope": {"enum": ["public", "personal"]},
                        "chapter": integer,
                        "section": integer,
                        "start": string,
                        "metadata": obj,
                        "trigger": {
                            "type": "object",
                            "required": ["kind", "params"],
                            "additionalProperties": False,
                            "properties": {"kind": string, "params": obj},
                        },
                    },
                },
            },
            "nodes": {
                "type": "object",
                "additionalProperties": {"$ref": "#/$defs/node"},
            },
        },
    }


FORBIDDEN_RUNTIME_KEYS = {
    "raw_hex",
    "source_offset",
    "source_id",
    "field_offset",
    "binding_type",
    "text_index",
}


def validate_script(script: dict) -> None:
    def visit(value):
        if isinstance(value, dict):
            for key, child in value.items():
                if key == "metadata":
                    continue
                if key in FORBIDDEN_RUNTIME_KEYS:
                    raise ValueError("原版元数据进入执行字段：" + key)
                visit(child)
        elif isinstance(value, list):
            for child in value:
                visit(child)

    visit(script)
    Draft202012Validator(schema()).validate(script)
    nodes = script["nodes"]
    entries = script["entries"]
    if len({entry["id"] for entry in entries}) != len(entries):
        raise ValueError("入口 ID 重复")
    for identifier in [entry["start"] for entry in entries] + [
        s for n in nodes.values() for s in n["successors"]
    ]:
        if identifier not in nodes:
            raise ValueError("悬空事件节点：" + identifier)


def main() -> None:
    path = (
        Path(__file__).resolve().parents[2]
        / "docs/architecture/schemas/event-script.schema.json"
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(schema(), ensure_ascii=False, sort_keys=True, indent=2) + "\n",
        encoding="utf-8",
        newline="\n",
    )


if __name__ == "__main__":
    main()
