"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
DEC-TEXT-REVIEW：复核批次划分、approved 记录校验与合并、复核覆盖统计。
"""

import json

import pytest

from tools.text import review


def _ids(source: str, count: int) -> list[str]:
    return [f"dos-zh:{source}:byte:{n:08X}" for n in range(count)]


def test_plan_splits_each_group_into_200_to_400_entries():
    ids = _ids("MAIN.EXE", 1183) + _ids("NAME.TBL", 150) + _ids("ITEM.MES", 100)
    ids += [f"ui:x.{n:03d}" for n in range(250)]
    batches = review.plan_batches(ids)
    assert [b["count"] for b in batches] == [395, 394, 394, 250, 250]
    assert batches[0]["id"] == "01-main-1" and batches[3]["sources"] == [
        "NAME.TBL",
        "ITEM.MES",
    ]
    assert sum(b["count"] for b in batches) == len(ids)
    assert all(review.MIN_BATCH <= b["count"] <= review.MAX_BATCH for b in batches)


def test_plan_rejects_unregistered_source_and_undersized_group():
    with pytest.raises(ValueError, match="未登记"):
        review.plan_batches(_ids("NEW.DAT", 300))
    with pytest.raises(ValueError, match="越界"):
        review.plan_batches(_ids("MENU.DAT", 50))


def test_resolve_marks_changed_batches_outdated_and_lists_unbatched():
    ids = _ids("MENU.DAT", 289)
    plan = {
        "schema": review.BATCHES_SCHEMA,
        "version": review.SCHEMA_VERSION,
        "batches": review.plan_batches(ids),
    }
    membership, state = review.resolve_batches(plan, ids)
    assert len(membership["01-menu-1"]) == 289 and state["outdated_batches"] == []
    changed = ids[:-1] + ["dos-zh:COLONY.DAT:byte:00000000"]
    membership, state = review.resolve_batches(plan, changed)
    assert state["outdated_batches"] == ["01-menu-1"]
    assert state["unbatched"] == ["dos-zh:COLONY.DAT:byte:00000000"]


def _record(text_id: str, entry: dict, **override) -> dict:
    row = {
        "date": "2026-10-18",
        "locale": "zh_Hans",
        "reviewer": "主导",
        "sha256": review.fingerprint(entry),
        "status": "approved",
        "text_id": text_id,
    }
    return {**row, **override}


def _write_records(directory, batch: str, rows: list[dict]) -> None:
    directory.mkdir(parents=True, exist_ok=True)
    (directory / f"{batch}.json").write_text(
        json.dumps(
            {
                "schema": review.RECORDS_SCHEMA,
                "version": review.SCHEMA_VERSION,
                "batch": batch,
                "records": rows,
            },
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )


def test_fingerprint_ignores_review_fields_but_tracks_text_controls_and_bindings():
    entry = {
        "text": "甲{0:d}",
        "controls": [],
        "bindings": [{"index": 0}],
        "review": "machine",
    }
    approved = {**entry, "review": "approved", "review_record": {"batch": "b"}}
    assert review.fingerprint(entry) == review.fingerprint(approved)
    assert review.fingerprint(entry) != review.fingerprint({**entry, "text": "乙{0:d}"})
    assert review.fingerprint(entry) != review.fingerprint(
        {**entry, "controls": [{"at": 0}]}
    )


def test_load_records_rejects_incomplete_duplicate_or_misnamed_files(tmp_path):
    entry = {"text": "甲", "controls": []}
    _write_records(tmp_path / "ok", "01-a", [_record("a", entry)])
    assert review.load_records(tmp_path / "ok")["a"]["batch"] == "01-a"
    assert review.load_records(tmp_path / "missing") == {}
    for name, rows in (
        ("reviewer", [_record("a", entry, reviewer=" ")]),
        ("date", [_record("a", entry, date="2026/10/18")]),
        ("status", [_record("a", entry, status="machine")]),
        ("duplicate", [_record("a", entry), _record("a", entry)]),
    ):
        _write_records(tmp_path / name, "01-a", rows)
        with pytest.raises(ValueError):
            review.load_records(tmp_path / name)
    _write_records(tmp_path / "misnamed", "01-a", [_record("a", entry)])
    (tmp_path / "misnamed/01-a.json").rename(tmp_path / "misnamed/02-b.json")
    with pytest.raises(ValueError, match="批次名"):
        review.load_records(tmp_path / "misnamed")


def test_apply_review_approves_matching_and_reports_stale_and_misfiled():
    entries = {
        "a": {"text": "甲", "controls": [], "review": "machine"},
        "b": {"text": "乙", "controls": [], "review": "machine"},
        "c": {"text": "丙", "controls": [], "review": "machine"},
    }
    records = {
        "a": {**_record("a", entries["a"]), "batch": "01-x"},
        "b": {**_record("b", {"text": "旧乙", "controls": []}), "batch": "01-x"},
        "c": {**_record("c", entries["c"]), "batch": "02-y"},
    }
    stats = review.apply_review(entries, records, {"01-x": ["a", "b", "c"]})
    assert entries["a"]["review"] == "approved"
    assert entries["a"]["review_record"] == {
        "action": "confirm",
        "batch": "01-x",
        "date": "2026-10-18",
        "reviewer": "主导",
    }
    assert entries["b"]["review"] == "machine" and "review_record" not in entries["b"]
    assert stats["stale"] == ["b"] and stats["misfiled"] == ["c"]
    assert stats["approved"] == 2 and stats["machine"] == 1 and stats["total"] == 3
    assert stats["by_batch"]["01-x"] == {"approved": 2, "count": 3, "stale": 1}
    with pytest.raises(ValueError, match="不存在"):
        review.apply_review(entries, {"z": records["a"]})


def test_merge_into_build_covers_original_ui_text_and_story_but_not_ui_aliases(
    tmp_path,
):
    hans = {
        f"dos-zh:MENU.DAT:byte:{n:08X}": {
            "text": "甲",
            "controls": [],
            "review": "machine",
        }
        for n in range(200)
    }
    packages = {"zh_Hans": {"entries": hans}, "zh_Hant": {"entries": {}}}
    ui = {
        **{
            f"ui:a.{n:03d}": {"text": "新", "controls": [], "review": "machine"}
            for n in range(150)
        },
        "ui:alias": {"text_id": "dos-zh:MENU.DAT:byte:00000000", "review": "machine"},
    }
    story = {
        f"story:s.{n:03d}": {"text": "改", "controls": [], "review": "machine"}
        for n in range(50)
    }
    extra = {
        "ui/zh_hans.json": {"entries": ui},
        "ui/zh_hant.json": {"entries": {}},
        "story_modern/zh_hans.json": {"entries": story},
    }
    ids = sorted([*hans, *[k for k in ui if k != "ui:alias"], *story])
    (tmp_path / "batches.json").write_text(
        json.dumps(
            {
                "schema": review.BATCHES_SCHEMA,
                "version": review.SCHEMA_VERSION,
                "batches": review.plan_batches(ids),
            }
        ),
        encoding="utf-8",
    )
    first = "dos-zh:MENU.DAT:byte:00000000"
    _write_records(tmp_path / "records", "01-menu-1", [_record(first, hans[first])])
    _write_records(
        tmp_path / "records", "02-new-copy-1", [_record("ui:a.000", ui["ui:a.000"])]
    )
    stats = review.merge_into_build(tmp_path, packages, extra)
    assert stats["total"] == 400 and stats["approved"] == 2 and stats["batches"] == 2
    assert (
        stats["unbatched"] == 0
        and stats["outdated_batches"] == []
        and stats["misfiled"] == []
    )
    assert (
        hans[first]["review"] == "approved" and ui["ui:a.000"]["review"] == "approved"
    )
    assert ui["ui:alias"]["review"] == "machine"
    assert packages["zh_Hant"]["entries"] == {}


def test_merge_without_plan_counts_everything_unbatched(tmp_path):
    packages = {"zh_Hans": {"entries": {"a": {"text": "甲", "controls": []}}}}
    stats = review.merge_into_build(tmp_path, packages, {})
    assert stats["batches"] == 0 and stats["unbatched"] == 1 and stats["approved"] == 0


def _nl_entry(text: str, ats: list[int], bindings: list[dict] = ()) -> dict:
    return {
        "text": text,
        "controls": [{"at": at, "kind": "NEWLINE", "raw_hex": "0a"} for at in ats],
        "bindings": list(bindings),
        "review": "machine",
    }


def test_make_record_confirms_unchanged_text_after_hans_normalization():
    entry = _nl_entry("你好。再见", [3])
    row = review.make_record("t", entry, "你好․⏎再见", "用户", "2026-10-19")
    assert row["action"] == "confirm"
    assert row["sha256"] == review.fingerprint(entry)


def test_make_record_rewrite_uses_newline_marks_and_normalizes_final():
    entry = _nl_entry("约翰说：甚么？走吧", [6])
    row = review.make_record("t", entry, "若昂说：甚么？⏎走吧․", "用户", "2026-10-19")
    assert row["action"] == "rewrite"
    assert row["text"] == "若昂说：什么？走吧。"
    assert row["controls_at"] == [7]
    assert row["base_sha256"] == review.fingerprint(entry)
    with pytest.raises(ValueError, match="换行个数"):
        review.make_record("t", entry, "若昂说：什么？走吧", "用户", "2026-10-19")
    other = {**entry, "controls": [{"at": 0, "kind": "OTHER", "raw_hex": "1b43"}]}
    with pytest.raises(ValueError, match="换行以外"):
        review.make_record("t", other, "⏎若昂", "用户", "2026-10-19")


def test_rewrite_applies_only_when_base_fingerprint_matches(tmp_path):
    entry = _nl_entry("约翰来了{0:s}", [2], [{"index": 0, "format": "s"}])
    row = review.make_record("t", entry, "若昂⏎来了{0:s}", "用户", "2026-10-19")
    _write_records(tmp_path, "01-x-1", [row])
    records = review.load_records(tmp_path)
    entries = {"t": json.loads(json.dumps(entry))}
    stats = review.apply_review(entries, records)
    assert entries["t"]["text"] == "若昂来了{0:s}"
    assert entries["t"]["controls"][0]["at"] == 2
    assert entries["t"]["review"] == "approved"
    assert entries["t"]["review_record"]["action"] == "rewrite"
    assert stats["rewritten"] == 1 and stats["stale"] == []
    # 改前文本变了：不改写、不批准，记 stale。
    moved = {"t": _nl_entry("约翰到了{0:s}", [2], entry["bindings"])}
    stats = review.apply_review(moved, records)
    assert moved["t"]["text"] == "约翰到了{0:s}"
    assert moved["t"]["review"] == "machine"
    assert stats["stale"] == ["t"] and stats["rewritten"] == 0


def test_rewrite_record_with_wrong_target_or_fields_is_rejected(tmp_path):
    entry = _nl_entry("约翰", [])
    row = review.make_record("t", entry, "若昂", "用户", "2026-10-19")
    bad = {**row, "sha256": "0" * 64}
    _write_records(tmp_path / "a", "01-x-1", [bad])
    with pytest.raises(ValueError, match="改后指纹"):
        review.apply_review({"t": dict(entry)}, review.load_records(tmp_path / "a"))
    _write_records(tmp_path / "b", "01-x-1", [{**row, "base_sha256": "x"}])
    with pytest.raises(ValueError, match="字段不完整"):
        review.load_records(tmp_path / "b")
    with pytest.raises(ValueError, match="占位符"):
        review.rewritten(
            _nl_entry("{0:s}", [], [{"index": 0, "format": "s"}]), "无", []
        )


def test_write_records_merges_by_text_id(tmp_path):
    entry = _nl_entry("甲", [])
    first = review.make_record("a", entry, "甲", "用户", "2026-10-19")
    review.write_records(tmp_path, {"01-x-1": [first]})
    second = review.make_record("b", entry, "乙", "用户", "2026-10-19")
    again = review.make_record("a", entry, "丙", "用户", "2026-10-19")
    review.write_records(tmp_path, {"01-x-1": [second, again]})
    records = review.load_records(tmp_path / "records")
    assert sorted(records) == ["a", "b"]
    assert records["a"]["text"] == "丙"


def test_ui_rewrite_without_bindings_keeps_placeholder_set():
    entry = {"text": "按 {0:s} 取消采集", "controls": []}
    assert (
        review.rewritten(entry, "按 {0:s} 取消捕获", [])["text"] == "按 {0:s} 取消捕获"
    )
    with pytest.raises(ValueError, match="占位符"):
        review.rewritten(entry, "取消捕获", [])


def test_bulk_confirm_basis_is_carried_into_review_record(tmp_path):
    entry = _nl_entry("甲", [])
    row = {**_record("t", entry), "action": "confirm", "basis": "整体确认"}
    _write_records(tmp_path, "01-x-1", [row])
    entries = {"t": dict(entry)}
    review.apply_review(entries, review.load_records(tmp_path))
    assert entries["t"]["review_record"]["basis"] == "整体确认"


def _write_hant(review_dir, rows):
    (review_dir / review.HANT_REWRITES).write_text(
        json.dumps(
            {
                "schema": review.HANT_SCHEMA,
                "version": review.SCHEMA_VERSION,
                "rewrites": rows,
            }
        ),
        encoding="utf-8",
    )


def test_hant_rewrite_changes_zh_hant_only_and_keeps_original_layer(tmp_path):
    # DEC-ORIGINAL-TEXT-FIX：繁体显示层按记录改写，繁体原版文本层不动。
    bindings = [{"index": 0, "format": "u"}]
    hant = _nl_entry("還有{0:u}天，你還做嗎？", [9], bindings)
    original = json.loads(json.dumps(hant))
    row = review.make_hant_rewrite(
        "t", hant, "還有{0:u}天，⏎你要放棄嗎？", "文本线", "2026-10-29", "DEC-X"
    )
    _write_hant(tmp_path, [row])
    packages = {
        "zh_Hans": {"entries": {}},
        "zh_Hant": {"entries": {"t": hant}},
        "zh_Hant_original": {"entries": {"t": original}},
    }
    stats = review.merge_into_build(tmp_path, packages, {})
    assert (
        hant["text"] == "還有{0:u}天，你要放棄嗎？" and hant["controls"][0]["at"] == 9
    )
    assert hant["rewrite_record"]["basis"] == "DEC-X"
    assert original["text"] == "還有{0:u}天，你還做嗎？"
    assert stats["zh_hant_rewritten"] == ["t"]


def test_hant_rewrite_with_mismatched_base_fails_the_build(tmp_path):
    bindings = [{"index": 0, "format": "u"}]
    hant = _nl_entry("還有{0:u}天，你還做嗎？", [9], bindings)
    row = review.make_hant_rewrite(
        "t", hant, "還有{0:u}天，⏎你要放棄嗎？", "文本线", "2026-10-29", "DEC-X"
    )
    _write_hant(tmp_path, [row])
    moved = _nl_entry("還有{0:u}天，你還要做嗎？", [9], bindings)
    packages = {"zh_Hans": {"entries": {}}, "zh_Hant": {"entries": {"t": moved}}}
    with pytest.raises(ValueError, match="改前指纹不符"):
        review.merge_into_build(tmp_path, packages, {})
    assert moved["text"] == "還有{0:u}天，你還要做嗎？"


def test_hant_rewrite_rows_need_basis_and_unique_ids(tmp_path):
    hant = _nl_entry("甲", [])
    row = review.make_hant_rewrite("t", hant, "乙", "文本线", "2026-10-29", "DEC-X")
    _write_hant(tmp_path, [{**row, "basis": ""}])
    with pytest.raises(ValueError, match="字段不完整"):
        review.load_hant_rewrites(tmp_path)
    _write_hant(tmp_path, [row, row])
    with pytest.raises(ValueError, match="重复"):
        review.load_hant_rewrites(tmp_path)
