"""需求：REQ-M12-F4、REQ-M11-APP；验收：ACC-X-F4-ZH、ACC-M11-APP。
人工序列夹具只含稳定ID与数值，不含原版文字。
"""

import pytest
from jsonschema import Draft202012Validator
from tools.content.ending import sequences
from tools.content.evidence import json_bytes
from tools.schema.generate import schemas


def fixture():
    rows = []
    for hero, size in enumerate([15, 1, 15, 11, 15, 1]):
        for index in range(size):
            rows.append(
                {
                    "scene_id": f"dos-zh:ending:protagonist:{hero}",
                    "route_cue_ordinal": index,
                    "text_id": f"dos-zh:END.EXE:synthetic:{hero}:{index}",
                    "call_file_offset": 100 + index,
                    "callee_file_offset": [0x3E01, 0x3E7F, 0x235B][index % 3],
                    "image_parameter": index if index % 3 != 2 else None,
                }
            )
    for index in range(17):
        rows.append(
            {
                "scene_id": "dos-zh:ending:history-generated-text:A29",
                "route_cue_ordinal": index,
                "text_id": f"dos-zh:END.EXE:history:{index}",
                "location": {"call_file_offset": 1000},
            }
        )
    for index in range(5):
        call, callee = (
            0x1773 + index * 20,
            [0x3E01, 0x3E7F, 0x3E01, 0x3E7F, 0x235B][index],
        )
        rows.append(
            {
                "scene_id": "dos-zh:ending:extra-175D",
                "route_cue_ordinal": index,
                "text_id": f"dos-zh:END.EXE:duke:{index}",
                "call_file_offset": call,
                "call_raw_hex": (
                    b"\xe8" + (callee - call - 3).to_bytes(2, "little", signed=True)
                ).hex(),
                "image_expression": None if index == 4 else "unbound",
            }
        )
    return rows


def test_all_routes_history_and_extra_order_schema_and_determinism():
    # ACC-X-F4-ZH：六路线顺序/上下布局及通用五条均按目录，不受输入排列影响。
    rows = fixture()
    table = sequences(list(reversed(rows)))
    assert [len(table["routes"][str(hero)]) for hero in range(6)] == [
        15,
        1,
        15,
        11,
        15,
        1,
    ]
    assert len(table["history"]) == 17
    assert [line["layout"] for line in table["extra_175d"]] == [
        "upper",
        "lower",
        "upper",
        "lower",
        "narration",
    ]
    assert table["routes"]["0"][0]["text_id"].endswith(":0:0")
    assert [line["layout"] for line in table["routes"]["0"][:3]] == [
        "upper",
        "lower",
        "narration",
    ]
    assert json_bytes(table) == json_bytes(sequences(rows))
    Draft202012Validator(schemas()["ending_sequences"]).validate(table)


def test_duplicate_or_missing_ordinal_rejected():
    # ACC-M11-APP：缺号/重复不能静默变成不完整演出。
    rows = fixture()
    with pytest.raises(ValueError):
        sequences(rows + [rows[0]])
    with pytest.raises(ValueError):
        sequences(rows[1:])
