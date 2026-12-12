"""K03 C-6a：船型表原单位的合成样例，不包含原版表数据。"""

import copy
import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator

SCHEMA = json.loads(
    Path(__file__).with_name("ship-types.schema.json").read_text(encoding="utf-8")
)
SAMPLE = {
    "schema": "ship_types",
    "schema_version": 1,
    "entries": [
        {
            "id": 0,
            "key": "original:ship_type:0",
            "name_text_id": "synthetic:ship",
            "description_text_id": "synthetic:ship_description",
            "industry_requirement_factor": 3,
            "base_durability": 10,
            "base_rudder": 2,
            "base_sails": 4,
            "max_crew_tens": 5,
            "min_crew": 1,
            "capacity": 100,
            "cannon_slots": 6,
            "wind_matrix_column": 7,
            "base_price_units": 12,
            "template_name_text_id": "synthetic:ship",
            "template_material": 1,
            "template_crew_capacity": 20,
            "template_wind_floor_disabled": False,
            "template_navigation_condition_8": False,
            "template_navigation_condition_32": False,
            "template_navigation_condition_64": False,
            "template_navigation_condition_128": False,
        }
    ],
}


def test_schema_and_handwritten_example() -> None:
    Draft202012Validator.check_schema(SCHEMA)
    Draft202012Validator(SCHEMA).validate(SAMPLE)


@pytest.mark.parametrize(
    "field,value",
    [
        ("base_price_units", 32768),
        ("capacity", -32769),
        ("max_crew_tens", 256),
        ("wind_matrix_column", 8),
        ("min_crew", -1),
        ("id", True),
        ("base_sails", 1.5),
        ("price", 1200),
        ("material", 0),
        ("name_text_id", ""),
    ],
)
def test_invalid_fields(field: str, value: object) -> None:
    sample = copy.deepcopy(SAMPLE)
    sample["entries"][0][field] = value
    assert not Draft202012Validator(SCHEMA).is_valid(sample)


def test_required_raw_unit() -> None:
    sample = copy.deepcopy(SAMPLE)
    del sample["entries"][0]["max_crew_tens"]
    sample["entries"][0]["max_crew"] = 50
    assert not Draft202012Validator(SCHEMA).is_valid(sample)
