"""需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
设施输入版本锁及完整候选族验证，不需要原版文件。
"""

import pytest
from tools.content import facilities


## ACC-M06-SERVICE-C36
def test_wrong_main_rejected_before_interpreting_offsets():
    with pytest.raises(ValueError, match="版本"):
        facilities.drinks(bytes(0x40000))


## ACC-M06-SERVICE-C36
def test_approved_prices_pointer_ids_and_instruction_guard(monkeypatch):
    data = bytearray(0x40000)
    data[0x2B12D:0x2B131] = bytes.fromhex("8a87be07")
    data[0x3DB0E:0x3DB1C] = bytes(facilities.PRICES)
    data[0x3DAF2:0x3DAF4] = (0x184).to_bytes(2, "little")
    monkeypatch.setattr(facilities, "sha", lambda _: facilities.MAIN_SHA)
    rows = facilities.drinks(bytes(data))
    assert rows[0] == {
        "id": 0,
        "price": 3,
        "name_text_id": "dos-zh:MAIN.EXE:byte:0003D4D4",
    }
    assert [r["price"] for r in rows] == [3, 4, 5, 6, 3, 3, 2, 2, 1, 1, 3, 2, 3, 2]
    data[0x2B12D] = 0
    with pytest.raises(ValueError, match="指令"):
        facilities.drinks(bytes(data))


## ACC-M06-SERVICE-C36
def test_candidate_family_missing_or_wrong_width_rejected(monkeypatch):
    monkeypatch.setattr(facilities, "drinks", lambda _: [])
    monkeypatch.setattr(facilities, "guns", lambda _: [])
    with pytest.raises(ValueError, match="缺项"):
        facilities.catalog(b"", [])


@pytest.mark.parametrize(
    "key,offset", [("used", 0x479CE), ("shared", 0x479CE + 88), ("build", 0x485B8)]
)
## ACC-M06-SERVICE-C36
def test_candidate_rows_must_match_chinese_bytes(monkeypatch, key, offset):
    monkeypatch.setattr(facilities, "drinks", lambda _: [])
    monkeypatch.setattr(facilities, "guns", lambda _: [])
    data = bytearray(0x49000)
    rows = []
    for family, count, width, start in (
        ("stock-local-models", 11, 8, 0x479CE),
        ("stock-shared-models", 1, 18, 0x479CE + 88),
        ("build-yard-models", 11, 8, 0x485B8),
    ):
        for i in range(count):
            values = [(i + j) % 25 for j in range(width)]
            rows.append(
                {"id": f"MOD06:SHIPYARD:DOS-EN:{family}:{i:02d}", "values": values}
            )
            data[start + i * width : start + (i + 1) * width] = bytes(values)
    assert len(facilities.catalog(bytes(data), rows)[key]) > 0
    data[offset] ^= 1
    with pytest.raises(ValueError, match="中文版船厂候选字节不符：" + key):
        facilities.catalog(bytes(data), rows)
