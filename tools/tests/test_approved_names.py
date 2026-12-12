"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
#258：用户审定译名只改显示层，按 ID 限定同名人物，保留控制和原文 SHA。
"""

import pytest

from tools.text.approved_names import ApprovedNames


def _rule(current, suggested, **fields):
    return {
        "category": "人名",
        "original": current,
        "current": current,
        "suggested": suggested,
        "review": "user_approved",
        "review_date": "2026-10-18",
        "status": "建议改",
        **fields,
    }


def _entry(text, controls=None):
    return {
        "text": text,
        "controls": controls or [],
        "bindings": [{"index": 0, "format": "s"}],
        "literal_tokens": ["percent"],
        "source_sha256": "source-kept",
    }


def test_names_are_hans_only_and_controls_follow_length_changes():
    rules = ApprovedNames([_rule("塞维尔", "塞维利亚")])
    entry = _entry("去塞维尔{0:s}塞维尔", [{"at": 4}, {"at": 9}])
    changed, records = rules.apply("id", "zh_Hans", entry)
    assert changed["text"] == "去塞维利亚{0:s}塞维利亚"
    assert changed["controls"] == [{"at": 5}, {"at": 10}]
    assert changed["source_sha256"] == "source-kept"
    assert changed["bindings"] == entry["bindings"]
    assert changed["literal_tokens"] == entry["literal_tokens"]
    assert entry["text"] == "去塞维尔{0:s}塞维尔"
    assert len(records) == 2
    assert [r["at"] for r in records] == [1, 9]
    assert all(r["text_id"] == "id" and r["locale"] == "zh_Hans" for r in records)
    assert all(r["source_sha256"] == "source-kept" for r in records)
    for locale in ("zh_Hant", "zh_Hant_original"):
        assert rules.apply("id", locale, entry) == (entry, [])


def test_scoped_homonyms_only_change_the_exact_approved_ids():
    rules = ApprovedNames(
        [
            _rule(
                "约翰",
                "若昂",
                text_ids=["hero", "davis"],
                per_text_id={"hero": "若昂", "davis": "约翰"},
            ),
        ]
    )
    assert rules.apply("hero", "zh_Hans", _entry("约翰"))[0]["text"] == "若昂"
    for identifier in ("davis", "random-name", "story:unbound"):
        assert rules.apply(identifier, "zh_Hans", _entry("约翰"))[1] == []


def test_replacement_is_longest_once_and_kept_names_protect_substrings():
    rules = ApprovedNames(
        [
            _rule("甲", "乙", text_ids=["one"]),
            _rule("乙", "丙", text_ids=["two"]),
            _rule("安冬尼", "安东尼"),
            _rule("安冬尼奥", "安东尼奥"),
            _rule("安冬尼岛", "安冬尼岛"),
        ]
    )
    assert rules.apply("one", "zh_Hans", _entry("甲"))[0]["text"] == "乙"
    changed, records = rules.apply("id", "zh_Hans", _entry("安冬尼奥、安冬尼岛"))
    assert changed["text"] == "安东尼奥、安冬尼岛"
    assert len(records) == 1


def test_single_character_port_name_does_not_replace_ordinary_words():
    rules = ApprovedNames([_rule("界", "堺", category="港口名", text_ids=["port"])])
    assert rules.apply("port", "zh_Hans", _entry("界"))[0]["text"] == "堺"
    assert rules.apply("narration", "zh_Hans", _entry("世界的边界"))[1] == []


def test_placeholders_and_japanese_entries_never_enter_name_replacements():
    rules = ApprovedNames([_rule("塞维尔", "塞维利亚")])
    assert rules.apply("id", "zh_Hans", _entry("{0:塞维尔}"))[1] == []
    assert rules.apply("id", "zh_Hans", _entry("塞维尔へ"))[1] == []


def test_control_inside_a_length_changing_name_is_rejected():
    rules = ApprovedNames([_rule("塞维尔", "塞维利亚")])
    with pytest.raises(ValueError, match="控制"):
        rules.apply("id", "zh_Hans", _entry("塞维尔", [{"at": 1}]))


def test_only_approved_rows_are_used_and_conflicting_rules_fail():
    rules = ApprovedNames([_rule("塞维尔", "塞维利亚", review="machine")])
    assert rules.apply("id", "zh_Hans", _entry("塞维尔"))[1] == []
    with pytest.raises(ValueError, match="日期"):
        ApprovedNames([_rule("塞维尔", "塞维利亚", review_date="")])
    with pytest.raises(ValueError, match="冲突"):
        ApprovedNames([_rule("塞维尔", "塞维利亚"), _rule("塞维尔", "其他")])


def test_kept_rows_do_not_apply_leftover_separator_suggestions():
    rules = ApprovedNames(
        [
            _rule("马可•波罗", "马可·波罗", status="保持"),
        ]
    )
    assert rules.apply("id", "zh_Hans", _entry("马可•波罗"))[1] == []
    assert rules.changed_terms == []


def test_scoped_rules_do_not_silently_expand_when_invalid():
    with pytest.raises(ValueError, match="per_text_id"):
        ApprovedNames([_rule("约翰", "若昂", per_text_id={})])


@pytest.mark.parametrize("text_ids", [[], ["hero"]])
def test_scoped_rules_reject_ids_outside_the_registered_term(text_ids):
    with pytest.raises(ValueError, match="text_ids"):
        ApprovedNames(
            [
                _rule(
                    "约翰",
                    "若昂",
                    text_ids=text_ids,
                    per_text_id={"unreviewed": "若昂"},
                )
            ]
        )


def test_kept_term_cannot_hide_a_scoped_replacement():
    with pytest.raises(ValueError, match="保持"):
        ApprovedNames(
            [
                _rule(
                    "约翰",
                    "约翰",
                    status="保持",
                    text_ids=["hero"],
                    per_text_id={"hero": "若昂"},
                )
            ]
        )


def test_hant_name_rewrites_only_listed_ids_in_zh_hant_layer():
    """RC-087：繁体审定名只改 zh_Hant 层的登记 ID；原文层与简体规则各自独立。"""
    rules = ApprovedNames(
        [
            _rule(
                "马耐斯",
                "玛尼亚",
                original="馬耐斯",
                text_ids=["surname"],
                zh_Hant="瑪尼亞",
            )
        ]
    )
    entry = _entry("馬耐斯")
    changed, records = rules.apply("surname", "zh_Hant", entry)
    assert changed["text"] == "瑪尼亞"
    assert changed["source_sha256"] == "source-kept"
    assert entry["text"] == "馬耐斯"
    assert [(r["locale"], r["original"], r["proposed"]) for r in records] == [
        ("zh_Hant", "馬耐斯", "瑪尼亞")
    ]
    assert rules.apply("other", "zh_Hant", entry) == (entry, [])
    assert rules.apply("surname", "zh_Hant_original", entry) == (entry, [])
    assert rules.apply("surname", "zh_Hans", _entry("马耐斯"))[0]["text"] == "玛尼亚"


def test_hant_name_requires_ids_and_source_text():
    with pytest.raises(ValueError, match="zh_Hant"):
        ApprovedNames([_rule("马耐斯", "玛尼亚", original="馬耐斯", zh_Hant="瑪尼亞")])
    rules = ApprovedNames(
        [
            _rule(
                "马耐斯",
                "玛尼亚",
                original="馬耐斯",
                text_ids=["surname"],
                zh_Hant="瑪尼亞",
            )
        ]
    )
    with pytest.raises(ValueError, match="不在原文"):
        rules.apply("surname", "zh_Hant", _entry("別的"))
