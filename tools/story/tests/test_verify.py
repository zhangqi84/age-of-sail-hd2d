"""文本目录与研究对照的失败用例，不能用统计数量代替逐项比较。"""

import pytest

from tools.story.verify import compare_records, text_ids


def test_mes_offsets_become_stable_ids():
    data = bytes.fromhex("000000080000000a") + b"a\0b\0"
    assert text_ids(data, "SNR42.MES") == [
        "dos-zh:SNR42.MES:byte:00000008",
        "dos-zh:SNR42.MES:byte:0000000A",
    ]


@pytest.mark.parametrize(
    "data", [b"", bytes.fromhex("00000005"), bytes.fromhex("000000080000ffff6162")]
)
def test_bad_mes_directory_fails(data):
    with pytest.raises(ValueError):
        text_ids(data, "SNR42.MES")


def test_equal_counts_but_wrong_content_is_detected():
    actual = [{"id": "a", "value": 1}, {"id": "b", "value": 2}]
    expected = [{"id": "a", "value": 8}, {"id": "c", "value": 2}]
    errors = compare_records(actual, expected, "id", ["value"])
    assert {x["id"] for x in errors} == {"a", "b", "c"}


def test_duplicate_identity_is_not_hidden_by_dictionary():
    with pytest.raises(ValueError, match="重复"):
        compare_records([{"id": "a"}, {"id": "a"}], [], "id", [])
