"""DOS 观测操作码清单与结构契约，不能借用 Windows 独立指针槽。"""

import pytest

from tools.story.ops import CATALOG, operation


def test_ee_free_cargo_semantics_retains_operand_layout():
    assert "空舱" in CATALOG[0xEE]["summary"]
    assert "376E7" in CATALOG[0xEE]["summary"]
    assert operation(bytes.fromhex("ee09"))["op"] == "native"


def test_dos_observed_opcode_inventory():
    # 69 个 DOS 观测操作码 + C5（DOS 0 处，按 Windows 43D260 合同登记，#204）。
    assert len(CATALOG) == 70
    assert not {0x34, 0x62, 0x6E} & CATALOG.keys()
    assert CATALOG[0x04]["value_width"] == 16
    assert CATALOG[0x05]["value_width"] == 8


def test_unsigned_arithmetic_and_comparison():
    assert operation(bytes.fromhex("4c0302")) == {
        "op": "arithmetic",
        "operator": "add",
        "target": {"kind": "slot", "slot": 3},
        "value": {"kind": "literal", "value": 2},
        "width_bits": 16,
        "signed": False,
    }
    assert operation(bytes.fromhex("8e01320008"))["condition"] == {
        "operator": "greater_or_equal",
        "left": {"kind": "slot", "slot": 1},
        "right": {"kind": "literal", "value": 50},
        "width_bits": 16,
        "signed": False,
    }


def test_word_and_byte_assignment_are_distinct():
    assert operation(bytes.fromhex("0c001234"))["value"] == {
        "kind": "literal",
        "value": 0x1234,
    }
    byte = operation(bytes.fromhex("1d0301"))
    assert byte["target"] == {"kind": "bound_field", "slot": 3}
    assert byte["width_bits"] == 8
    assert operation(bytes.fromhex("040102"))["value"] == {
        "kind": "bound_field",
        "slot": 2,
    }


def test_byte_read_zero_extends_when_destination_is_shared_word():
    node = operation(bytes.fromhex("050102"))
    assert node["value_width_bits"] == 8
    assert node["width_bits"] == 16
    condition = operation(bytes.fromhex("920b0c004f"))["condition"]
    assert condition["width_bits"] == 16
    assert condition["left_width_bits"] == 8
    assert condition["right_width_bits"] == 16


def test_formatted_text_copy_has_no_integer_width():
    node = operation(bytes.fromhex("1f0000"))
    assert node["op"] == "assign_text"
    assert "width_bits" not in node


def test_native_names_and_control_boundaries():
    assert operation(bytes.fromhex("fb21"))["args"] == {"person": 33}
    assert operation(bytes.fromhex("eb030102"))["args"] == {
        "destination_slot": 3,
        "upper_bound": 258,
    }
    assert operation(bytes.fromhex("f400"))["args"] == {"hero": 0}
    assert operation(bytes.fromhex("f2")) == {"op": "end"}
    assert operation(bytes.fromhex("fe1234")) == {"op": "jump"}


@pytest.mark.parametrize("raw", ["34ffff", "eb0102", "eb01020304", ""])
def test_unknown_or_wrong_length_fails(raw):
    with pytest.raises(ValueError):
        operation(bytes.fromhex(raw))


# #213 裁定 2：窗口栈、插图与头像已按 #203 研究合同实现，不再带 needs-research。
@pytest.mark.parametrize(
    ("raw", "args"),
    [
        ("c002", {"presentation": 2}),
        ("c3", {}),
        ("c4", {}),
        ("c503", {"presentation": 3}),
        ("cb0070001802", {"first_value": 112, "second_value": 24, "argument": 2}),
        ("cc0013", {"value": 19}),
        ("cd32", {"value_slot": 50}),
    ],
)
def test_presentation_natives_are_resolved(raw, args):
    node = operation(bytes.fromhex(raw))
    assert node == {"op": "native", "command": raw[:2], "args": args}
    code = int(raw[:2], 16)
    assert CATALOG[code]["needs_research"] is False
    assert CATALOG[code]["service"] == "StoryNativeFlow"
    assert "待查" not in CATALOG[code]["summary"]


def test_c3_summary_describes_window_pop():
    summary = CATALOG[0xC3]["summary"]
    assert "弹出窗口栈" in summary
    assert "建立对话表现" not in summary


def test_c5_shares_c0_parameter_name_with_executor():
    # 执行器 StoryNativeFlow 对 C0/C5 都读 args["presentation"]。
    assert CATALOG[0xC5]["arguments"] == CATALOG[0xC0]["arguments"]
    assert CATALOG[0xC5]["arguments"] == [("presentation", 1)]
