"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT、ACC-X-CONTENT
界面包审校标记与跨换行内容的回归。
"""

import json
import sys
import pytest
from tools.ci.ui_coverage import main, report
from tools.content.evidence import json_bytes


def test_review_marker_is_checked_even_for_unused_key(tmp_path):
    ui = tmp_path / "content/text/ui"
    ui.mkdir(parents=True)
    package = {"entries": {"ui:unused": {"text": "甲"}}}
    path = ui / "zh_hans.json"
    path.write_text(json.dumps(package), encoding="utf-8")
    assert report(tmp_path, "zh_hans")["format_errors"] == ["ui:unused"]
    package["entries"]["ui:unused"]["review"] = "machine"
    path.write_text(json.dumps(package), encoding="utf-8")
    assert report(tmp_path, "zh_hans")["format_errors"] == []
    assert report(tmp_path, "zh_hans")["review_counts"] == {"machine": 1}


def test_ui_json_canonical_bytes_ignore_source_line_endings():
    lf = '{\n  "entries": {"ui:test": {"text": "甲", "review": "machine"}}\n}\n'
    assert json_bytes(json.loads(lf)) == json_bytes(
        json.loads(lf.replace("\n", "\r\n"))
    )


def _write_ui_fixture(root, source, entries):
    ui = root / "content/text/ui"
    ui.mkdir(parents=True)
    for locale in ("zh_hans", "zh_hant"):
        (ui / f"{locale}.json").write_text(
            json.dumps({"entries": entries}), encoding="utf-8"
        )
    game = root / "game"
    game.mkdir()
    (game / "sample.gd").write_text(source, encoding="utf-8")


def test_cli_fails_for_missing_literal_key_in_real_packages(tmp_path, monkeypatch):
    _write_ui_fixture(tmp_path, 'TextRef.ui(\n "missing")', {})
    monkeypatch.setattr(sys, "argv", ["ui_coverage.py", "--root", str(tmp_path)])
    with pytest.raises(SystemExit) as stopped:
        main()
    assert stopped.value.code == 1
    assert report(tmp_path, "zh_hans")["missing"] == {"ui:missing": ["game/sample.gd"]}
    assert report(tmp_path, "zh_hans")["dynamic_calls"] == []


def test_cli_fails_for_missing_review_even_when_key_is_unused(tmp_path, monkeypatch):
    _write_ui_fixture(tmp_path, "", {"ui:unused": {"text": "合成"}})
    monkeypatch.setattr(sys, "argv", ["ui_coverage.py", "--root", str(tmp_path)])
    with pytest.raises(SystemExit) as stopped:
        main()
    assert stopped.value.code == 1


def test_cli_checks_both_locales_instead_of_accepting_one(tmp_path, monkeypatch):
    _write_ui_fixture(
        tmp_path,
        'TextRef.ui("required")',
        {"ui:required": {"text": "合成", "review": "machine"}},
    )
    (tmp_path / "content/text/ui/zh_hant.json").write_text(
        '{"entries": {}}', encoding="utf-8"
    )
    monkeypatch.setattr(sys, "argv", ["ui_coverage.py", "--root", str(tmp_path)])
    with pytest.raises(SystemExit):
        main()


def test_cli_keeps_unbound_menu_titles_separate_per_work_package(tmp_path, monkeypatch):
    _write_ui_fixture(tmp_path, 'MenuSpec.make(&"unbound.title")', {})
    monkeypatch.setattr(sys, "argv", ["ui_coverage.py", "--root", str(tmp_path)])
    main()
    assert report(tmp_path, "zh_hans")["empty_titles"] == {
        "ui:menu.unbound.title": ["game/sample.gd"]
    }


def test_cli_accepts_explicit_reviewed_modern_text(tmp_path, monkeypatch):
    _write_ui_fixture(
        tmp_path,
        'TextRef.ui("known")',
        {"ui:known": {"text": "合成界面标签", "controls": [], "review": "machine"}},
    )
    monkeypatch.setattr(sys, "argv", ["ui_coverage.py", "--root", str(tmp_path)])
    main()


@pytest.mark.parametrize("locale", ["zh_hans", "zh_hant"])
def test_actual_ui_packages_have_no_missing_literal_keys_or_review_errors(locale):
    from pathlib import Path

    root = Path(__file__).resolve().parents[2]
    row = report(root, locale)
    assert row["missing"] == {}
    assert row["format_errors"] == []
