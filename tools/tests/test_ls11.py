"""需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-X-CONTENT
REQ-M01-IDENTITY / ACC-M01-IDENTITY：人工构造 LS 容器与独立位串。
"""

import struct

import pytest

from tools.content.ls11 import FormatError, decode


def archive(payload: bytes, size: int, magic: bytes = b"LS11") -> bytes:
    header = magic + bytes(12) + bytes(range(256))
    return header + struct.pack(">III", len(payload), size, 0x120) + bytes(4) + payload


@pytest.mark.parametrize("magic", [b"LS10", b"LS11"])
def test_stored_member(magic: bytes) -> None:
    source = archive(b"abc", 3, magic)
    member = decode(source)[0]
    assert member.data == b"abc"
    assert (member.index, member.offset, member.packed_size, member.unpacked_size) == (
        0,
        0x120,
        3,
        3,
    )
    assert source[:4] == magic


def test_dictionary_literal_and_overlap() -> None:
    # 独立手算：code 0 = 00；code 257 = 11111110 00000011；长度码0 = 00。
    # 字典0改为A，先输出A，再从距离1复制3字节，允许重叠。
    source = bytearray(archive(bytes.fromhex("3f80c0"), 4))
    source[0x10] = ord("A")
    assert decode(bytes(source))[0].data == b"AAAA"


def test_empty_directory() -> None:
    assert decode(b"LS11" + bytes(0x110)) == []


@pytest.mark.parametrize("source", [b"", b"LS11", b"NOPE" + bytes(0x110)])
def test_bad_header(source: bytes) -> None:
    with pytest.raises(FormatError):
        decode(source)


@pytest.mark.parametrize("offset", [0, 0x110, 0x11F, 0x121])
def test_payload_outside_valid_region(offset: int) -> None:
    source = bytearray(archive(b"a", 1))
    struct.pack_into(">I", source, 0x118, offset)
    with pytest.raises(FormatError):
        decode(bytes(source))


def test_output_budget() -> None:
    with pytest.raises(FormatError):
        decode(archive(b"abc", 3), max_output_bytes=2)


def test_truncated_code() -> None:
    with pytest.raises(FormatError):
        decode(archive(b"\xff", 9))


def test_invalid_backward_reference() -> None:
    # code257在尚无输出时引用距离1。
    with pytest.raises(FormatError):
        decode(archive(bytes.fromhex("fe0300"), 4))


def test_copy_exceeds_declared_size() -> None:
    with pytest.raises(FormatError):
        decode(archive(bytes.fromhex("3f80c0"), 2))


def test_missing_directory_terminator() -> None:
    with pytest.raises(FormatError):
        decode(archive(b"abc", 3)[:0x11C])
