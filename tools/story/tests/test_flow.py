"""引用传播的合成控制流；不依赖原版或研究节点表。"""

from tools.story.flow import analyze_section


def section(instructions, roots=(0,)):
    nodes = []
    for pc, raw, successors in instructions:
        nodes.append(
            {
                "node_id": f"test:{pc}",
                "section_offset": pc,
                "source_offset": pc,
                "raw_hex": raw,
                "successors": successors,
            }
        )
    return {
        "source_offset": 0,
        "nodes": nodes,
        "entries": [{"target": r} for r in roots],
    }


def test_numeric_overwrite_kills_reference():
    result = analyze_section(
        section(
            [
                (0, "dc0103002c", [5]),
                (5, "0c010007", [9]),
                (9, "050201", [12]),
                (12, "f2", []),
            ]
        )
    )
    assert result["accesses"]["test:9"][0]["references"] == []
    assert result["accesses"]["test:9"][0]["unresolved"]


def test_reference_copy_keeps_captured_owner_and_moves_copy_only():
    result = analyze_section(
        section(
            [
                (0, "d00103092c", [5]),
                (5, "000201", [8]),
                (8, "4c0201", [11]),
                (11, "050302", [14]),
                (14, "050401", [17]),
                (17, "f2", []),
            ]
        )
    )
    moved = result["accesses"]["test:11"][0]["references"]
    original = result["accesses"]["test:14"][0]["references"]
    assert moved == [{"binding_id": "test:0", "type": 3, "offset": 45}]
    assert original == [{"binding_id": "test:0", "type": 3, "offset": 44}]


def test_branch_merge_retains_both_reference_origins():
    result = analyze_section(
        section(
            [
                (0, "8c00030005", [6, 11]),
                (6, "dc0103002c", [16]),
                (11, "dc0103012c", [16]),
                (16, "050201", [19]),
                (19, "f2", []),
            ]
        )
    )
    refs = result["accesses"]["test:16"][0]["references"]
    assert {r["binding_id"] for r in refs} == {"test:6", "test:11"}


def test_constant_branch_excludes_dead_reference():
    result = analyze_section(
        section(
            [
                (0, "0c000001", [4]),
                (4, "8c00010005", [10, 15]),
                (10, "dc0103002c", [20]),
                (15, "dc0103012d", [20]),
                (20, "050201", [23]),
                (23, "f2", []),
            ]
        )
    )
    assert result["accesses"]["test:20"][0]["references"] == [
        {"binding_id": "test:10", "type": 3, "offset": 44}
    ]


def test_read_field_is_value_not_pointer_copy():
    result = analyze_section(
        section(
            [
                (0, "dc0103002c", [5]),
                (5, "040201", [8]),
                (8, "050302", [11]),
                (11, "f2", []),
            ]
        )
    )
    assert result["accesses"]["test:8"][0]["unresolved"]
    assert not result["accesses"]["test:8"][0]["references"]


def test_dynamic_reference_shift_is_not_invented_numeric_address():
    result = analyze_section(
        section(
            [
                (0, "dc0103002c", [5]),
                (5, "400109", [8]),
                (8, "050201", [11]),
                (11, "f2", []),
            ]
        )
    )
    assert result["accesses"]["test:8"][0]["unresolved"]
    assert any(e["reason"] == "引用位移不是已知整数" for e in result["errors"])


def test_entry_root_unknown_is_not_erased_by_other_predecessor():
    result = analyze_section(
        section(
            [(0, "dc0103002c", [5]), (5, "050201", [8]), (8, "f2", [])], roots=(0, 5)
        )
    )
    access = result["accesses"]["test:5"][0]
    assert access["unresolved"] and access["references"]


def test_loop_keeps_counter_and_reference_correlated():
    result = analyze_section(
        section(
            [
                (0, "dc0106003f", [5]),
                (5, "0c020000", [9]),
                (9, "050301", [12]),
                (12, "4c0101", [15]),
                (15, "4c0201", [18]),
                (18, "8e0203001a", [23, 9]),
                (23, "f2", []),
            ]
        )
    )
    assert {r["offset"] for r in result["accesses"]["test:9"][0]["references"]} == {
        63,
        64,
        65,
    }
    assert not result["accesses"]["test:9"][0]["unresolved"]


def test_random_bounded_index_and_mask_have_finite_candidates():
    result = analyze_section(
        section(
            [
                (0, "dc010e006e", [5]),
                (5, "eb020003", [9]),
                (9, "400102", [12]),
                (12, "050301", [15]),
                (15, "f2", []),
            ]
        )
    )
    assert {r["offset"] for r in result["accesses"]["test:12"][0]["references"]} == {
        110,
        111,
        112,
    }
    assert not result["errors"]


def test_mask_of_unknown_integer_bounds_reference_index():
    result = analyze_section(
        section(
            [
                (0, "dc0100000b", [5]),
                (5, "6d0207", [8]),
                (8, "400102", [11]),
                (11, "050301", [14]),
                (14, "f2", []),
            ]
        )
    )
    # 未知入口槽也可能是引用：不能通过整数掩码凭空证明它是有效数字。
    assert result["accesses"]["test:11"][0]["unresolved"]


def test_repeated_index_preserves_same_random_value():
    result = analyze_section(
        section(
            [
                (0, "dc010e0000", [5]),
                (5, "eb020003", [9]),
                (9, "400102", [12]),
                (12, "400102", [15]),
                (15, "040301", [18]),
                (18, "f2", []),
            ]
        )
    )
    assert {r["offset"] for r in result["accesses"]["test:15"][0]["references"]} == {
        0,
        2,
        4,
    }
