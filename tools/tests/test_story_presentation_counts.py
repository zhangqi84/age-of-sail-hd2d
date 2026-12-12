"""需求：REQ-M09-VM；验收：ACC-M09-VM。
用 tools/story/decode.py 对本机 DOS 中文版原 SNR 核对剧情演出指令次数与 CB 插图组合。
原件目录由环境变量 NEWKOUKAI2_DOS_ORIGINAL 注入，缺失时跳过；原件不入库。
"""

from collections import Counter
import os
from pathlib import Path

import pytest

from tools.story.decode import decode_script

# #203 实测：DOS 版与 Windows 版指令次数一致（CA 除外）。
EXPECTED = {
    "c0": 4307,
    "c3": 10,
    "c4": 142,
    "c5": 0,
    "c7": 4198,
    "cb": 39,
    "cc": 3455,
    "cd": 126,
}
# story-event-resource-findings.md：EVENT0..6 成员数。
EVENT_MEMBERS = [1, 5, 6, 5, 5, 6, 4]


def _scripts() -> dict[str, dict]:
    configured = os.environ.get("NEWKOUKAI2_DOS_ORIGINAL", "")
    if not configured:
        pytest.skip("未配置 NEWKOUKAI2_DOS_ORIGINAL；本机原件缺失不计为通过")
    root = Path(configured)
    result = {}
    for index in range(7):
        path = root / f"SNR{index}.DAT"
        if not path.is_file():
            pytest.skip(f"原件缺失：{path.name}")
        result[f"snr{index}"] = decode_script(path.read_bytes(), path.name)
    return result


def _nodes(scripts: dict[str, dict]):
    for name, script in scripts.items():
        for section in script["sections"]:
            for node in section["nodes"]:
                yield name, node


def test_presentation_opcode_counts_match_issue_203():
    counts = Counter(node["opcode"] for _name, node in _nodes(_scripts()))
    assert {code: counts[code] for code in EXPECTED} == EXPECTED


## ACC-M09-VM-C48
def test_cb_uses_25_event_member_pairs_at_fixed_origin():
    pairs = Counter()
    for name, node in _nodes(_scripts()):
        if node["opcode"] != "cb":
            continue
        raw = bytes.fromhex(node["raw_hex"])
        x = int.from_bytes(raw[1:3], "big")
        y = int.from_bytes(raw[3:5], "big")
        member = raw[5]
        assert (x, y) == (112, 24)
        # 个人脚本 SNRn 属主角 n-1，CB 文件号 = 主角 + 1 = n；SNR0 没有 CB。
        event = int(name.removeprefix("snr"))
        assert 1 <= event <= 6
        assert member < EVENT_MEMBERS[event]
        pairs[(event, member)] += 1
    assert sum(pairs.values()) == 39
    assert len(pairs) == 25
