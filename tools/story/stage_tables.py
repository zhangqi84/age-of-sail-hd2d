"""C4 剧情演出统一解析：把说话人表并成 data/events/stage.json，供核心 StageResolver 读。

来源（都在 content/story/ 下，线 3 维护）：
- speakers/<snrN_事件偏移>.json：事件说话人表；
- speaker_defaults.json：剧本级默认（同一剧本里这个头像都是同一人）；
- speaker_overrides.json：逐句换人表（RC-175，原版画错了人的台词）。
核心不读 res://content，运行时只认这里产出的一份。
"""

import json
from pathlib import Path

STORY = Path("content/story")
FORMAT_VERSION = 1
SPEAKER_KINDS = {
    "hero",
    "official",
    "attendant",
    "guard",
    "king",
    "advisor_mate_first",
    "advisor_accountant_first",
    "narration",
}


def _row(raw: dict, where: str) -> dict:
    face = raw.get("face")
    if not isinstance(face, int) or face < 0:
        raise ValueError(f"{where}：face 必须是非负整数")
    row: dict = {"face": face}
    if "window" in raw:
        window = raw["window"]
        if not isinstance(window, int) or not 0 <= window <= 3:
            raise ValueError(f"{where}：window 只能是 0..3")
        row["window"] = window
    if raw.get("hero") is True:
        row["hero"] = True
    elif "name" in raw:
        name = raw["name"]
        if name is not None and not (
            isinstance(name, str) and name.startswith("story:")
        ):
            raise ValueError(f"{where}：name 必须是 story: 文本键或 null")
        row["name"] = name
    else:
        raise ValueError(f"{where}：要有 hero 或 name")
    return row


def _event_key(path: Path, declared: str) -> str:
    # 文件名 snr1_00000032.json ↔ event 字段 "SNR1:00000032"
    script, offset = path.stem.split("_", 1)
    key = f"{script.upper()}:{offset.upper()}"
    if declared != key:
        raise ValueError(f"{path.name}：event 字段 {declared} 与文件名不符")
    return key


def build_stage(repo: Path) -> dict:
    story = repo / STORY
    events: dict = {}
    for path in sorted((story / "speakers").glob("*.json")):
        document = json.loads(path.read_text(encoding="utf-8"))
        key = _event_key(path, document.get("event", ""))
        events[key] = [
            _row(raw, f"{path.name}#{index}")
            for index, raw in enumerate(document["speakers"])
        ]
    defaults_doc = json.loads(
        (story / "speaker_defaults.json").read_text(encoding="utf-8")
    )
    defaults: dict = {}
    for script, rows in sorted(defaults_doc["scripts"].items()):
        defaults[script] = [
            _row(raw, f"speaker_defaults.json:{script}#{index}")
            for index, raw in enumerate(rows)
        ]
        if any("window" in row for row in defaults[script]):
            raise ValueError(f"speaker_defaults.json:{script}：默认表不按窗口区分")
    overrides_doc = json.loads(
        (story / "speaker_overrides.json").read_text(encoding="utf-8")
    )
    overrides: dict = {}
    for text_key, raw in sorted(overrides_doc["lines"].items()):
        if "speaker" in raw:
            if raw["speaker"] not in SPEAKER_KINDS:
                raise ValueError(f"speaker_overrides.json:{text_key}：未知说话人种类")
            overrides[text_key] = {"speaker": raw["speaker"]}
        elif isinstance(raw.get("face"), int) and raw["face"] >= 0:
            overrides[text_key] = {"face": raw["face"]}
        elif "name" in raw:
            name = raw["name"]
            if name is not None and not (
                isinstance(name, str) and name.startswith("story:")
            ):
                raise ValueError(
                    f"speaker_overrides.json:{text_key}：name 必须是 story: 文本键或 null"
                )
            overrides[text_key] = {"name": name}
        else:
            raise ValueError(
                f"speaker_overrides.json:{text_key}：要有 speaker、face 或 name"
            )
    return {
        "format_version": FORMAT_VERSION,
        "events": events,
        "defaults": defaults,
        "overrides": overrides,
    }
