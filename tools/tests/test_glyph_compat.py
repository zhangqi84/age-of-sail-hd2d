"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
#243：运行时字库覆盖与 Big5 兼容符号归一化。

- 映射表单元测试不依赖构建产物；
- 字库覆盖测试读 NEWKOUKAI2_DATA 指向的构建产物（不入库），未配置时跳过；
  字体为 LFS 指针时同样跳过。
"""

import json
import os
from pathlib import Path

import pytest

from tools.content.text import apply_glyph_compat, load_glyph_compat
from tools.text import checks
from tools.text.font_cmap import codepoints, runtime_fonts

ROOT = Path(__file__).resolve().parents[2]
TABLE = ROOT / "content/text/glyph_compat.json"
LOCALES = ("zh_Hant_original", "zh_Hant", "zh_Hans")


def _entry(text: str, ats: list[int]) -> dict:
    controls = [{"at": at, "kind": "NEWLINE", "raw_hex": "0a"} for at in ats]
    return {"text": text, "controls": controls, "bindings": []}


def test_table_maps_big5_compat_symbols_and_name_separator():
    compat = load_glyph_compat(TABLE)
    assert compat["kind"] == "glyph_compat"
    assert compat["locales"] == LOCALES
    assert {k: v[0] for k, v in compat["table"].items()} == {
        "∼": "～",
        "﹒": "·",
        "﹑": "、",
        "℗": "(P)",
        "•": "·",  # 2026-12-06 主导定：繁体人名间隔号与现代文案统一
    }


@pytest.mark.parametrize("locale", LOCALES)
def test_mapping_applies_to_every_display_layer_and_shifts_controls(locale):
    compat = load_glyph_compat(TABLE)
    entry = _entry("５∼１０℗甲﹑乙﹒丙", [0, 4, 5, 6, 10])
    result, changes = apply_glyph_compat("t", locale, entry, compat)
    assert result["text"] == "５～１０(P)甲、乙·丙"
    # 控制位置按替换前字符对齐：℗ 之后整体后移 2。
    assert [c["at"] for c in result["controls"]] == [0, 4, 7, 8, 12]
    assert entry["text"] == "５∼１０℗甲﹑乙﹒丙"
    assert {row["from"]: row["count"] for row in changes} == {
        "U+223C": 1,
        "U+2117": 1,
        "U+FE51": 1,
        "U+FE52": 1,
    }
    assert all(
        row["kind"] == "glyph_compat" and row["locale"] == locale and row["reason"]
        for row in changes
    )


def test_untouched_entry_is_returned_as_is():
    compat = load_glyph_compat(TABLE)
    entry = _entry("没有兼容符号", [])
    assert apply_glyph_compat("t", "zh_Hans", entry, compat) == (entry, [])
    assert apply_glyph_compat("t", "ja", _entry("∼", []), compat)[1] == []


def test_runtime_fonts_cover_every_mapping_target():
    fonts = runtime_fonts(ROOT)
    data = {k: p.read_bytes() for k, p in fonts.items()}
    if any(not raw.startswith(b"OTTO") for raw in data.values()):
        pytest.skip("字体为 LFS 指针，未检出实体文件")
    compat = load_glyph_compat(TABLE)
    for locale, raw in data.items():
        covered = codepoints(raw)
        for target, _ in compat["table"].values():
            assert all(ord(c) in covered for c in target), (locale, target)


def _built_data() -> Path:
    configured = os.environ.get("NEWKOUKAI2_DATA", "")
    if not configured:
        pytest.skip("未配置 NEWKOUKAI2_DATA；构建产物不入库")
    fonts = runtime_fonts(ROOT)
    if any(not p.read_bytes()[:4] == b"OTTO" for p in fonts.values()):
        pytest.skip("字体为 LFS 指针，未检出实体文件")
    return Path(configured)


def test_runtime_fonts_have_no_missing_glyph_for_any_built_entry():
    data = _built_data()
    result = checks.run(data, ROOT)
    assert result["summary"]["by_check"]["font_missing"]["issues"] == 0
    missing = result["font_missing_codepoints"]
    assert all(not codes for codes in missing.values()), missing


def test_built_index_registers_glyph_compat_changes():
    data = _built_data()
    index = json.loads((data / "text/index.json").read_text(encoding="utf-8"))
    rows = index["glyph_compat"]
    assert index["counts"]["glyph_compat"] == len(rows) > 0
    assert {row["locale"] for row in rows} == set(LOCALES)
    compat = load_glyph_compat(TABLE)
    sources = set(compat["table"])
    for locale in LOCALES:
        package = json.loads(
            (data / "text" / f"{locale.lower()}.json").read_text(encoding="utf-8")
        )
        for entry in package["entries"].values():
            assert not sources.intersection(entry.get("text", "")), locale
