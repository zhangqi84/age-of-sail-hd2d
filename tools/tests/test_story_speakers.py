"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT、ACC-X-CONTENT
RC-044 剧情说话人名牌：content/story/speakers/ 下每个事件一份说话人名字表：键为头像号（可加窗口槽），值为 story:speaker.* 语言包键。
格式见 docs/story/speakers.md。这里只查文件结构，名字是否判断正确由人工评审。
"""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPEAKERS = ROOT / "content/story/speakers"
TIERS = ROOT / "content/story/tiers.json"
DEFAULTS = ROOT / "content/story/speaker_defaults.json"
OVERRIDES = ROOT / "content/story/speaker_overrides.json"
EXPORTS = ROOT / "export_presets.cfg"
PACKS = [
    ROOT / f"content/text/story_modern/{locale}.json"
    for locale in ("zh_hans", "zh_hant")
]
EVENT = re.compile(r"^(SNR[0-9]):([0-9A-F]{8})$")


def _files():
    return sorted(SPEAKERS.glob("*.json"))


def test_every_file_is_named_after_its_event():
    assert _files()
    for path in _files():
        doc = json.loads(path.read_text(encoding="utf-8"))
        found = EVENT.match(doc["event"])
        assert found, path.name
        assert path.name == f"{found[1].lower()}_{found[2].lower()}.json"
        assert set(doc) == {"event", "speakers"}, path.name


def _pack(path):
    return json.loads(path.read_text(encoding="utf-8"))["entries"]


def test_rows_are_hero_named_or_left_blank():
    packs = [_pack(path) for path in PACKS]
    for path in _files():
        doc = json.loads(path.read_text(encoding="utf-8"))
        keys = set()
        for row in doc["speakers"]:
            assert isinstance(row["face"], int) and row["face"] >= 0, path.name
            window = row.get("window")
            assert window is None or window in range(4), path.name
            key = (row["face"], window)
            assert key not in keys, f"{path.name} 头像 {key} 重复"
            keys.add(key)
            if row.get("hero"):
                assert set(row) <= {"face", "window", "hero"}, path.name
                continue
            assert set(row) <= {"face", "window", "name", "basis"}, path.name
            assert row["basis"].strip(), f"{path.name} 头像 {key} 缺依据"
            name = row["name"]
            if name is None:
                continue
            assert name.startswith("story:speaker."), (
                f"{path.name} 名字要用 story:speaker.* 键"
            )
            for pack in packs:
                text = pack[name]["text"]
                assert text and text.strip() == text, f"{path.name} {name}"
                assert "{" not in text, (
                    f"{name} 只有一位主角会走到，名字写字面量，不带占位"
                )


def test_opening_and_tier_a_events_are_covered():
    tiers = json.loads(TIERS.read_text(encoding="utf-8"))["events"]
    have = {json.loads(p.read_text(encoding="utf-8"))["event"] for p in _files()}
    missing = [e["event"] for e in tiers if e["tier"] == "A" and e["event"] not in have]
    assert not missing


def _default_rows():
    scripts = json.loads(DEFAULTS.read_text(encoding="utf-8"))["scripts"]
    return [(script, row) for script, rows in scripts.items() for row in rows]


def test_script_defaults_agree_with_event_tables_or_are_verified():
    """RC-044：事件表里出现过的头像须始终是默认的那个人；没出现过的要有线 3 逐句核定（C4，#1213）。"""
    fixed = {}
    for path in _files():
        doc = json.loads(path.read_text(encoding="utf-8"))
        script = doc["event"].split(":")[0]
        for row in doc["speakers"]:
            name = "HERO" if row.get("hero") else row.get("name")
            fixed.setdefault((script, row["face"]), set()).add(name)
    seen = set()
    for script, row in _default_rows():
        assert EVENT.match(f"{script}:00000000"), script
        assert set(row) == {"face", "name", "basis"}, (script, row)
        assert row["basis"].strip()
        key = (script, row["face"])
        assert key not in seen, f"{key} 重复"
        seen.add(key)
        if key in fixed:
            assert fixed[key] == {row["name"]}, f"{key} 事件表里不是始终同一个人"
        else:
            assert row["basis"].startswith("线 3 核定"), f"{key} 事件表里没有、也没核定"


def test_script_defaults_are_exported():
    assert EXPORTS.read_text(encoding="utf-8").count(
        "content/story/speaker_defaults.json"
    ) == (EXPORTS.read_text(encoding="utf-8").count("content/story/speakers/*"))


def test_every_speaker_key_is_used():
    """名字键可由事件表、剧本默认表或逐句换人表（#1213）使用。"""
    rows = [
        row
        for path in _files()
        for row in json.loads(path.read_text(encoding="utf-8"))["speakers"]
    ]
    rows += [row for _, row in _default_rows()]
    rows += json.loads(OVERRIDES.read_text(encoding="utf-8"))["lines"].values()
    used = {
        row["name"]
        for row in rows
        if (row.get("name") or "").startswith("story:speaker.")
    }
    for pack in (_pack(path) for path in PACKS):
        assert {key for key in pack if key.startswith("story:speaker.")} == used
