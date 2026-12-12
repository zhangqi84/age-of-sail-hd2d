"""有名字段的数值投影与高位丢弃证明；不允许隐式 WORD 缩成 BYTE。"""

import pytest

from tools.story.fields import field_view
from tools.story.projection import (
    immediate_read_mask,
    read_projection,
    write_projection,
)
from tools.story.tests.test_flow import section


def test_word_overread_requires_mask_proof():
    view = field_view(3, 49)
    with pytest.raises(ValueError, match="未命名位"):
        read_projection(view, 16)
    result = read_projection(view, 16, 7)
    assert result["mask"] == 7
    assert result["parts"] == [
        {"field": "Person.nation_id", "mask": 7, "shift": 0, "encoding": "integer"}
    ]


def test_boolean_packing_reproduces_all_256_source_bytes():
    result = read_projection(field_view(3, 49), 8)
    for raw in range(256):
        values = {
            "Person.nation_id": raw & 15,
            "Person.national_command_modifier": bool(raw & 16),
            "Person.fleet_interaction_eligible": bool(raw & 32),
            "Person.stationary_unemployed": bool(raw & 64),
            "Person.wage_arrears": bool(raw & 128),
        }
        packed = 0
        for part in result["parts"]:
            value = values[part["field"]]
            packed |= (
                (part["mask"] if value else 0)
                if part["encoding"] == "boolean"
                else ((value << part["shift"]) & part["mask"])
            )
        assert packed == raw


def test_byte_write_preserves_upper_half_of_word_field():
    result = write_projection(field_view(1, 0), 8)
    assert result["parts"] == [
        {
            "field": "HeroFame.trade",
            "mask": 255,
            "shift": 0,
            "encoding": "integer",
            "preserve_mask": 65280,
        }
    ]


def test_word_to_word_read_keeps_unsigned_bits_of_signed_model():
    result = read_projection(field_view(14, 0), 16)
    assert result["parts"][0]["mask"] == 65535
    assert result["signed"] is False


def test_only_immediate_same_slot_literal_and_is_proof():
    good = section([(0, "04010b", [3]), (3, "6d0107", [6]), (6, "f2", [])])
    assert immediate_read_mask(good, "test:0") == {"mask": 7, "consumer_id": "test:3"}
    for following in ("6d0207", "6c0107", "410100", "000201"):
        bad = section([(0, "04010b", [3]), (3, following, [6]), (6, "f2", [])])
        assert immediate_read_mask(bad, "test:0") is None


def test_no_skipping_effect_or_fork_to_find_a_mask():
    delayed = section(
        [(0, "04010b", [3]), (3, "c7", [4]), (4, "6d0107", [7]), (7, "f2", [])]
    )
    assert immediate_read_mask(delayed, "test:0") is None
    fork = section([(0, "04010b", [3, 6]), (3, "6d0107", [6]), (6, "f2", [])])
    assert immediate_read_mask(fork, "test:0") is None


def test_unknown_enum_encoding_is_not_invented_from_enum_order():
    with pytest.raises(ValueError, match="编码"):
        read_projection({"parts": [{"field": "Example.role", "value_kind": "enum"}]}, 8)


def test_person_post_uses_existing_source_codec_mapping():
    result = read_projection(field_view(3, 46), 8)
    assert result["parts"][0]["codes"]["first_mate"] == 3
    assert result["parts"][0]["codes"]["unassigned"] == 6


def test_route_boolean_array_is_expanded_into_named_elements():
    result = write_projection(field_view(8, 12), 16)
    route = [
        part
        for part in result["parts"]
        if part["field"].startswith("Fleet.route_filled[")
    ]
    assert [part["mask"] for part in route] == [16, 32, 64, 128]
    assert all(part["encoding"] == "boolean" for part in route)


def test_research_explicitly_preserved_unknown_bits_are_named_and_diagnosed():
    for binding_type, offset in [(16, 6), (5, 18), (17, 19)]:
        result = read_projection(field_view(binding_type, offset), 8)
        assert any(
            part.get("semantics") == "needs-research" for part in result["parts"]
        )
