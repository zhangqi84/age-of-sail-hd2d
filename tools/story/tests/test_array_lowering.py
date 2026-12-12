"""合成数组引用：跨入口未知输入不猜值，按实际字段长度验证。"""

from tools.story.array_lowering import array_plans
from tools.story.flow import analyze_section
from tools.story.fields import field_view, shifted_view
import pytest
from tools.story.tests.test_flow import section


def price_section(roots=(0,)):
    return section(
        [
            (0, "d00c0e0b00", [5]),
            (5, "400c12", [8]),
            (8, "400c12", [11]),
            (11, "040d0c", [14]),
            (14, "f2", []),
        ],
        roots,
    )


def test_array_pair_requires_no_entry_into_middle():
    assert not array_plans(price_section((0, 8)), {"test:5"})


def test_array_pair_rejects_different_indexes():
    fixture = price_section()
    fixture["nodes"][2]["raw_hex"] = "400c13"
    assert not array_plans(fixture, {"test:5"})


def test_unknown_index_becomes_guarded_named_array_not_guessed_candidates():
    fixture = price_section()
    plans = array_plans(fixture, {"test:5"})
    assert len(plans) == 2
    assert plans["test:5"]["field"] == "TradeRegionDef.sell_prices"
    assert plans["test:5"]["index_modulus"] == 32768
    result = analyze_section(fixture, plans=plans)
    access = result["accesses"]["test:11"][0]
    assert not result["errors"]
    assert not access["unresolved"]
    assert access["references"] == []
    assert access["array_references"][0]["selection_id"] == "test:8"


def test_byte_array_index_copied_reference_keeps_original_selection():
    fixture = section(
        [
            (0, "d00a00090b", [5]),
            (5, "400a12", [8]),
            (8, "000c0a", [11]),
            (11, "0c120006", [15]),
            (15, "050b0c", [18]),
            (18, "f2", []),
        ]
    )
    plans = array_plans(fixture, {"test:5"})
    result = analyze_section(fixture, plans=plans)
    row = result["accesses"]["test:15"][0]
    assert not row["unresolved"]
    assert row["array_references"][0]["selection_id"] == "test:5"


def test_numeric_overwrite_discards_array_reference():
    fixture = price_section()
    fixture["nodes"][2]["successors"] = [20]
    fixture["nodes"].append(section([(20, "0c0c0000", [11])])["nodes"][0])
    plans = array_plans(fixture, {"test:5"})
    result = analyze_section(fixture, plans=plans)
    row = result["accesses"]["test:11"][0]
    assert row["unresolved"]
    assert not row["array_references"]


def test_following_arithmetic_on_selected_array_is_not_silently_accepted():
    fixture = price_section()
    fixture["nodes"][2]["successors"] = [20]
    fixture["nodes"].append(section([(20, "4c0c01", [11])])["nodes"][0])
    plans = array_plans(fixture, {"test:5"})
    result = analyze_section(fixture, plans=plans)
    assert result["errors"]
    assert result["accesses"]["test:11"][0]["unresolved"]


def test_one_past_named_array_is_cursor_only_not_readable_field():
    assert shifted_view(6, 83)["parts"] == [
        {"field": "PartyState.item_ids[length]", "value_kind": "array_end"}
    ]
    with pytest.raises(ValueError):
        field_view(6, 83)


def test_modular_index_preserves_wrapped_source_address_for_every_word():
    # 合成非零数组起点，遍历整个 WORD 输入；不把越界值自动夹到合法范围。
    for stride in (1, 2):
        base, initial, length = 12, 2, 11
        for value in range(65536):
            address = (base + stride * initial + stride * value) & 65535
            index = (initial + value) % (65536 // stride)
            assert (base <= address < base + stride * length) == (index < length)
            if index < length:
                assert address == base + stride * index
