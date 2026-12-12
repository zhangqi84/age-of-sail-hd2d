"""C4：说话人表合并成 data/events/stage.json，格式错误在构建时拦下。"""

import json
from pathlib import Path

import pytest

from tools.story.stage_tables import build_stage

REPO = Path(__file__).resolve().parents[3]


def _write(root: Path, speakers: dict, defaults: dict, overrides: dict) -> Path:
    story = root / "content/story"
    (story / "speakers").mkdir(parents=True)
    for name, document in speakers.items():
        (story / "speakers" / name).write_text(json.dumps(document), encoding="utf-8")
    (story / "speaker_defaults.json").write_text(
        json.dumps({"scripts": defaults}), encoding="utf-8"
    )
    (story / "speaker_overrides.json").write_text(
        json.dumps({"lines": overrides}), encoding="utf-8"
    )
    return root


def test_repository_tables_build():
    stage = build_stage(REPO)
    assert stage["format_version"] == 1
    assert stage["events"]["SNR1:00000032"][0] == {"face": 0, "hero": True}
    assert "SNR1" in stage["defaults"]
    assert stage["overrides"]["dos-zh:SNR3.MES:byte:000008F5"] == {"face": 2}
    assert stage["overrides"]["ui:pub.message#123"] == {"speaker": "advisor_mate_first"}
    assert stage["overrides"]["dos-zh:SNR2.MES:byte:00005D13"] == {
        "speaker": "narration"
    }


def test_rows_are_normalised(tmp_path):
    root = _write(
        tmp_path,
        {
            "snr2_0000004c.json": {
                "event": "SNR2:0000004C",
                "speakers": [
                    {"face": 3, "window": 1, "name": "story:speaker.x", "basis": "b"},
                    {"face": 4, "name": None, "basis": "b"},
                ],
            }
        },
        {"SNR2": [{"face": 5, "name": "story:speaker.y", "basis": "b"}]},
        {"k": {"speaker": "guard", "basis": "b"}},
    )
    stage = build_stage(root)
    assert stage["events"] == {
        "SNR2:0000004C": [
            {"face": 3, "window": 1, "name": "story:speaker.x"},
            {"face": 4, "name": None},
        ]
    }
    assert stage["defaults"] == {"SNR2": [{"face": 5, "name": "story:speaker.y"}]}
    assert stage["overrides"] == {"k": {"speaker": "guard"}}


@pytest.mark.parametrize(
    "speakers,defaults,overrides,message",
    [
        (
            {"snr2_0000004c.json": {"event": "SNR2:00000050", "speakers": []}},
            {},
            {},
            "与文件名不符",
        ),
        (
            {
                "snr2_0000004c.json": {
                    "event": "SNR2:0000004C",
                    "speakers": [{"face": 3, "name": "老板"}],
                }
            },
            {},
            {},
            "story: 文本键",
        ),
        ({}, {"SNR2": [{"face": 3, "window": 1, "name": None}]}, {}, "不按窗口"),
        ({}, {}, {"k": {"speaker": "ghost"}}, "未知说话人种类"),
        ({}, {}, {"k": {}}, "要有 speaker、face 或 name"),
        ({}, {}, {"k": {"name": "老板"}}, "story: 文本键或 null"),
    ],
)
def test_bad_tables_fail_the_build(tmp_path, speakers, defaults, overrides, message):
    root = _write(tmp_path, speakers, defaults, overrides)
    with pytest.raises(ValueError, match=message):
        build_stage(root)
