"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
DEC-TEXT-REVIEW：统计“待线 3 复核”记录；lint 只提示，出包前 --strict 为硬闸。
"""

import json

from tools.text import pending_line3


def _write(path, records, key="records"):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps({key: records}, ensure_ascii=False), encoding="utf-8")


def test_counts_only_records_marked_pending(tmp_path):
    _write(
        tmp_path / "records/24-new-copy-1.json",
        [
            {
                "text_id": "ui:a",
                "reviewer": "线 4（Claude）",
                "basis": "拟稿；待线 3 复核",
            },
            {
                "text_id": "ui:b",
                "reviewer": "文本线（Claude）",
                "basis": "线 3 于 11-26 复核",
            },
        ],
    )
    _write(
        tmp_path / "zh_hant_rewrites.json",
        [{"text_id": "dos-zh:X", "reviewer": "线 2（Claude）", "basis": "待线 3 复核"}],
        key="rewrites",
    )
    rows = pending_line3.pending_line3(tmp_path)
    assert [r["text_id"] for r in rows] == ["ui:a", "dos-zh:X"]
    assert (
        pending_line3.summary(rows)
        == "待线 3 复核 2 条（线 2（Claude） 1、线 4（Claude） 1）"
    )


def test_strict_fails_only_when_pending(tmp_path, monkeypatch, capsys):
    _write(tmp_path / "records/a.json", [{"text_id": "ui:a", "basis": "待线 3 复核"}])
    monkeypatch.setattr("sys.argv", ["x", "--review", str(tmp_path), "--strict"])
    assert pending_line3.main() == 1
    _write(
        tmp_path / "records/a.json",
        [{"text_id": "ui:a", "basis": "线 3 于 11-27 复核"}],
    )
    assert pending_line3.main() == 0
    assert "待线 3 复核 0 条" in capsys.readouterr().out


def test_repository_count_is_reported_without_failing(monkeypatch):
    monkeypatch.setattr("sys.argv", ["x"])
    assert pending_line3.main() == 0
