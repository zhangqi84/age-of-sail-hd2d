"""需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
#220 剧情改写文本包（content/text/story_modern/）与 A 级事件元数据（content/story/tiers.json）：
schema、两种语言键集一致、改写条目记录原文 ID 与来源、元数据与分级清单一致、构建时随数据输出。
"""

import json
import os
import re
from pathlib import Path

from jsonschema import Draft202012Validator
import pytest

ROOT = Path(__file__).resolve().parents[2]
TEXT_SCHEMA = ROOT / "tools/schema/story-text.schema.json"
TIERS_SCHEMA = ROOT / "tools/schema/story-tiers.schema.json"
PACK = ROOT / "content/text/story_modern"
TIERS = ROOT / "content/story/tiers.json"
TIER_DOC = ROOT / "docs/story/presentation-tiers.md"
LOCALES = {"zh_hans": "zh_Hans", "zh_hant": "zh_Hant"}


def _load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def _validator(path: Path) -> Draft202012Validator:
    schema = _load(path)
    Draft202012Validator.check_schema(schema)
    return Draft202012Validator(schema)


@pytest.mark.parametrize("locale", sorted(LOCALES))
def test_story_pack_matches_schema(locale):
    data = _load(PACK / f"{locale}.json")
    _validator(TEXT_SCHEMA).validate(data)
    assert data["locale"] == LOCALES[locale]


def test_story_pack_locales_share_keys_and_sources():
    hans = _load(PACK / "zh_hans.json")["entries"]
    hant = _load(PACK / "zh_hant.json")["entries"]
    assert list(hans) == list(hant)
    placeholder = re.compile(r"\{[0-9]+:[^{}]+\}")
    for key, entry in hans.items():
        other = hant[key]
        assert entry.get("rewrite_of") == other.get("rewrite_of"), key
        assert placeholder.findall(entry["text"]) == placeholder.findall(other["text"])


def test_rewrites_record_original_id_and_source():
    rewrites = {
        key: entry
        for key, entry in _load(PACK / "zh_hans.json")["entries"].items()
        if key.startswith("story:modern.")
    }
    assert rewrites, "改写条目已自 UI 包迁入"
    for key, entry in rewrites.items():
        assert entry["rewrite_of"].startswith("dos-zh:SNR"), key
        assert entry["source_note"].startswith("现代改写，非原版"), key


@pytest.mark.parametrize(
    "mutate",
    [
        lambda d: d["entries"].update({"ui:story.x": d["entries"].popitem()[1]}),
        lambda d: next(iter(d["entries"].values())).pop("rewrite_of"),
        lambda d: next(iter(d["entries"].values())).update(source_note="原版"),
        lambda d: d.update(locale="ja"),
    ],
)
def test_story_pack_schema_rejects_invalid(mutate):
    data = _load(PACK / "zh_hans.json")
    mutate(data)
    assert list(_validator(TEXT_SCHEMA).iter_errors(data))


def test_ui_pack_no_longer_holds_story_rewrites():
    for locale in LOCALES:
        entries = _load(ROOT / f"content/text/ui/{locale}.json")["entries"]
        assert not [key for key in entries if key.startswith("ui:story.modern.")]


def test_tiers_metadata_matches_schema_and_pack():
    data = _load(TIERS)
    _validator(TIERS_SCHEMA).validate(data)
    assert TIERS.read_text(encoding="utf-8") == (
        json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    )
    heroes = {row["hero"] for row in data["heroes"]}
    events = [row["event"] for row in data["events"]]
    assert len(events) == len(set(events))
    for locale in LOCALES:
        entries = _load(PACK / f"{locale}.json")["entries"]
        for row in data["heroes"]:
            assert row["name"] in entries
        for row in data["events"]:
            assert row["hero"] in heroes
            assert row["title"] in entries
            script, offset = row["event"].split(":")
            assert row["title"].endswith(f"{script.lower()}_{offset.lower()}")


def test_tiers_metadata_lists_every_a_event_of_tier_document():
    section = TIER_DOC.read_text(encoding="utf-8").split("## 3. A 级事件")[1]
    section = section.split("## 4.")[0]
    documented = re.findall(r"^\| (SNR[0-9]:[0-9A-F]{8}) \|", section, re.MULTILINE)
    assert [row["event"] for row in _load(TIERS)["events"]] == documented


def test_every_description_is_listed_in_tiers_metadata():
    listed = {row["event"] for row in _load(TIERS)["events"]}
    for path in sorted((ROOT / "content/story/presentation").glob("*.json")):
        assert _load(path)["event"] in listed, path.name


@pytest.mark.parametrize("locale", sorted(LOCALES))
def test_built_data_carries_story_pack(locale):
    configured = os.environ.get("NEWKOUKAI2_DATA", "")
    if not configured:
        pytest.skip("未配置 NEWKOUKAI2_DATA；构建产物不入库")
    built = Path(configured) / "text/story_modern" / f"{locale}.json"

    # 构建会把 DEC-TEXT-REVIEW 复核结果写进 review / review_record，比对时忽略。
    def strip(document: dict) -> dict:
        drop = ("review", "review_record")
        entries = {
            key: {k: v for k, v in entry.items() if k not in drop}
            for key, entry in document["entries"].items()
        }
        return {**document, "entries": entries}

    assert strip(_load(built)) == strip(_load(PACK / f"{locale}.json"))


def test_tiers_use_the_pieter_route_key_and_keep_existing_text_reference():
    document = _load(TIERS)
    row = next(row for row in document["heroes"] if row["script"] == "SNR5")
    assert row["hero"] == "pieter"
    assert row["name"] == "story:gallery.hero.pietro"
    assert {
        row["hero"] for row in document["events"] if row["event"].startswith("SNR5:")
    } == {"pieter"}
