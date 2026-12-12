"""读取 OpenType/TrueType 字体 cmap 表，得到字库实际覆盖的码位。

只解析 Unicode 子表的 format 4 与 format 12，足以覆盖运行时字库；
不引入 fontTools 依赖。映射到 0 号字形（.notdef）的码位不算覆盖。
"""

import json
import struct
from pathlib import Path

# 优先级：完整 Unicode（format 12）优先于 BMP（format 4）。
_PREFERRED = ((3, 10), (0, 6), (0, 4), (3, 1), (0, 3), (0, 1), (0, 0))


def _format4(data: bytes, at: int) -> set[int]:
    seg_count = struct.unpack_from(">H", data, at + 6)[0] // 2
    ends = at + 14
    starts = ends + seg_count * 2 + 2
    deltas = starts + seg_count * 2
    ranges = deltas + seg_count * 2
    covered = set()
    for index in range(seg_count):
        end = struct.unpack_from(">H", data, ends + index * 2)[0]
        start = struct.unpack_from(">H", data, starts + index * 2)[0]
        delta = struct.unpack_from(">h", data, deltas + index * 2)[0]
        offset_at = ranges + index * 2
        range_offset = struct.unpack_from(">H", data, offset_at)[0]
        for code in range(start, end + 1):
            if code == 0xFFFF:
                continue
            if range_offset == 0:
                glyph = (code + delta) & 0xFFFF
            else:
                glyph_at = offset_at + range_offset + (code - start) * 2
                glyph = struct.unpack_from(">H", data, glyph_at)[0]
                if glyph:
                    glyph = (glyph + delta) & 0xFFFF
            if glyph:
                covered.add(code)
    return covered


def _format12(data: bytes, at: int) -> set[int]:
    groups = struct.unpack_from(">I", data, at + 12)[0]
    covered = set()
    for index in range(groups):
        start, end, glyph = struct.unpack_from(">III", data, at + 16 + index * 12)
        first = start if glyph else start + 1
        covered.update(range(first, end + 1))
    return covered


def codepoints(data: bytes) -> set[int]:
    """返回字体覆盖的 Unicode 码位；不是 sfnt 或缺 cmap 时报错。"""
    if data[:4] not in (b"OTTO", b"\0\1\0\0", b"true"):
        raise ValueError("不是 OpenType/TrueType 字体")
    tables = struct.unpack_from(">H", data, 4)[0]
    cmap = None
    for index in range(tables):
        tag, _, offset, _ = struct.unpack_from(">4sIII", data, 12 + index * 16)
        if tag == b"cmap":
            cmap = offset
    if cmap is None:
        raise ValueError("字体缺少 cmap 表")
    subtables = {}
    for index in range(struct.unpack_from(">H", data, cmap + 2)[0]):
        platform, encoding, offset = struct.unpack_from(
            ">HHI", data, cmap + 4 + index * 8
        )
        subtables.setdefault((platform, encoding), cmap + offset)
    for key in _PREFERRED:
        if key in subtables:
            at = subtables[key]
            kind = struct.unpack_from(">H", data, at)[0]
            if kind == 12:
                return _format12(data, at)
            if kind == 4:
                return _format4(data, at)
    raise ValueError("字体没有可解析的 Unicode cmap 子表")


def runtime_fonts(repo: Path) -> dict[str, Path]:
    """按 content/fonts/font_config.json（FontResolver 同源）解析各语言字库路径。"""
    config = json.loads(
        (repo / "content/fonts/font_config.json").read_text(encoding="utf-8")
    )
    result = {}
    for locale, path in config.items():
        if not isinstance(path, str):
            # “hd” 段是 HD-2D 界面字库（思源黑体子集），由 tools/tests/test_hd_fonts.py 单独核对。
            continue
        if not path.startswith("res://"):
            raise ValueError(f"字库路径不是 res://：{locale}")
        result[locale] = repo / path.removeprefix("res://")
    return result


def hd_fonts(repo: Path) -> dict[str, Path]:
    """HD-2D 界面字库（font_config.json 的 “hd” 段，取 medium 字重）：发布包的界面字库，文本机检以它为准。"""
    config = json.loads(
        (repo / "content/fonts/font_config.json").read_text(encoding="utf-8")
    )
    result = {}
    for locale, weights in config["hd"].items():
        path = weights["medium"]
        if not path.startswith("res://"):
            raise ValueError(f"字库路径不是 res://：hd.{locale}")
        result[locale] = repo / path.removeprefix("res://")
    return result
