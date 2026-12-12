"""港口资源选择是定义字段，不能由运行时ID区间猜测。"""

import pytest
import json
from pathlib import Path
from jsonschema import Draft202012Validator, ValidationError
from tools.schema.generate import schemas
from tools.content.maps import city_selection


def test_port_definition_requires_explicit_resource_selectors():
    definition = schemas()["ports"]["$defs"]["PortDef"]
    row = {"id": 1000, "key": "demo:port:test", "world_x": 0, "world_y": 0}
    with pytest.raises(ValidationError):
        Draft202012Validator(definition).validate(row)
    row.update(map_id=2345, tileset_id=12)
    Draft202012Validator(definition).validate(row)


def test_all_research_selectors_match_import_rule():
    oracle = json.loads(
        (
            Path(__file__).resolve().parents[2]
            / "tests/oracles/city/selection_doors.json"
        ).read_text(encoding="utf-8")
    )
    cities = oracle["cities"]
    selectors = bytes(row["tileset_id"] for row in cities[:100])
    assert len(cities) == 130
    for row in cities:
        assert city_selection(row["id"], selectors) == (
            row["map_id"],
            row["tileset_id"],
        )
