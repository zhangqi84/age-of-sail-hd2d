"""字段访问审计的归属、失败聚合与来源表达式。"""

from tools.story.audit import audit_inventory
from tools.story.tests.test_flow import section


def inventory(parts):
    nodes = [n for s in parts for n in s["nodes"]]
    return {
        "scripts": [{"source": "SYNTH.DAT", "sections": parts}],
        "nodes": nodes,
        "owners": {n["node_id"]: ["synthetic:event"] for n in nodes},
        "binding_views": {},
    }


def test_person_link_write_reports_literal_and_owner_entry():
    data = inventory(
        [section([(0, "dc00030c2c", [5]), (5, "1d00fe", [8]), (8, "f2", [])])]
    )
    result = audit_inventory(data)
    assert not result["errors"]
    assert result["person_fleet_link_accesses"] == [
        {
            "node_id": "test:5",
            "direction": "write",
            "width_bits": 8,
            "field": "Person.raw_fleet_index",
            "entries": ["synthetic:event"],
            "bindings": ["test:0"],
            "value_or_source": {"kind": "literal", "value": 254},
        }
    ]


def test_audit_does_not_call_unknown_reference_a_known_field():
    result = audit_inventory(
        inventory([section([(0, "050100", [3]), (3, "1d02ff", [6]), (6, "f2", [])])])
    )
    assert len(result["errors"]) == 2
    assert not result["person_fleet_link_accesses"]
    assert result["counts"]["unresolved_accesses"] == 2


def test_all_unmapped_fields_reported_together():
    data = inventory(
        [
            section(
                [
                    (0, "dc0003007f", [5]),
                    (5, "050100", [8]),
                    (8, "dc0203007e", [13]),
                    (13, "050302", [16]),
                    (16, "f2", []),
                ]
            )
        ]
    )
    result = audit_inventory(data)
    assert {error["id"] for error in result["errors"]} == {"test:5", "test:13"}
    assert result["counts"]["unmapped_candidates"] == 2


def test_reference_shift_into_person_link_is_included():
    data = inventory(
        [
            section(
                [
                    (0, "dc0003002b", [5]),
                    (5, "4c0001", [8]),
                    (8, "050100", [11]),
                    (11, "f2", []),
                ]
            )
        ]
    )
    result = audit_inventory(data)
    assert [row["node_id"] for row in result["person_fleet_link_accesses"]] == [
        "test:8"
    ]


def test_word_read_that_overlaps_link_byte_is_not_missed():
    data = inventory(
        [section([(0, "dc0003002b", [5]), (5, "040100", [8]), (8, "f2", [])])]
    )
    result = audit_inventory(data)
    assert [row["node_id"] for row in result["person_fleet_link_accesses"]] == [
        "test:5"
    ]
