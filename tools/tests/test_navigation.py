"""需求：REQ-M05-NAV   验收：ACC-M05-NAV
中文航速表的版本/消费指令与两套读取域；合成输入不含原件。
"""

import pytest
from tools.content import navigation


## ACC-M05-NAV-C07
def test_reject_wrong_source_before_read():
    with pytest.raises(ValueError, match="版本"):
        navigation.navigation(bytes(0x40000))


## ACC-M05-NAV-C02
def test_separate_table_and_panel_domains(monkeypatch):
    data = bytearray(0x40000)
    data[0x1FF2B:0x1FF2E] = bytes.fromhex("05d806")
    data[0x3DA28:0x3DA81] = bytes(range(89))
    monkeypatch.setattr(navigation, "sha", lambda _: navigation.MAIN_SHA)
    actual = navigation.navigation(bytes(data))
    assert actual["wind_table"] == list(range(64))
    assert actual["panel_wind_read_domain"] == list(range(89))
    data[0x1FF2B] = 0
    with pytest.raises(ValueError, match="指令"):
        navigation.navigation(bytes(data))
