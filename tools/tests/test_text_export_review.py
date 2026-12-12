"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
DEC-TEXT-REVIEW 预审导出：TSV 每列独立，预审标记的 text_id 按“批次#序号”核对。

背景：2026-10-19 的预审 TSV 由 HTML 转出，“text_id / 状态”一格把 text_id 和状态
粘成一串，模型抄标记时有 16 条（全量 29 条）写成相邻一行的 id。
"""

from tools.text import export_review


def _entry(text: str, newlines: list[int] = (), other: list[int] = ()) -> dict:
    controls = [{"at": at, "kind": "NEWLINE"} for at in newlines]
    controls += [{"at": at, "kind": "OTHER"} for at in other]
    return {"text": text, "controls": sorted(controls, key=lambda c: c["at"])}


def _rows() -> tuple[dict, dict]:
    rows = {
        "dos-zh:A:byte:00000001": {
            "hans": {**_entry("甲句一乙", [2]), "review": "machine"},
            "hant": _entry("甲句一乙", [2]),
            "original": _entry("甲句一乙", [2]),
        },
        "dos-zh:A:byte:00000002": {
            "hans": {**_entry("丙\t丁", other=[0]), "review": "approved"},
            "hant": _entry("丙丁校", other=[0]),
            "original": _entry("丙丁", other=[0]),
        },
        "ui:x": {
            "hans": {"text": "新文案"},
            "hant": {"text": "新文案"},
            "original": None,
        },
    }
    return rows, {"01-a-1": list(rows)}


def test_plain_marks_controls_and_never_contains_tabs_or_newlines():
    assert export_review.plain(_entry("甲句一乙", [2])) == "甲句⏎一乙"
    assert export_review.plain(_entry("丙\n丁\t", other=[0])) == "⟨控⟩丙⏎丁 "
    assert export_review.plain(None) == ""


def test_tsv_keeps_text_id_and_state_in_separate_columns():
    rows, membership = _rows()
    members = membership["01-a-1"]
    issues = {members[0]: [{"locale": "zh_hans", "check": "length_grew"}]}
    lines = export_review.render_tsv(members, rows, issues, {}).splitlines()
    assert lines[0].split("\t") == list(export_review.TSV_HEADER)
    cells = [line.split("\t") for line in lines[1:]]
    assert all(len(c) == len(export_review.TSV_HEADER) for c in cells)
    assert cells[0][:3] == ["1", members[0], "machine"]
    assert cells[0][5] == "甲句⏎一乙" and cells[0][6] == "zh_hans:length_grew"
    assert cells[1][1:3] == [members[1], "approved"]
    assert cells[1][4] == "⟨控⟩丙丁校"
    assert cells[2][3:6] == ["", "新文案", "新文案"]


def test_verify_flags_reports_neighbour_id_with_number_and_text_evidence():
    rows, membership = _rows()
    first, second, _ = membership["01-a-1"]
    flags = [
        {"id": "01-a-1#1", "text_id": first, "cur": "甲句⏎一乙"},
        {"id": "01-a-1#1", "text_id": second, "cur": "甲句⏎一乙"},
        {"id": "01-a-1#9", "text_id": first, "cur": ""},
        {"id": "99-x-1#1", "text_id": first, "cur": ""},
    ]
    bad = export_review.verify_flags(flags, membership, rows)
    assert [b["id"] for b in bad] == ["01-a-1#1", "01-a-1#9", "99-x-1#1"]
    assert bad[0]["by_number"] == first and bad[0]["by_text"] == [first]
    assert bad[1]["by_number"] is None and bad[1]["reason"] == "序号越界"
    assert bad[2]["reason"] == "批次或序号无效"
    assert "cur" not in bad[0]
