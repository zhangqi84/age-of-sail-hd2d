"""需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
A 级剧情演出描述（content/story/presentation/*.json，#204）的 schema、文件名、改写文本键来源。
改写文本自 #220 起在剧情改写文本包 content/text/story_modern/，不在 UI 包。
配置 NEWKOUKAI2_DATA 时另核对：描述绑定的文本节点确实在该事件可达路径的 C8 上（逐拍与文本节点同步）。
"""

import json
import os
from pathlib import Path

from jsonschema import Draft202012Validator
import pytest

ROOT = Path(__file__).resolve().parents[2]
SCHEMA = ROOT / "tools/schema/story-presentation.schema.json"
DIRECTORY = ROOT / "content/story/presentation"


def _validator() -> Draft202012Validator:
    schema = json.loads(SCHEMA.read_text(encoding="utf-8"))
    Draft202012Validator.check_schema(schema)
    return Draft202012Validator(schema)


def _descriptions() -> list[Path]:
    return sorted(DIRECTORY.glob("*.json"))


def _ui(locale: str) -> dict:
    path = ROOT / f"content/text/ui/{locale}.json"
    return json.loads(path.read_text(encoding="utf-8"))["entries"]


def _story(locale: str) -> dict:
    path = ROOT / f"content/text/story_modern/{locale}.json"
    return json.loads(path.read_text(encoding="utf-8"))["entries"]


def test_sample_description_exists():
    assert (DIRECTORY / "snr1_00000032.json").is_file()


@pytest.mark.parametrize("path", _descriptions(), ids=lambda p: p.name)
def test_description_matches_schema_and_file_name(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    _validator().validate(data)
    assert path.name == data["event"].lower().replace(":", "_") + ".json"
    script = data["event"].split(":")[0]
    for beat in data["beats"]:
        if "text_id" in beat:
            assert beat["text_id"].startswith(f"dos-zh:{script}.MES:")
    # 稳定输出：2 空格缩进、键按字母序。
    assert path.read_text(encoding="utf-8") == (
        json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    )


@pytest.mark.parametrize("path", _descriptions(), ids=lambda p: p.name)
def test_rewrites_use_new_keys_with_source_in_both_locales(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    for beat in data["beats"]:
        text = beat.get("text")
        if text is None:
            continue
        assert text["of"] == beat["text_id"]
        assert text["key"].startswith("story:modern.")
        for locale in ("zh_hans", "zh_hant"):
            assert text["key"] not in _ui(locale), "改写文本不放 UI 包（#220）"
            entry = _story(locale)[text["key"]]
            assert entry["rewrite_of"] == beat["text_id"]
            assert "现代改写" in entry["source_note"]
            assert "text_id" not in entry, "改写走新文本，不改原版文本键"


@pytest.mark.parametrize(
    "mutate",
    [
        lambda d: d.update(tier="B"),
        lambda d: d.update(event="SNR1:32"),
        lambda d: d["beats"][0].update(cue="middle"),
        lambda d: d["beats"][0].update(text_id="dos-zh:SNR1.MES:byte:00001294"),
        lambda d: d["beats"][1].pop("text_id"),
        lambda d: d["beats"][1].update(transition="wipe"),
        lambda d: d["beats"][1]["camera"].update(kind="shake"),
        lambda d: d["beats"][3]["text"].update(key="dos-zh:SNR1.MES:byte:00001962"),
        lambda d: d["beats"][3]["text"].update(
            key="ui:story.modern.snr1_00000032.mission"
        ),
        lambda d: d["beats"][3]["text"].update(source="new"),
        lambda d: d.update(beats=[]),
    ],
)
def test_schema_rejects_invalid_descriptions(mutate):
    data = json.loads((DIRECTORY / "snr1_00000032.json").read_text(encoding="utf-8"))
    mutate(data)
    assert list(_validator().iter_errors(data))


def _format_2() -> dict:
    """样例改成第 2 版：开始拍换到里斯本港外景，若昂站位并走两格；第二拍有插图（3D 舞台被盖住）。"""
    data = json.loads((DIRECTORY / "snr1_00000032.json").read_text(encoding="utf-8"))
    data["format"] = 2
    data["beats"][0]["stage"] = {
        "focus": [48, 70],
        "framing": "side",
        "key": "port:0",
        "kind": "port",
        "time": "evening",
        "weather": "clear",
    }
    data["beats"][0]["actors"] = [
        {"at": [46, 70], "facing": "right", "id": "hero", "walk_to": [48, 70]},
        {"action": "idle", "at": [50, 70], "facing": "left", "id": "person:18"},
    ]
    data["beats"][-1]["hide_stage"] = True
    return data


def test_schema_accepts_format_2_stage_and_actors():
    assert not list(_validator().iter_errors(_format_2()))


@pytest.mark.parametrize(
    "mutate",
    [
        lambda d: d.update(format=1),
        lambda d: d.update(format=3),
        lambda d: d["beats"][0]["stage"].update(kind="castle"),
        lambda d: d["beats"][0]["stage"].pop("key"),
        lambda d: d["beats"][0]["stage"].update(time="noon"),
        lambda d: d["beats"][0]["stage"].update(focus=[-1, 3]),
        lambda d: d["beats"][0]["actors"][0].update(id="joao"),
        lambda d: d["beats"][0]["actors"][0].update(walk_to=[1.5, 2]),
        lambda d: d["beats"][0]["actors"][1].update(action="dance"),
        lambda d: d["beats"][0]["actors"][1].update(facing="north"),
        lambda d: d["beats"][0].update(actors=[]),
    ],
)
def test_schema_rejects_invalid_format_2(mutate):
    data = _format_2()
    mutate(data)
    assert list(_validator().iter_errors(data))


def _reachable_texts(script: dict, entry_id: str) -> set[str]:
    entry = next(row for row in script["entries"] if row["id"] == entry_id)
    nodes = script["nodes"]
    seen, todo, texts = set(), [entry["start"]], set()
    while todo:
        cursor = todo.pop()
        if not cursor or cursor in seen:
            continue
        seen.add(cursor)
        node = nodes[cursor]
        if node.get("op") == "native" and node.get("command") == "c8":
            texts.add(node["args"]["text_id"])
        todo.extend(node["successors"])
    return texts


@pytest.mark.parametrize("path", _descriptions(), ids=lambda p: p.name)
def test_beats_bind_reachable_c8_text_nodes(path):
    configured = os.environ.get("NEWKOUKAI2_DATA", "")
    if not configured:
        pytest.skip("未配置 NEWKOUKAI2_DATA；构建产物不入库")
    data = json.loads(path.read_text(encoding="utf-8"))
    script_name, offset = data["event"].split(":")
    events = Path(configured) / "events" / f"{script_name.lower()}.json"
    script = json.loads(events.read_text(encoding="utf-8"))
    texts = _reachable_texts(script, f"dos-zh:{script_name}.DAT:event:{offset}")
    for beat in data["beats"]:
        if beat["cue"] == "text":
            assert beat["text_id"] in texts
