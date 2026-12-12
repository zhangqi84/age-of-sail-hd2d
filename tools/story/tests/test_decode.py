"""手写合成字节夹具，独立断言结构和分支目标。"""

import pytest

from tools.story.decode import decode_instruction, decode_script, reachable


@pytest.mark.parametrize(
    "raw,kind,size,successors",
    [
        ("0c021234", "assignment", 4, [4]),
        ("8e01320008", "condition", 5, [5, 8]),
        ("4c0302", "arithmetic", 3, [3]),
        ("fe0009", "jump", 3, [9]),
        ("dc0303022c", "special", 5, [5]),
        ("f2", "stop_event", 1, []),
        ("f400", "special", 2, []),
    ],
)
def test_instruction(raw, kind, size, successors):
    node = decode_instruction(bytes.fromhex(raw), 0, 100)
    assert (node["kind"], node["size"], node["successors"]) == (kind, size, successors)
    assert node["source_offset"] == 100
    assert node["raw_hex"] == raw


@pytest.mark.parametrize("raw", ["0c02", "c1", "02abcd", "ac00ff"])
def test_reject_invalid_or_truncated(raw):
    with pytest.raises(ValueError):
        decode_instruction(bytes.fromhex(raw), 0, 0)


def test_directory_and_reachability():
    # 头16字节、章目录8字节、节目录4字节、入口及哨兵8字节。
    source = (
        b"SNDT"
        + bytes(12)
        + bytes.fromhex("00000018ffffffff0004ffffa3060008ff0000000c010007f2")
    )
    result = decode_script(source, "SNR42.DAT")
    assert result["chapters"] == 1
    section = result["sections"][0]
    assert section["source_offset"] == 28
    assert section["entries"][0]["target"] == 36
    assert [x["source_offset"] for x in section["nodes"]] == [36, 40]
    assert reachable(section["nodes"], [8]) == {8, 12}


def test_invalid_branch_does_not_silently_disappear():
    with pytest.raises(ValueError, match="后继"):
        reachable([{"section_offset": 0, "successors": [8]}], [0])
