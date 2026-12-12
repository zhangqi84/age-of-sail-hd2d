"""需求：REQ-M02-GLYPH   验收：ACC-M02-GLYPH
字库块边界和原版越界字码的人工算例。
"""

from tools.content.font import glyph_address, glyph_pixels


def test_glyph_address_and_original_anomalies():
    assert glyph_address(0x8130) == ("1.PAT", 1, 0)
    assert glyph_address(0x8148) == ("1.PAT", 18, 476)
    assert glyph_address(0x8149) == ("1.PAT", 19, 512)
    assert glyph_address(0xD8C3)[1] == 7650
    assert glyph_address(0xD8C6) is None
    assert glyph_address(0x815B) == ("1.PAT", 8744, 0x3CB6C)
    assert glyph_address(0x91AB) == ("1.PAT", 48636, 0x151BDC)


def test_glyph_bit_order():
    pixels = glyph_pixels(bytes.fromhex("8001") + bytes(26))
    assert pixels[:16] == bytes([1] + [0] * 14 + [1])
    assert pixels[16:] == bytes(16 * 13)
