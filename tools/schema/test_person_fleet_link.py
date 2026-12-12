"""K03 C-6a：手写三态引用样例；不使用任何原版数据。"""

import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator

SCHEMA = json.loads(
    Path(__file__)
    .with_name("person-fleet-link.schema.json")
    .read_text(encoding="utf-8")
)


def test_schema_definition() -> None:
    Draft202012Validator.check_schema(SCHEMA)


@pytest.mark.parametrize("link,uid", [("fleet", 7), ("none", -1), ("reserved_fe", -1)])
def test_valid_links(link: str, uid: int) -> None:
    Draft202012Validator(SCHEMA).validate({"fleet_link": link, "fleet_uid": uid})


@pytest.mark.parametrize(
    "sample",
    [
        {},
        {"fleet_link": "none"},
        {"fleet_uid": -1},
        {"fleet_link": "fleet", "fleet_uid": -1},
        {"fleet_link": "reserved_fe", "fleet_uid": 254},
        {"fleet_link": "none", "fleet_uid": 7},
        {"fleet_link": "unknown", "fleet_uid": -1},
        {"fleet_link": "fleet", "fleet_uid": True},
        {"fleet_link": "fleet", "fleet_uid": 1.5},
        {"fleet_link": "fleet", "fleet_uid": "7"},
    ],
)
def test_invalid_links(sample: dict) -> None:
    assert not Draft202012Validator(SCHEMA).is_valid(sample)
