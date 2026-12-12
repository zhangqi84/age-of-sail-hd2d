"""需求：RC-128   验收：无（RC-128 回想重看说话人推导，没有验收编号）
回想重看的说话人（tools/story/build_replay_speakers.py）：按事件脚本的窗口栈与 CC 头像推出每句台词的说话人。
配置 NEWKOUKAI2_DATA 时另核对：入库的演出描述与事件脚本推出的结果一致。
"""

import os
from pathlib import Path

import pytest

from tools.story import build_replay_speakers as speakers


def _node(command: str, args: dict, successor: str | None) -> dict:
    return {
        "op": "native",
        "command": command,
        "args": args,
        "successors": [successor] if successor else [],
    }


def _script(steps: list[tuple[str, dict]]) -> dict:
    nodes = {}
    for index, (command, args) in enumerate(steps):
        following = f"n{index + 1}" if index + 1 < len(steps) else None
        nodes[f"n{index}"] = _node(command, args, following)
    return {"entries": [{"id": "e", "start": "n0"}], "nodes": nodes}


def test_portrait_follows_current_window_and_clears_on_close():
    script = _script(
        [
            ("c0", {"presentation": 1}),
            ("cc", {"value": 19}),
            ("c8", {"text_id": "t1"}),
            ("c0", {"presentation": 2}),
            ("cc", {"value": 0}),
            ("c8", {"text_id": "t2"}),
            ("c5", {"presentation": 1}),
            ("c8", {"text_id": "t3"}),
            ("c3", {}),
            ("c8", {"text_id": "t4"}),
            ("c4", {}),
            ("c0", {"presentation": 0}),
            ("c8", {"text_id": "t5"}),
            ("c0", {"presentation": 1}),
            ("c8", {"text_id": "t6"}),
        ]
    )
    found = speakers.speakers_for(script, "e")
    assert found["t1"] == {"face": 19, "window": 1}
    assert found["t2"] == {"face": 0, "window": 2}
    assert found["t3"] == {"face": 19, "window": 1}, "C5 切回窗口 1，头像还在"
    assert found["t4"] == {"face": 19, "window": 1}, "弹出窗口 2 后当前回到窗口 1"
    assert "t5" not in found, "窗口 0 是旁白框"
    assert "t6" not in found, "C4 全部关闭后重开窗口，头像已清"


def test_variable_portrait_is_unknown():
    script = _script(
        [
            ("c0", {"presentation": 1}),
            ("cc", {"value": 19}),
            ("cd", {"value": {"kind": "variable", "name": "v0"}}),
            ("c8", {"text_id": "t1"}),
        ]
    )
    assert "t1" not in speakers.speakers_for(script, "e")


def test_descriptions_match_event_scripts():
    configured = os.environ.get("NEWKOUKAI2_DATA", "")
    if not configured:
        pytest.skip("未配置 NEWKOUKAI2_DATA；构建产物不入库")
    assert speakers.build(Path(configured), check=True) == 0
