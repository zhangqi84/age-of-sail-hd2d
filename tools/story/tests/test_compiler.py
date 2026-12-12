"""完整事件生成使用合成输入；原版只在本机显式 --verify。"""

import copy
import json
from pathlib import Path

import pytest
from jsonschema import ValidationError

from tools.story.compiler import compile_human, compile_inventory, trigger
from tools.story.schema import validate_script
from tools.story.tests.test_flow import section


def fixture():
    part = section(
        [
            (0, "dc00030c2c", [5]),
            (5, "1d00fe", [8]),
            (8, "c80000", [11]),
            (11, "f2", []),
        ]
    )
    part.update(chapter=0, section=0)
    for node in part["nodes"]:
        node["opcode"] = node["raw_hex"][:2]
        node["text_ref"] = (
            {"text_id": "test:text:hello"} if node["opcode"] == "c8" else None
        )
    part["entries"][0].update(
        entry_id="test:entry", type=0, selector=255, scope="public"
    )
    return {
        "scripts": [{"source": "SNR0.DAT", "sections": [part]}],
        "nodes": part["nodes"],
        "owners": {},
        "errors": [],
    }


def test_end_to_end_named_binding_text_and_graph():
    scripts, report = compile_inventory(fixture())
    assert not report["errors"]
    script = scripts["snr0"]
    validate_script(script)
    assert script["nodes"]["test:0"]["args"]["entity"] == {"kind": "person", "_id": 12}
    assert script["nodes"]["test:5"]["target"]["cases"][0]["when_fields"] == [
        "Person.raw_fleet_index"
    ]
    assert script["nodes"]["test:8"]["args"] == {"text_id": "test:text:hello"}
    assert script["nodes"]["test:5"]["successors"] == ["test:8"]
    assert script["entries"][0]["trigger"] == {
        "kind": "town_context",
        "params": {"port": {"kind": "port", "_id": 0}},
    }


def test_fb_immediate_person_compiles_to_entity_not_variable():
    data = fixture()
    data["nodes"][2]["raw_hex"] = "fb21"
    data["nodes"][2]["opcode"] = "fb"
    scripts, report = compile_inventory(data)
    assert not report["errors"]
    assert scripts["snr0"]["nodes"]["test:8"]["args"] == {
        "person": {"kind": "person", "_id": 33}
    }


def test_metadata_not_required_to_validate_or_follow_graph():
    scripts, _ = compile_inventory(fixture())
    script = scripts["snr0"]
    for row in script["entries"] + list(script["nodes"].values()):
        row.pop("metadata")
    validate_script(script)


def test_all_failures_prevent_partial_publication():
    data = fixture()
    data["nodes"][0]["raw_hex"] = "dc00030cff"
    data["nodes"][2]["text_ref"] = None
    scripts, audit = compile_inventory(data)
    assert not scripts
    assert {row["id"] for row in audit["errors"]} >= {"test:0", "test:5", "test:8"}


def test_schema_and_semantics_reject_missing_target_and_raw_runtime_offset():
    scripts, _ = compile_inventory(fixture())
    script = scripts["snr0"]
    bad = copy.deepcopy(script)
    bad["nodes"]["test:5"].pop("target")
    with pytest.raises(ValidationError):
        validate_script(bad)
    bad = copy.deepcopy(script)
    bad["nodes"]["test:0"]["args"]["field_offset"] = 44
    with pytest.raises(ValueError, match="元数据"):
        validate_script(bad)


def test_schema_rejects_dangling_graph_and_wrong_branch_arity():
    scripts, _ = compile_inventory(fixture())
    script = scripts["snr0"]
    script["nodes"]["test:8"]["successors"] = ["missing"]
    with pytest.raises(ValueError, match="悬空"):
        validate_script(script)
    script["nodes"]["test:11"]["successors"] = ["test:0"]
    with pytest.raises(ValidationError):
        validate_script(script)


def test_named_trigger_families_preserve_qualifier_wildcard():
    assert trigger({"type": 160, "selector": 21}) == {
        "kind": "sea_day",
        "params": {"voyage_day_low_byte": 21},
    }
    assert trigger({"type": 161, "selector": 255}) == {
        "kind": "battle_before",
        "params": {},
    }
    assert trigger({"type": 162, "selector": 60})["params"] == {"opponent_context": 60}
    assert trigger({"type": 163, "selector": 255}) == {
        "kind": "town_context",
        "params": {},
    }
    with pytest.raises(ValueError):
        trigger({"type": 200, "selector": 0})


def test_human_example_uses_no_original_slots_metadata_or_entity_count():
    path = Path(__file__).parents[1] / "examples/human_event.json"
    example = json.loads(path.read_text(encoding="utf-8"))
    validate_script(example)
    assert {n["op"] for n in example["nodes"].values()} == {
        "say",
        "choose",
        "if",
        "call_service",
        "end",
    }
    assert all("metadata" not in n for n in example["nodes"].values())


def test_human_entity_keys_resolve_through_registry_without_original_id_ceiling():
    script = json.loads(
        (Path(__file__).parents[1] / "examples/human_event.json").read_text(
            encoding="utf-8"
        )
    )
    script["entries"][0]["trigger"]["params"]["port"] = {
        "kind": "port",
        "key": "demo:port:new_harbor",
    }
    compiled = compile_human(script, {"demo:port:new_harbor": 100000})
    assert compiled["entries"][0]["trigger"]["params"]["port"] == {
        "kind": "port",
        "_id": 100000,
    }
    assert "key" in script["entries"][0]["trigger"]["params"]["port"]
    with pytest.raises(ValueError, match="未登记"):
        compile_human(script, {})


@pytest.mark.parametrize(
    "case",
    [
        "native_args",
        "empty_projection",
        "literal_target",
        "state_target",
        "empty_shift",
        "wrong_projection",
        "missing_entity",
        "unknown_native_arg",
    ],
)
def test_schema_rejects_incomplete_executable_contract(case):
    scripts, _ = compile_inventory(fixture())
    script = scripts["snr0"]
    write = script["nodes"]["test:5"]
    binding = script["nodes"]["test:0"]
    if case == "native_args":
        binding["args"] = {}
    elif case == "empty_projection":
        write["target"]["cases"] = [{}]
    elif case == "literal_target":
        write["target"] = {"kind": "literal", "value": 42}
    elif case == "state_target":
        write["target"] = {"kind": "state", "name": "year"}
    elif case == "empty_shift":
        write["reference_cases"] = [{}]
    elif case == "wrong_projection":
        write["target"]["cases"][0]["projection"] = {
            "kind": "field_update",
            "parts": [{}],
            "width_bits": 8,
        }
    elif case == "missing_entity":
        binding["args"]["entity"] = {"kind": "person"}
    elif case == "unknown_native_arg":
        binding["args"]["unrecognized"] = 1
    with pytest.raises(ValidationError):
        validate_script(script)


## C5 进入 NATIVES 后，schema 接受 presentation 参数、拒绝错名与越界（#204）。
@pytest.mark.parametrize(
    ("args", "valid"),
    [
        ({"presentation": 1}, True),
        ({"presentation": 256}, False),
        ({"slot": 1}, False),
    ],
)
def test_schema_validates_c5_window_select(args, valid):
    scripts, _ = compile_inventory(fixture())
    script = scripts["snr0"]
    node = script["nodes"]["test:8"]
    node.update(op="native", command="c5", args=args)
    if valid:
        validate_script(script)
    else:
        with pytest.raises(ValidationError):
            validate_script(script)


def test_schema_no_longer_requires_semantics_for_window_ops():
    scripts, _ = compile_inventory(fixture())
    script = scripts["snr0"]
    node = script["nodes"]["test:8"]
    node.update(op="native", command="c0", args={"presentation": 0})
    validate_script(script)
