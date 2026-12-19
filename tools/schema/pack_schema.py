"""#42：人工源包与构建包使用同一严格头部契约。"""

from tools.content.pack_policy import TABLES

VERSION = {"type": "string", "pattern": r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$"}
PACK_SPEC = {
    "type": "object",
    "additionalProperties": False,
    "required": ["id", "version", "requires", "id_ranges", "files"],
    "properties": {
        "id": {"type": "string", "pattern": "^[a-z][a-z0-9_]*$"},
        "version": VERSION,
        "requires": {
            "type": "object",
            "required": ["original"],
            "additionalProperties": VERSION,
        },
        "id_ranges": {
            "type": "object",
            "additionalProperties": False,
            "properties": {
                table: {
                    "type": "array",
                    "minItems": 2,
                    "maxItems": 2,
                    "items": {
                        "type": "integer",
                        "minimum": 1000,
                        "maximum": 2147483647,
                    },
                }
                for table in TABLES
            },
        },
        "shipyards": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["ship_type_id", "port_id", "panel_model_id"],
                "properties": {
                    name: {"type": "integer", "minimum": 0, "maximum": 2147483647}
                    for name in ("ship_type_id", "port_id", "panel_model_id")
                },
            },
        },
        "files": {
            "type": "array",
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": ["path", "sha256"],
                "properties": {
                    "path": {
                        "type": "string",
                        "pattern": r"^(initial_state\.json|tables/[a-z_]+\.json|events/[a-z0-9_]+\.json|text/zh_han[st]\.json)$",
                    },
                    "sha256": {"type": "string", "pattern": "^[a-f0-9]{64}$"},
                },
            },
        },
    },
}
