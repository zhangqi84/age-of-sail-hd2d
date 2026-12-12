"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
#316：简体句点与异体字规范化、D8C6 字码映射。

- 规则单元测试不依赖构建产物；
- 构建产物断言读 NEWKOUKAI2_DATA 指向的 data 目录（不入库），未配置时跳过。
"""

import json
import os
from pathlib import Path

import pytest

from tools.content.text import apply_code_markers, load_glyph_compat
from tools.text import checks, hans_rules

ROOT = Path(__file__).resolve().parents[2]
TABLE = ROOT / "content/text/glyph_compat.json"
# 原版 3 处 D8C6：字码在 SNR3.MES 0x147F、SNR5.MES 0x52C 与 0x1014，
# 分别落在下面 3 条文本（text_id 为条目起点偏移）里。
D8C6_ENTRIES = (
    "dos-zh:SNR3.MES:byte:0000146D",
    "dos-zh:SNR5.MES:byte:00000518",
    "dos-zh:SNR5.MES:byte:00001004",
)


def _entry(text: str, ats: list[int] = ()) -> dict:
    controls = [{"at": at, "kind": "NEWLINE", "raw_hex": "0a"} for at in ats]
    return {"text": text, "controls": controls, "bindings": []}


def _counts(changes: list[dict]) -> dict:
    return {(r["rule"], r["from"], r["exception"]): r["count"] for r in changes}


def test_period_becomes_full_stop_but_decimal_point_stays_a_point():
    result, changes = hans_rules.normalize("t", _entry("体长１․５公尺，易于亲近人․"))
    assert result["text"] == "体长１．５公尺，易于亲近人。"
    assert _counts(changes) == {
        ("decimal-point", "․", False): 1,
        ("period", "․", False): 1,
    }


def test_zhe_particle_uses_exception_words():
    text = "土著人等著你，是著名的著作，恶名昭著，战功卓著，别著急"
    result, changes = hans_rules.normalize("t", _entry(text))
    assert result["text"] == "土著人等着你，是著名的著作，恶名昭著，战功卓著，别着急"
    counts = _counts(changes)
    assert counts[("zhe-particle", "著", False)] == 2
    assert sum(v for (rule, _, exc), v in counts.items() if exc) == 5


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("甚么？", "什么？"),
        ("开砲了，大砲", "开炮了，大炮"),
        ("击沈敌船，会沈入海底", "击沉敌船，会沉入海底"),
        ("沈先生", "沈先生"),
        ("游戏软体", "游戏软件"),
        ("缘份", "缘分"),
    ],
)
def test_variant_rules(text, expected):
    assert hans_rules.normalize("t", _entry(text))[0]["text"] == expected


def test_shorter_replacement_shifts_controls_and_skips_placeholders():
    # 记忆体→内存 短一个字，其后的控制左移 1；占位符内部不参与匹配。
    entry = _entry("记忆体不足{0:s}․\n甚么", [0, 3, 10, 11])
    result, _ = hans_rules.normalize("t", entry)
    assert result["text"] == "内存不足{0:s}。\n什么"
    assert [c["at"] for c in result["controls"]] == [0, 2, 9, 10]
    assert entry["text"] == "记忆体不足{0:s}․\n甚么"


def test_control_inside_shrinking_word_is_rejected():
    with pytest.raises(ValueError):
        hans_rules.normalize("t", _entry("记忆体", [1]))


def test_japanese_entry_and_clean_entry_are_untouched():
    for text in ("ディスクエラー․甚么", "没有要改的"):
        entry = _entry(text)
        assert hans_rules.normalize("t", entry) == (entry, [])


def test_residual_reports_rule_ids_but_not_exceptions():
    assert hans_rules.residual("土著，著名，沈先生，缘分。") == []
    assert hans_rules.residual("等著，甚么，砲，击沈，软体，记忆体，缘份․") == [
        "chen-sink",
        "neicun",
        "pao",
        "ruanjian",
        "shenme",
        "yuanfen",
        "zhe-particle",
    ]


def test_summary_counts_text_ids_and_exceptions():
    changes = []
    for key, text in (("a", "等著，土著"), ("b", "看著看著")):
        changes += hans_rules.normalize(key, _entry(text))[1]
    summary = hans_rules.summarize(changes)
    assert summary["zhe-particle"] == {"text_ids": 2, "replaced": 3, "exceptions": 1}


def test_d8c6_code_marker_maps_to_li():
    compat = load_glyph_compat(TABLE)
    assert {k: v[0] for k, v in compat["codes"].items()} == {"⟦CODE:D8C6⟧": "裏"}
    source, changes = apply_code_markers("t", "好在那⟦CODE:D8C6⟧呢？", compat)
    assert source == "好在那裏呢？"
    assert [(r["code"], r["count"]) for r in changes] == [("D8C6", 1)]
    assert apply_code_markers("t", "没有", compat) == ("没有", [])


def _built_data() -> Path:
    configured = os.environ.get("NEWKOUKAI2_DATA", "")
    if not configured:
        pytest.skip("未配置 NEWKOUKAI2_DATA；构建产物不入库")
    return Path(configured)


def _package(data: Path, locale: str) -> dict:
    path = data / "text" / f"{locale}.json"
    return json.loads(path.read_text(encoding="utf-8"))["entries"]


def test_built_d8c6_entries_show_li_in_every_layer():
    data = _built_data()
    for locale, char in (
        ("zh_hant_original", "裏"),
        ("zh_hant", "裏"),
        ("zh_hans", "里"),
    ):
        entries = _package(data, locale)
        for text_id in D8C6_ENTRIES:
            text = entries[text_id]["text"]
            assert char in text and "⟦CODE:" not in text, (locale, text_id)
    index = json.loads((data / "text/index.json").read_text(encoding="utf-8"))
    assert sorted(r["text_id"] for r in index["code_markers"]) == list(D8C6_ENTRIES)


def test_built_hans_has_no_legacy_period_variant_or_glyph_marker():
    data = _built_data()
    result = checks.run(data, ROOT)
    by_check = result["summary"]["by_check"]
    assert by_check["glyph_marker"]["issues"] == 0
    assert by_check["residual_variant"]["issues"] == 0
    hans_legacy = [
        r
        for r in result["issues"]
        if r["check"] == "legacy_punctuation" and r["locale"] == "zh_hans"
    ]
    assert hans_legacy == []
    hant = _package(data, "zh_hant")
    assert any("․" in e["text"] for e in hant.values())


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("他叫若昂•法雷尔", "他叫若昂·法雷尔"),
        ("{0:s}•{1:s}，你来得正好", "{0:s}·{1:s}，你来得正好"),
        ("我是萨莎•{0:s}", "我是萨莎·{0:s}"),
        ("Ａ•Ｂ", "Ａ•Ｂ"),
        ("•甲", "•甲"),
    ],
)
def test_name_separator_only_between_names(text, expected):
    result, changes = hans_rules.normalize("t", _entry(text))
    assert result["text"] == expected
    assert all(r["rule"] == "name-separator" for r in changes)
    assert all(r["exception"] == (text == expected) for r in changes)


def test_new_copy_quotes_and_residual():
    entry = _entry("原版「音乐」开关", [2])
    result, changes = hans_rules.normalize_new_copy("ui:x", entry)
    assert result["text"] == "原版“音乐”开关"
    assert [c["at"] for c in result["controls"]] == [2]
    assert {(r["from"], r["to"]) for r in changes} == {("「", "“"), ("」", "”")}
    # 原版正文的规范化不处理「」；新增文案的残留检查才报。
    assert hans_rules.normalize("t", _entry("「甲」"))[0]["text"] == "「甲」"
    assert hans_rules.residual("「甲」") == []
    assert hans_rules.residual("「甲」若昂•法", new_copy=True) == [
        "name-separator",
        "new-copy-quotes",
    ]
