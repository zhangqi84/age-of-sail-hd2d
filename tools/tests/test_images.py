"""需求：REQ-M01-IMAGE   验收：ACC-M01-IMAGE、ACC-X-CONTENT
人工输入覆盖字编码、遮罩和双份 PNG；不使用原版文件。
"""

import json
import struct
from pathlib import Path
import pytest
from PIL import Image
from tools.content.images import decode_words, decode_character
from tools.content.image_output import write_image


def test_controlled_fixture(tmp_path):
    case = json.loads(
        (Path(__file__).parent / "fixtures/images/four-colors.json").read_text(
            encoding="utf-8"
        )
    )
    entry = write_image(
        tmp_path,
        "images",
        "fixture:four",
        *case["size"],
        bytes(case["indices"]),
        case["palette"],
        "fixture",
        bytes(case["alpha"]),
    )
    assert list(Image.open(tmp_path / "data" / entry["file"]).getdata()) == [
        tuple(x) for x in case["rgba"]
    ]
    indexed = Image.open(tmp_path / "data" / entry["indexed_file"])
    assert indexed.mode == "P"
    assert list(indexed.getdata()) == [0, 4, 2, 3]


def test_word_codecs_and_backreferences():
    # 四个像素分别为1、2、4、0；四面字0124，行复制保持同值。
    raw = struct.pack("<HH", 4, 2) + bytes.fromhex("01 24 c0")
    assert decode_words(raw, False) == (4, 2, bytes([0, 1, 2, 4] * 2))
    raw = struct.pack("<HH8H", 4, 1, *([0x124] * 8)) + bytes([0x40])
    assert decode_words(raw, True)[2] == bytes([0, 1, 2, 4])
    with pytest.raises(ValueError, match="回引用"):
        decode_words(struct.pack("<HH", 4, 1) + bytes([0x80]), False)
    with pytest.raises(ValueError):
        decode_words(struct.pack("<HH", 4, 1) + bytes([0x10, 0]), False)


def test_character_quadrants_and_mask():
    # 四象限依次黑、8、4、2；左上第1点透明。
    chunks = []
    for p in (-1, 0, 1, 2):
        color = bytearray(128)
        if p >= 0:
            color[p * 32 : (p + 1) * 32] = bytes([255]) * 32
        chunks.append(bytes(color) + bytes([128 if p == -1 else 0]) + bytes(31))
    pixels, alpha = decode_character(b"".join(chunks))
    assert [pixels[i] for i in (0, 16, 512, 528)] == [0, 8, 4, 2]
    assert alpha[0] == 0 and alpha[1:] == bytes([255]) * 1023


def test_portrait_replace_then_or_preserves_fixed_span():
    from tools.content.portrait import compose

    recipe = {
        "bank_range": [0, 0],
        "tail_start": 0,
        "output_bytes": 4,
        "layout": [
            {
                "base": 0,
                "count": 2,
                "stride": 2,
                "dest": 0,
                "shift": 0,
                "mask": 1,
                "op": "replace",
            },
            {
                "base": 4,
                "count": 1,
                "stride": 2,
                "dest": 2,
                "shift": 1,
                "mask": 0,
                "op": "replace",
            },
            {
                "base": 6,
                "count": 1,
                "stride": 2,
                "dest": 1,
                "shift": 2,
                "mask": 0,
                "op": "OR",
            },
        ],
    }
    assert compose(bytes([0, 0, 1, 2, 4, 8, 16, 32]), 0, 1, recipe) == bytes(
        [1, 18, 36, 8]
    )
