"""需求：REQ-M03-STATE   验收：ACC-M03-STATE（#264 非港原值的字段级范围）。"""

import pytest

from tools.content.packs import validate_references
from tools.schema.model_contract import MODELS
from tools.tests.test_packs import base_package


def package(tmp_path):
    docs = base_package(tmp_path)
    tables = {
        name.split("/")[1].removesuffix(".json"): doc["entries"]
        for name, doc in docs.items()
        if name.startswith("tables/")
    }
    return tables, docs["initial_state.json"]


@pytest.mark.parametrize("raw", [254, 255])
def test_proven_person_port_values_are_preserved(tmp_path, raw):
    tables, state = package(tmp_path)
    state["persons"][0]["port_id"] = raw
    validate_references(tables, state)
    assert state["persons"][0]["port_id"] == raw


@pytest.mark.parametrize("collection,raw", [("persons", 130), ("notables", 254)])
def test_unproven_reference_values_still_fail(tmp_path, collection, raw):
    tables, state = package(tmp_path)
    state[collection][0]["port_id"] = raw
    with pytest.raises(ValueError, match="port_id"):
        validate_references(tables, state)


def test_contract_scope_is_exactly_person_port():
    declared = {
        f"{model}.{name}": field["sentinel_values"]
        for model, spec in MODELS.items()
        for name, field in spec["fields"].items()
        if field.get("sentinel_values")
    }
    assert declared == {"Person.port_id": [254, 255]}
