"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
DEC-TEXT-REVIEW 机检：字库覆盖、占位符与控制符、文本绑定、长度风险、简繁结构，以及 cmap 解析。
"""

import json
import struct
from pathlib import Path

import pytest

from tools.text import checks
from tools.text.font_cmap import codepoints, runtime_fonts

ROOT = Path(__file__).resolve().parents[2]
NL = {"kind": "NEWLINE", "raw_hex": "0a", "source_token": "t0"}


def _entry(text, controls=(), bindings=()):
    return {
        "bindings": list(bindings),
        "controls": list(controls),
        "literal_tokens": [],
        "review": "machine",
        "source_sha256": "s",
        "text": text,
    }


BIND = {"index": 0, "format": "d", "source": "%d", "source_token": "b0"}


def _fixture(tmp_path: Path) -> tuple[Path, Path]:
    """合成数据：每个 text_id 刻意只触发一类问题。"""
    original = {
        "dos-zh:MESSAGE.DAT:byte:00000000": _entry("金{0:d}枚", bindings=[BIND]),
        "dos-zh:MESSAGE.DAT:byte:00000001": _entry("甲乙", [{**NL, "at": 1}]),
        "dos-zh:MESSAGE.DAT:byte:00000002": _entry("甲乙"),
        "dos-zh:MESSAGE.DAT:byte:00000003": _entry("塞維爾"),
        "dos-zh:NAME.TBL:byte:00000000": _entry("甲乙丙丁戊己"),
        "dos-zh:MESSAGE.DAT:byte:00000004": _entry("乾"),
        "dos-zh:MESSAGE.DAT:byte:00000005": _entry("那⟦CODE:D8C6⟧呢"),
        "image-text:dos-zh:X:0:record-0": _entry("時代の"),
        "dos-zh:MESSAGE.DAT:byte:00000006": _entry("好了․  "),
        "dos-zh:SNR1.MES:byte:00000000": _entry("短句"),
    }
    hans = {k: json.loads(json.dumps(v)) for k, v in original.items()}
    hans["dos-zh:MESSAGE.DAT:byte:00000000"]["text"] = (
        "金枚{0:d}"  # 顺序 OK，文字顺序变了不报
    )
    hans["dos-zh:MESSAGE.DAT:byte:00000000"]["bindings"] = [{**BIND, "format": "s"}]
    hans["dos-zh:MESSAGE.DAT:byte:00000001"]["controls"] = [{**NL, "at": 9}]
    hans["dos-zh:MESSAGE.DAT:byte:00000002"]["text"] = "甲乙丙"
    hans["dos-zh:MESSAGE.DAT:byte:00000003"]["text"] = "塞维利亚"
    hans["dos-zh:NAME.TBL:byte:00000000"]["text"] = "甲乙丙丁戊己庚"
    hans["image-text:dos-zh:X:0:record-0"]["text"] = "时代の"
    hant = json.loads(json.dumps(original))
    del hant["dos-zh:SNR1.MES:byte:00000000"]
    data = tmp_path / "data"
    text = data / "text"
    for folder in ("ui", "story_modern"):
        (text / folder).mkdir(parents=True)
    for name, entries in (
        ("zh_hans", hans),
        ("zh_hant", hant),
        ("zh_hant_original", original),
    ):
        (text / f"{name}.json").write_text(
            json.dumps(
                {"locale": name, "entries": entries, "name_parts": []},
                ensure_ascii=False,
            ),
            encoding="utf-8",
        )
    ui = {
        "ui:menu.long": {
            "text": "这是一条特别特别长的菜单文案",
            "controls": [],
            "review": "machine",
        },
        "ui:alias": {
            "text_id": "dos-zh:MISSING.DAT:byte:00000000",
            "review": "machine",
        },
        "ui:todo": {
            "text": "占位",
            "controls": [],
            "review": "machine",
            "binding_status": "unbound",
        },
    }
    ui_hant = {k: dict(v) for k, v in ui.items() if k != "ui:todo"}
    story = {
        "story:modern.a": {
            "text": "很长很长的改写{0:s}",
            "controls": [],
            "review": "machine",
            "rewrite_of": "dos-zh:SNR1.MES:byte:00000000",
        }
    }
    for folder, pair in (("ui", (ui, ui_hant)), ("story_modern", (story, story))):
        for name, entries in zip(("zh_hans", "zh_hant"), pair):
            (text / folder / f"{name}.json").write_text(
                json.dumps({"locale": name, "entries": entries}, ensure_ascii=False),
                encoding="utf-8",
            )
    (data / "tables").mkdir()
    (data / "tables/items.json").write_text(
        json.dumps({"entries": [{"name_text_id": "dos-zh:ITEM.MES:byte:00000000"}]}),
        encoding="utf-8",
    )
    repo = tmp_path / "repo"
    (repo / "content/text/ui").mkdir(parents=True)
    for name, entries in (("zh_hans", ui), ("zh_hant", ui_hant)):
        (repo / f"content/text/ui/{name}.json").write_text(
            json.dumps({"entries": entries}, ensure_ascii=False), encoding="utf-8"
        )
    (repo / "core").mkdir()
    (repo / "core/a.gd").write_text(
        'const X := "dos-zh:MESSAGE.DAT:byte:00000002"\nconst Y := "dos-zh:CODE.EXE:byte:00000001"\n'
        'func f():\n\tTextRef.ui("missing.key")\n',
        encoding="utf-8",
    )
    (repo / "game").mkdir()
    return data, repo


def _issues(result: dict, check: str) -> set[tuple[str, str]]:
    return {
        (r["text_id"], r["locale"]) for r in result["issues"] if r["check"] == check
    }


@pytest.fixture
def result(tmp_path):
    data, repo = _fixture(tmp_path)
    everything = set(range(0x20, 0x30000)) - {ord("丙"), ord("那")}
    return checks.run(data, repo, {"zh_Hans": everything, "zh_Hant": everything})


def test_placeholder_and_control_mismatches_against_traditional_original(result):
    assert ("dos-zh:MESSAGE.DAT:byte:00000000", "zh_hans") in _issues(
        result, "placeholder_mismatch"
    )
    assert _issues(result, "control_position") == {
        ("dos-zh:MESSAGE.DAT:byte:00000001", "zh_hans")
    }
    assert ("story:modern.a", "zh_hans") in _issues(result, "placeholder_mismatch")


def test_font_coverage_and_glyph_markers(result):
    font = _issues(result, "font_missing")
    assert ("dos-zh:MESSAGE.DAT:byte:00000002", "zh_hans") in font
    assert ("dos-zh:MESSAGE.DAT:byte:00000005", "zh_hant_original") in font
    assert result["font_missing_codepoints"]["zh_Hans"] == ["U+4E19", "U+90A3"]
    assert ("dos-zh:MESSAGE.DAT:byte:00000005", "zh_hans") in _issues(
        result, "glyph_marker"
    )


def test_bindings_cover_tables_code_ui_aliases_and_ui_keys(result):
    missing = {
        r["text_id"] for r in result["issues"] if r["check"] == "binding_missing"
    }
    assert {
        "dos-zh:ITEM.MES:byte:00000000",
        "dos-zh:CODE.EXE:byte:00000001",
        "dos-zh:MISSING.DAT:byte:00000000",
        "ui:missing.key",
    } <= missing
    assert "dos-zh:MESSAGE.DAT:byte:00000002" not in missing
    assert _issues(result, "binding_unbound") == {("ui:todo", "zh_hans")}


def test_length_risks(result):
    grew = _issues(result, "length_grew")
    assert ("dos-zh:MESSAGE.DAT:byte:00000002", "zh_hans") in grew
    assert ("dos-zh:MESSAGE.DAT:byte:00000003", "zh_hans") in grew
    assert _issues(result, "exceeds_field") == {
        ("dos-zh:NAME.TBL:byte:00000000", "zh_hans")
    }
    assert {("story:modern.a", "zh_hans"), ("ui:menu.long", "zh_hans")} <= _issues(
        result, "length_new_copy"
    )
    assert result["line_width_limits"]["menu"] == 0


def test_structure_and_conversion_checks(result):
    structure = _issues(result, "structure_mismatch")
    assert ("dos-zh:SNR1.MES:byte:00000000", "zh_hant") in structure
    assert ("ui:todo", "zh_hant") in structure
    assert ("dos-zh:MESSAGE.DAT:byte:00000000", "zh_hans") in structure
    assert _issues(result, "residual_traditional") == {
        ("dos-zh:MESSAGE.DAT:byte:00000004", "zh_hans")
    }
    assert _issues(result, "non_chinese_converted") == {
        ("image-text:dos-zh:X:0:record-0", "zh_hans")
    }
    assert ("dos-zh:MESSAGE.DAT:byte:00000006", "zh_hans") in _issues(
        result, "legacy_punctuation"
    )
    assert ("dos-zh:MESSAGE.DAT:byte:00000006", "zh_hans") in _issues(
        result, "trailing_padding"
    )


def test_report_has_only_ids_codes_and_numbers(result):
    assert result["schema"] == checks.SCHEMA
    assert set(result["summary"]["by_check"]) == set(checks.SEVERITY)
    texts = {"金", "甲乙", "塞維爾", "時代"}
    dumped = json.dumps(result["issues"], ensure_ascii=False)
    assert not any(t in dumped for t in texts)


def test_width_counts_wide_characters_and_placeholder_minimum():
    assert checks.width("甲a") == 3
    assert checks.width("{0:5d}元") == 7
    assert checks.lines({"text": "甲乙丙", "controls": [{**NL, "at": 1}]}) == [
        "甲",
        "乙丙",
    ]


def _sfnt(subtables: list[tuple[int, int, bytes]]) -> bytes:
    cmap = struct.pack(">HH", 0, len(subtables))
    offset = 4 + 8 * len(subtables)
    body = b""
    for platform, encoding, data in subtables:
        cmap += struct.pack(">HHI", platform, encoding, offset + len(body))
        body += data
    cmap += body
    return (
        b"OTTO"
        + struct.pack(">HHHH", 1, 16, 0, 0)
        + struct.pack(">4sIII", b"cmap", 0, 28, len(cmap))
        + cmap
    )


def test_cmap_format4_and_format12_skip_notdef_glyphs():
    ends, starts, deltas, ranges = (
        (0x42, 0x4E01, 0xFFFF),
        (0x41, 0x4E00, 0xFFFF),
        (1 - 0x41, 0, 1),
        (0, 4, 0),
    )
    format4 = struct.pack(">HHHHHHH", 4, 0, 0, 6, 0, 0, 0)
    format4 += struct.pack(">3H", *ends) + b"\0\0" + struct.pack(">3H", *starts)
    format4 += (
        struct.pack(">3h", *deltas)
        + struct.pack(">3H", *ranges)
        + struct.pack(">2H", 5, 0)
    )
    assert codepoints(_sfnt([(3, 1, format4)])) == {0x41, 0x42, 0x4E00}
    format12 = struct.pack(">HHIII", 12, 0, 28, 0, 1) + struct.pack(
        ">III", 0x20000, 0x20001, 7
    )
    assert codepoints(_sfnt([(3, 1, format4), (3, 10, format12)])) == {0x20000, 0x20001}
    with pytest.raises(ValueError):
        codepoints(b"not a font")


def test_runtime_fonts_follow_font_resolver_config():
    fonts = runtime_fonts(ROOT)
    assert set(fonts) == {"zh_Hans", "zh_Hant"}
    path = fonts["zh_Hans"]
    if path.read_bytes()[:4] != b"OTTO":
        pytest.skip("字体为 LFS 指针，未检出实体文件")
    covered = codepoints(path.read_bytes())
    assert ord("的") in covered and ord("A") in covered
