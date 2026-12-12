"""验收：无（HD-2D 界面字库：思源黑体子集的来源、改名与覆盖自检）"""

import hashlib
import json
from pathlib import Path

import pytest

from tools.text import build_hd_fonts

ROOT = Path(__file__).resolve().parents[2]
FONTS = ROOT / "content/fonts/hd_sans"


def _record() -> dict:
    return json.loads((FONTS / "source.json").read_text(encoding="utf-8"))


def test_files_match_recorded_sha256_and_archives_are_listed():
    record = _record()
    assert {row["name"] for row in record["archives"]} == {
        "09_SourceHanSansSC.zip",
        "10_SourceHanSansTC.zip",
    }
    otf = [row for row in record["files"] if row["file"].endswith(".otf")]
    assert len(otf) == 4
    for row in record["files"]:
        data = (FONTS / row["file"]).read_bytes()
        if data.startswith(b"version https://git-lfs"):
            pytest.skip("LFS 未拉取")
        assert hashlib.sha256(data).hexdigest() == row["sha256"], row["file"]


def test_charset_covers_repository_text():
    covered = build_hd_fonts.read_charset(FONTS / "charset.txt")
    assert build_hd_fonts.collect([]) <= covered
    charset = (FONTS / "charset.txt").read_text(encoding="utf-8")
    assert (
        hashlib.sha256(charset.encode()).hexdigest() == _record()["charset"]["sha256"]
    )


def test_subset_is_renamed_away_from_reserved_font_name():
    ttlib = pytest.importorskip("fontTools.ttLib")
    for row in _record()["files"]:
        if not row["file"].endswith(".otf"):
            continue
        path = FONTS / row["file"]
        if path.read_bytes().startswith(b"version https://git-lfs"):
            pytest.skip("LFS 未拉取")
        names = ttlib.TTFont(path)["name"]
        for name_id in (1, 4, 6, 16):
            value = names.getDebugName(name_id) or ""
            assert "Source" not in value, (row["file"], name_id, value)
            assert value.startswith("NK2"), (row["file"], name_id, value)
        assert "Adobe" in (names.getDebugName(0) or ""), "版权记录原样保留"


def test_license_is_upstream_ofl():
    text = (FONTS / "ofl.txt").read_text(encoding="utf-8")
    assert "Reserved Font\nName 'Source'" in text
    assert "SIL OPEN FONT LICENSE Version 1.1" in text


def test_charset_has_common_han_base():
    """玩家输入的名字不限于游戏文本里出现过的字：GB2312 汉字与 Big5 常用字全部收录。"""
    han = build_hd_fonts.common_han()
    assert len(han) == 8836
    assert {ord("框"), ord("氏"), ord("劉"), ord("鄭")} <= han
    assert han <= build_hd_fonts.read_charset(FONTS / "charset.txt")


def test_original_period_u2024_has_shifted_glyph():
    """TEXT-16：U+2024 在四个字库里都有字形，为 U+2027 下移 PERIOD_SHIFT 的复制，左右位置与字宽不变。"""
    ttlib = pytest.importorskip("fontTools.ttLib")
    bounds_pen = pytest.importorskip("fontTools.pens.boundsPen")
    assert build_hd_fonts.PERIOD in build_hd_fonts.read_charset(FONTS / "charset.txt")
    for row in _record()["files"]:
        if not row["file"].endswith(".otf"):
            continue
        path = FONTS / row["file"]
        if path.read_bytes().startswith(b"version https://git-lfs"):
            pytest.skip("LFS 未拉取")
        font = ttlib.TTFont(path)
        cmap = font.getBestCmap()
        glyphs = font.getGlyphSet()
        boxes = []
        for code in (build_hd_fonts.PERIOD, build_hd_fonts.PERIOD_SOURCE):
            pen = bounds_pen.BoundsPen(glyphs)
            glyphs[cmap[code]].draw(pen)
            boxes.append(pen.bounds)
        period, source = boxes
        shift = build_hd_fonts.PERIOD_SHIFT
        assert period == (source[0], source[1] - shift, source[2], source[3] - shift), (
            row["file"]
        )
        hmtx = font["hmtx"]
        assert (
            hmtx[cmap[build_hd_fonts.PERIOD]]
            == hmtx[cmap[build_hd_fonts.PERIOD_SOURCE]]
        )


def test_serif_family_is_recorded_and_renamed():
    """羊皮纸卡片的思源宋体子集（用户 2026-11-03）：来源、改名、字表与黑体同一流程。"""
    from fontTools.ttLib import TTFont

    serif = ROOT / "content/fonts/hd_serif"
    record = json.loads((serif / "source.json").read_text(encoding="utf-8"))
    assert record["upstream"] == "adobe-fonts/source-han-serif"
    assert {row["name"] for row in record["archives"]} == {
        "09_SourceHanSerifSC.zip",
        "10_SourceHanSerifTC.zip",
    }
    assert build_hd_fonts.collect([]) <= build_hd_fonts.read_charset(
        serif / "charset.txt"
    )
    for row in record["files"]:
        if not row["file"].endswith(".otf"):
            continue
        path = serif / row["file"]
        if path.read_bytes().startswith(b"version https://git-lfs"):
            pytest.skip("LFS 未拉取")
        font = TTFont(path)
        family = font["name"].getDebugName(16) or font["name"].getDebugName(1)
        assert family.startswith("NK2 Han Serif"), family
        assert "Source" not in (font["name"].getDebugName(6) or "")
