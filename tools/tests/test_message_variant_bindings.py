"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
设施、船队与海上/世界提示按原版消息号绑定：界面键的第一个参数是中文 MESSAGE.DAT 记录号
（0–1021，与英文版 MESSAGE.DAT 编号一致），variants 把它映射到原文 text_id。

本测试扫描各流程实际传入的消息号，断言都有绑定、绑定目标都是 MESSAGE.DAT 原文，
且简繁映射一致。中文原版不显示的英文版 MESSAGE2 提示不在流程里调用：
- 造船厂修理完成（英文 1047）：中文 MAIN.EXE 0x3122B 刷新后 0x31230 直接回选船；
- 食水耗尽（英文 MESSAGE2 146..148）：中文日结链 1FEA:9716 只显示 473/474/442/577。

原版几条消息接在同一个框里显示时，variants 指向拼接模板（ui:world.join2/join4），
片段本身由 ui:world.fragment 绑定原文；未绑定原文的数量提示经 other 回落到现代句。
"""

import json
import os
import re
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
FLOWS = ROOT / "core/flows"

# 键 → [(文件通配, 调用名正则)]：按括号配对取调用的第一个参数，再抽其中的数字。
CALLS: dict[str, list[tuple[str, str]]] = {
    "ui:shipyard.message": [
        ("economy/shipyard/*.gd", r"(?<![\w.])(?:ShipyardUi\.)?message\("),
        ("economy/economy_commands.gd", r"ShipyardUi\.message\("),
    ],
    "ui:shipyard.confirm": [
        ("economy/shipyard/*.gd", r"(?<![\w.])(?:ShipyardUi\.)?confirm\(")
    ],
    "ui:pub.message": [("economy/pub/*.gd", r"PubUi\.message\(")],
    "ui:pub.confirm": [("economy/pub/*.gd", r"PubUi\.confirm\(")],
    "ui:harbor.message": [
        ("economy/harbor_*.gd", r"dialog\.show\("),
        ("economy/supply_port_rename_flow.gd", r"dialog\.show\("),
    ],
    "ui:harbor.confirm": [("economy/harbor_*.gd", r"dialog\.confirm\(")],
    "ui:fleet.payroll": [
        ("fleet/fleet_service.gd", r"TextRef\.ui\(\"fleet\.payroll\",\s*\[")
    ],
    "ui:world.message": [("world/*.gd", r"dialog\.show\(")],
    "ui:world.confirm": [("world/*.gd", r"dialog\.confirm\(")],
    "ui:world.number": [("world/*.gd", r"dialog\.number\(")],
}
# 消息号经变量或规则返回值传入的，按源码行显式列出。
EXTRA: dict[str, set[int]] = {
    # bank_rules.gd offer/commit 的 messages 列表（含 109、112 追加）。
    "ui:bank.message": set(range(100, 121)) | {149},
    # meet_flow.gd:115 显示 WageRules.precheck 的失败码（wage_rules.gd:30-34）。
    "ui:pub.message": {49, 140, 141},
    # harbor_moor_flow.gd:57-67 的 message 变量（0x117/0x120/0x11b/0x11d）与 :100 完成句。
    "ui:harbor.message": {0x117, 0x120, 0x11B, 0x11D, 0x11A, 0x11E, 0x11F},
    # harbor_moor_flow.gd:86-89 的确认（0x119 解雇水手 / 0xc9 这条船行吗）。
    "ui:harbor.confirm": {0x119, 0xC9},
    # supply_rules.gd end_message：577 无活动船、442 有船无人。
    "ui:fleet.crew_empty": {442, 577},
    # collector_flow.gd 报酬 486+difficulty/25；sea_landing_flow.gd 441；notable_facility_flow.gd 933。
    "ui:world.message": set(range(486, 491)) | {441, 933},
    # world_weather_flow.gd：预警 336+4k+2+alt（k=1..3）、开始 350+2k、结束 360/362/364（expire）。
    "ui:world.weather_warning": set(range(340, 352)),
    "ui:world.weather_begin": {352, 354, 356},
    "ui:world.weather_end": {360, 362, 364},
    "ui:world.storm_lost": {358},
    "ui:world.storm_rescued": {809},
    "ui:world.ship_missing": {336},
    # sea_event_flow.gd：510+2*kind+part（kind 0..9）。
    "ui:world.sea_event": set(range(510, 530)),
    "ui:world.rats": {473},
    "ui:world.scurvy": {474},
    # world_text.gd：宝图 783/纬度 126,127/经度 128,129/784，村落登陆 439+440。
    "ui:world.fragment": {126, 127, 128, 129, 439, 440, 783, 784},
}
# 某些键里不是消息号的数字：486 + div_trunc(difficulty, 25) 的 25；
# world_cargo_flow.gd 的数量提示 0xd4 没有中文原文，经 other 回落到现代句。
IGNORED: dict[str, set[int]] = {"ui:world.message": {25}, "ui:world.number": {0xD4}}
TEMPLATE = re.compile(r"ui:world\.(?:join[24]|number\.prompt)")
NUMBER = re.compile(r"\b0x[0-9a-fA-F]+\b|\b\d+\b")
# 0 表示“无消息”，不是消息号。
NOT_CODES = {0}
COMPARISON = re.compile(r"(?:[<>]=?|[!=]=)\s*\d+")


def _first_argument(text: str, start: int) -> str:
    depth, cursor = 0, start
    while cursor < len(text):
        char = text[cursor]
        if char in "([{":
            depth += 1
        elif char in ")]}":
            if depth == 0:
                break
            depth -= 1
        elif char == "," and depth == 0:
            break
        cursor += 1
    return text[start:cursor]


def _variants(locale: str) -> dict[str, dict]:
    path = ROOT / f"content/text/ui/{locale}.json"
    entries = json.loads(path.read_text(encoding="utf-8"))["entries"]
    return {key: entries[key]["variants"] for key in sorted(set(CALLS) | set(EXTRA))}


def _used(key: str) -> set[int]:
    codes: set[int] = set(EXTRA.get(key, set()))
    for pattern, call in CALLS.get(key, []):
        for path in sorted(FLOWS.glob(pattern)):
            text = path.read_text(encoding="utf-8")
            for match in re.finditer(call, text):
                argument = _first_argument(text, match.end())
                if argument.strip().startswith("ctx"):
                    argument = _first_argument(text, match.end() + len(argument) + 1)
                expression = COMPARISON.sub("", argument)
                codes.update(int(x, 0) for x in NUMBER.findall(expression))
    return codes - NOT_CODES - IGNORED.get(key, set())


@pytest.mark.parametrize("key", sorted(set(CALLS) | set(EXTRA)))
def test_every_code_used_by_flows_is_bound(key):
    bound = {int(code) for code in _variants("zh_hans")[key] if code != "other"}
    used = _used(key)
    assert used, key
    assert used <= bound, sorted(used - bound)


@pytest.mark.parametrize("key", sorted(set(CALLS) | set(EXTRA)))
def test_bindings_point_to_message_dat_and_match_traditional(key):
    hans, hant = _variants("zh_hans")[key], _variants("zh_hant")[key]
    assert hans == hant
    for code, text_id in hans.items():
        if TEMPLATE.fullmatch(text_id):
            continue
        assert 0 <= int(code) <= 1021, code
        assert re.fullmatch(r"dos-zh:MESSAGE\.DAT:byte:[0-9A-F]{8}", text_id), code


def test_bound_texts_exist_in_built_data():
    configured = os.environ.get("NEWKOUKAI2_DATA", "")
    if not configured:
        pytest.skip("未配置 NEWKOUKAI2_DATA；构建产物不入库")
    entries = json.loads(
        (Path(configured) / "text/zh_hans.json").read_text(encoding="utf-8")
    )["entries"]
    for key, table in _variants("zh_hans").items():
        for code, text_id in table.items():
            if not TEMPLATE.fullmatch(text_id):
                assert text_id in entries, (key, code, text_id)
