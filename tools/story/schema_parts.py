"""命名字段投影和原生命令参数的闭合结构；不依赖原版元数据执行。"""

from .compiler import ENTITY_KINDS
from .ops import NATIVES

STRING = {"type": "string", "minLength": 1}
UINT = {"type": "integer", "minimum": 0}


def obj(properties: dict, required: list[str] | None = None) -> dict:
    return {
        "type": "object",
        "properties": properties,
        "required": list(properties) if required is None else required,
        "additionalProperties": False,
    }


def ref(name: str) -> dict:
    return {"$ref": "#/$defs/" + name}


def array(item: dict, minimum: int = 1) -> dict:
    return {"type": "array", "minItems": minimum, "items": item}


def definitions() -> dict:
    pending = {"semantics": {"const": "needs-research"}, "diagnostic": STRING}
    codes = {"type": "object", "minProperties": 1, "additionalProperties": UINT}
    part = obj(
        {
            "field": STRING,
            "width_bits": {"enum": [8, 16, 32]},
            "signed": {"type": "boolean"},
            "mask": UINT,
            "shift": UINT,
            "value_kind": {
                "enum": [
                    "integer",
                    "boolean",
                    "enum",
                    "text",
                    "text_reference",
                    "array_end",
                ]
            },
            "bit_array_count": {"type": "integer", "minimum": 1},
            "codes": codes,
            **pending,
        },
        ["field"],
    )
    # 文本及末后一位游标不要求数值位宽，其余字段必须显式标明。
    part["allOf"] = [
        {
            "if": {
                "required": ["value_kind"],
                "properties": {
                    "value_kind": {"enum": ["text", "text_reference", "array_end"]}
                },
            },
            "else": {"required": ["width_bits"]},
        }
    ]
    bit_properties = {
        "field": STRING,
        "mask": UINT,
        "shift": UINT,
        "encoding": {"enum": ["integer", "boolean", "enum"]},
        "codes": codes,
        **pending,
    }
    bit_required = ["field", "mask", "shift", "encoding"]
    bit = obj(bit_properties, bit_required)
    update = obj(
        {**bit_properties, "preserve_mask": UINT}, bit_required + ["preserve_mask"]
    )
    for item in (bit, update):
        item["allOf"] = [
            {
                "if": {"properties": {"encoding": {"const": "enum"}}},
                "then": {"required": ["codes"]},
            }
        ]
    projection = {
        "oneOf": [
            obj(
                {
                    "kind": {"const": "field_bits"},
                    "parts": array(bit, 0),
                    "mask": UINT,
                    "width_bits": {"enum": [8, 16]},
                    "signed": {"const": False},
                }
            ),
            obj(
                {
                    "kind": {"const": "field_update"},
                    "parts": array(update),
                    "width_bits": {"enum": [8, 16]},
                }
            ),
            obj({"kind": {"const": "field_text"}, "parts": array(part)}),
        ]
    }
    variable = obj({"kind": {"const": "variable"}, "name": STRING})
    entity = obj(
        {
            "kind": {"enum": sorted(set(ENTITY_KINDS) | {"hero", "ship_type"})},
            "_id": UINT,
            "capture_id": obj(
                {
                    "kind": {"const": "variable"},
                    "name": STRING,
                    "truncate_bits": {"const": 8},
                }
            ),
        },
        ["kind"],
    )
    entity["oneOf"] = [
        {"required": ["_id"], "not": {"required": ["capture_id"]}},
        {"required": ["capture_id"], "not": {"required": ["_id"]}},
    ]
    writable_projection = {
        "properties": {"kind": {"enum": ["field_update", "field_text"]}}
    }
    writable_case = {"properties": {"projection": writable_projection}}
    writable = {
        "allOf": [
            ref("expression"),
            {
                "properties": {
                    "kind": {"enum": ["variable", "flag", "reference_value"]},
                    "cases": {"items": writable_case},
                }
            },
        ]
    }
    return {
        "variable": variable,
        "entity": entity,
        "view": obj(
            {
                "owner_policy": {
                    "enum": [
                        "shared_loaded_colony",
                        "goods_name_reference_cell",
                        "capture_fleet_or_reserve_slot",
                        "singleton",
                        "capture_entity",
                        "retain_captured_owner",
                    ]
                },
                "parts": array(part),
            }
        ),
        "projection": projection,
        "access_case": obj(
            {"when_fields": array(STRING), "projection": ref("projection")}
        ),
        "shift_case": obj(
            {
                "when_fields": array(STRING),
                "operand": {"type": "integer"},
                "select_view": ref("view"),
            }
        ),
        "writable": writable,
    }


def native_contracts() -> list[dict]:
    result = []
    for code, (layout, _service, _summary, pending) in NATIVES.items():
        args = {}
        if code in (0xD0, 0xDC):
            args = {
                "target": ref("variable"),
                "entity": ref("entity"),
                "view": ref("view"),
            }
        else:
            for name, width in layout:
                if name == "text_index":
                    args["text_id"] = STRING
                elif name.endswith("_slot"):
                    args[name.removesuffix("_slot")] = ref("variable")
                elif name in ("hero", "ship_type", "person"):
                    args[name] = {
                        "allOf": [
                            ref("entity"),
                            {
                                "properties": {"kind": {"const": name}},
                                "required": ["_id"],
                            },
                        ]
                    }
                else:
                    args[name] = {
                        "type": "integer",
                        "minimum": 0,
                        "maximum": (1 << (width * 8)) - 1,
                    }
        then = {"properties": {"args": obj(args)}}
        if pending:
            then["required"] = ["semantics", "diagnostic"]
        result.append(
            {
                "if": {
                    "properties": {
                        "op": {"const": "native"},
                        "command": {"const": f"{code:02x}"},
                    }
                },
                "then": then,
            }
        )
    return result
