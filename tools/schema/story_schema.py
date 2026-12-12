"""K11：可选剧情引用槽，不保存原地址；旧存档可缺省整个覆盖数组。"""


def object_spec(properties: dict, required: list | None = None) -> dict:
    return {
        "type": "object",
        "properties": properties,
        "required": list(properties) if required is None else required,
        "additionalProperties": False,
    }


def runtime_slots_spec() -> dict:
    text = {"type": "string", "minLength": 1}
    uint = {"type": "integer", "minimum": 0, "maximum": 2147483647}
    part = object_spec(
        {
            "field": text,
            "width_bits": {"enum": [8, 16, 32]},
            "signed": {"type": "boolean"},
            "mask": uint,
            "shift": uint,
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
            "bit_array_count": uint,
            "codes": {"type": "object", "additionalProperties": uint},
            "semantics": {"const": "needs-research"},
            "diagnostic": text,
        },
        ["field"],
    )
    owner = object_spec(
        {
            "kind": {
                "enum": [
                    "nation",
                    "hero",
                    "player",
                    "person",
                    "notable",
                    "pub_npc",
                    "party",
                    "fleet_ship",
                    "fleet",
                    "ship_inventory",
                    "ship",
                    "ship_type",
                    "port",
                    "trade_region",
                    "used_ship_stock",
                    "discovery",
                    "item",
                    "colony",
                    "goods",
                ]
            },
            "id": uint,
            "identity": {"enum": ["id", "uid", "ship_uid"]},
            "fleet_uid": uint,
        },
        ["kind", "id", "identity"],
    )
    reference = object_spec(
        {
            "entity": owner,
            "view": object_spec(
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
                    "parts": {"type": "array", "items": part, "minItems": 1},
                }
            ),
            "captured_index": uint,
            "selected_index": uint,
            "capture_key": text,
        },
        [],
    )
    slot = object_spec(
        {
            "bank": text,
            "name": text,
            "kind": {"enum": ["number", "reference"]},
            "value": {"type": "integer", "minimum": 0, "maximum": 65535},
            "reference": reference,
        }
    )
    slot["allOf"] = [
        {
            "if": {"properties": {"kind": {"const": "reference"}}},
            "then": {
                "properties": {
                    "reference": {"required": ["entity", "view"]},
                    "value": {"const": 0},
                }
            },
            "else": {
                "properties": {
                    "reference": {
                        "type": "object",
                        "properties": {},
                        "additionalProperties": False,
                    }
                }
            },
        }
    ]
    return {"type": "array", "items": slot}
