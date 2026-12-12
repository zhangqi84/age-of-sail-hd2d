"""需求：REQ-M01-IMAGE   验收：ACC-M01-IMAGE、ACC-M05-CITY
#31：人工构造地图块；期望来自模板/修正位和碰撞合同。
"""

import struct

import pytest

from tools.content.maps import city_selection, decode_world, expand_world, foot_passable


## ACC-M05-CITY-C01、ACC-M05-CITY-C03
def test_city_selection_and_threshold_boundaries() -> None:
    assert city_selection(99, bytes([2] * 100)) == (99, 2)
    assert city_selection(100, b"") == (100, 3)
    assert city_selection(129, b"") == (100, 3)
    with pytest.raises(ValueError):
        city_selection(130, b"")
    assert foot_passable(33, 28, [0, 29, 34, 40])
    assert not foot_passable(34, 28, [0, 29, 34, 40])
    assert not foot_passable(0, 29, [0, 29, 34, 40])
    assert foot_passable(0, 34, [0, 29, 34, 40])
    assert not foot_passable(0, 40, [0, 29, 34, 40])


def test_world_template_and_msb_correction() -> None:
    # 两个块：左半陆地；全海模板第一格修正为19。
    raw = struct.pack("<HH", 0, 1) + bytes([0x80, 0x05, 0x80]) + bytes(17) + bytes([19])
    grid = decode_world(raw, 2, 1)
    assert grid[:24] == bytes([15] * 6 + [0] * 6 + [19] + [0] * 11)
    with pytest.raises(ValueError):
        decode_world(raw[:-1], 2, 1)
    with pytest.raises(ValueError):
        decode_world(b"\x05" + raw[1:], 2, 1)


def test_world_quadrants_and_fixed_restore() -> None:
    # bit3→左上陆地，后续固定块四格不受 coast 改写。
    quads = bytearray(1024)
    quads[19 * 4 : 20 * 4] = bytes([1, 64, 89, 112])
    coast = bytes([65] * 256 + [0] * 256)
    terrain = expand_world(bytes([8, 19]), 2, 1, bytes(quads), coast)
    assert terrain == bytes([81, 0, 1, 64, 0, 0, 89, 112])
