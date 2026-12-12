"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT、ACC-X-CONTENT
控制转换以原始词法事件逐个对应，不能让繁简转换改格式。
"""

import json
from pathlib import Path
from types import SimpleNamespace

import pytest
from opencc import OpenCC

from tools.content.text import (
    convert_controls,
    apply_corrections,
    restore_ending_newlines,
    validate_placeholders,
    translate_control_positions,
    simplify,
)


@pytest.mark.parametrize(
    "text", ["記録を發表します", "記録ヲ發表", "記録ｦ發表", "發表{0:5d}します"]
)
def test_japanese_entry_skips_conversion_and_glossary(text):
    assert simplify(text, OpenCC("t2s"), {"發表": "不可替换"}) == text


def test_japanese_controls_before_first_kana_keep_full_entry_positions():
    entry = {
        "text": "發表{0:5d}します",
        "controls": [
            {"at": 2, "kind": "OTHER", "value": 0},
            {"at": 8, "kind": "NEWLINE", "value": 0},
        ],
    }
    assert (
        translate_control_positions(entry, entry["text"], OpenCC("t2s"), {})
        == entry["controls"]
    )


def test_chinese_without_kana_keeps_existing_conversion_and_glossary():
    assert (
        simplify("記錄發表{0:5d}", OpenCC("t2s"), {"發表": "发布"}) == "记录发布{0:5d}"
    )


def test_control_conversion_and_positions():
    tokens = [
        {"kind": "percent", "display": "%5d", "raw_hex": "253564", "token_id": "t0"},
        {"kind": "escape", "display": "\x1bC6", "raw_hex": "1b4336", "token_id": "t1"},
        {"kind": "dollar", "display": "$r32", "raw_hex": "24723332", "token_id": "t2"},
        {"kind": "control_byte", "display": "\n", "raw_hex": "0a", "token_id": "t3"},
    ]
    result = convert_controls("金⟦FMT:%5d⟧⟦ESC:4336⟧港⟦FMT:$r32⟧\\n", tokens)
    assert result["text"] == "金{0:5d}港{1:s}"
    assert result["controls"][0]["at"] == 7
    assert result["controls"][0]["kind"] == "OTHER"
    assert result["controls"][0]["attribute"] == 6
    assert result["controls"][1]["kind"] == "NEWLINE"
    assert len(result["bindings"]) == 2
    assert result["bindings"][1]["source"] == "$r32"


def test_dollar_decimal_is_unsigned_but_percent_decimal_remains_signed():
    tokens = [
        {"kind": "dollar", "display": "$d01", "raw_hex": "24643031", "token_id": "d"},
        {"kind": "percent", "display": "%d", "raw_hex": "2564", "token_id": "p"},
    ]
    result = convert_controls("$d01/%d", tokens)
    assert result["text"] == "{0:u}/{1:d}"
    assert [b["format"] for b in result["bindings"]] == ["u", "d"]


def test_corrections_are_local_and_explicit():
    items = [
        {
            "text_id": "a",
            "kind": "local-original-typo",
            "original": "甲",
            "proposed": "乙",
            "annotation_id": "fix",
            "source_raw_SHA": "synthetic-sha",
        }
    ]
    text, changes = apply_corrections("a", "甲甲", items, "synthetic-sha")
    assert text == "乙乙"
    assert changes[0]["annotation_id"] == "fix"
    assert apply_corrections("b", "甲甲", items, "synthetic-sha")[0] == "甲甲"
    with pytest.raises(ValueError):
        apply_corrections("a", "甲甲", items, "changed-sha")
    items[0]["kind"] = "lexical-meaning-note"
    assert apply_corrections("a", "甲甲", items, "synthetic-sha")[0] == "甲甲"


def test_translation_placeholder_and_prefix_validation():
    entry = {"text": "甲{0:5d}", "bindings": [{"index": 0, "format": "5d"}]}
    validate_placeholders(entry)
    for text in ("甲", "甲{0:d}", "甲{0:5d}{0:5d}"):
        with pytest.raises(ValueError):
            validate_placeholders({**entry, "text": text})
    with pytest.raises(ValueError):
        translate_control_positions(
            {"text": "甲乙", "controls": [{"at": 1}]},
            "别名",
            OpenCC("t2s"),
            {"甲乙": "别名"},
        )


def test_ending_omitted_and_present_newline():
    token = {
        "kind": "control_byte",
        "display": "\n",
        "raw_hex": "0a",
        "entry_byte_offset": 2,
        "token_id": "newline",
    }
    assert (
        restore_ending_newlines("甲乙", bytes.fromhex("81300a8131"), [token])
        == "甲\\n乙"
    )
    assert (
        restore_ending_newlines("甲\n乙", bytes.fromhex("81300a8131"), [token])
        == "甲\\n乙"
    )


def test_name_parts_use_chinese_interleaved_thirteen_byte_halves():
    from tools.content import text

    source = bytearray(2496)
    rows = []
    for ordinal in range(192):
        at = ordinal * 13
        source[at] = 65 + ordinal % 26
        rows.append(
            {
                "source": "NAME.TBL",
                "offset": at,
                "text_id": f"dos-zh:NAME.TBL:byte:{at:08X}",
                "raw_hex": bytes(source[at : at + 1]).hex(),
            }
        )
    index = text.name_part_index(bytes(source), rows)
    assert len(index) == 96
    assert index[0] == {
        "nation": 0,
        "candidate": 0,
        "first": "dos-zh:NAME.TBL:byte:00000000",
        "last": "dos-zh:NAME.TBL:byte:0000000D",
    }
    assert index[17]["first"] == "dos-zh:NAME.TBL:byte:000001BA"
    assert index[-1]["last"] == "dos-zh:NAME.TBL:byte:000009B3"
    with pytest.raises(ValueError):
        text.name_part_index(bytes(source), rows[:-1])
    with pytest.raises(ValueError):
        text.name_part_index(bytes(source[:-1]), rows)


def test_hans_name_failure_preserves_both_traditional_packages(tmp_path, monkeypatch):
    from tools.content import text

    class SmallEvidence:
        used = {}

        def __init__(self, *_args):
            pass

        def source(self, _name):
            return b""

        def document(self, name):
            if name.endswith("/texts.json"):
                return [
                    {
                        "text_id": key,
                        "source": "MAIN.EXE",
                        "raw_hex": None,
                        "verified_transcription_text": value,
                        "source_file_sha256": "a" * 64,
                        "corpus_layer": "fixture",
                    }
                    for key, value in (("bad", "壞繁體"), ("good", "好繁體"))
                ]
            return []

    def fail_one(identifier, locale, entry):
        # 只模拟简体层失败；RC-087 起繁体层也经 apply，不应受影响。
        if identifier == "bad" and locale == "zh_Hans":
            raise ValueError("审定名控制位置不合法")
        return entry, []

    monkeypatch.setattr(text, "Evidence", SmallEvidence)
    monkeypatch.setattr(text, "supplemental_rows", lambda *_args: [])
    monkeypatch.setattr(text, "referenced_supplement", lambda *_args: [])
    monkeypatch.setattr(text, "name_part_index", lambda *_args: [])
    monkeypatch.setattr(text, "merge_review", lambda *_args: {})
    monkeypatch.setattr(
        text.ApprovedNames,
        "read",
        lambda _path: SimpleNamespace(
            apply=fail_one, approved_count=0, changed_terms=[]
        ),
    )
    repo = Path(__file__).resolve().parents[2]
    result = text.build_text(
        tmp_path / "out", tmp_path / "original", tmp_path / "research", True, repo
    )
    assert result["verified"] is False
    assert result["errors"] == [{"id": "bad", "reason": "审定名控制位置不合法"}]
    for locale in ("zh_hant_original", "zh_hant"):
        entries = json.loads(
            (tmp_path / f"out/data/text/{locale}.json").read_text(encoding="utf-8")
        )["entries"]
        assert entries["bad"]["text"] == "壞繁體"
        assert entries["bad"]["source_sha256"] == "a" * 64
        assert entries["good"]["text"] == "好繁體"
    entries = json.loads(
        (tmp_path / "out/data/text/zh_hans.json").read_text(encoding="utf-8")
    )["entries"]
    assert "bad" not in entries
    assert entries["good"]["text"] == "好繁体"
