"""验收：无（CI 确认字体与美术不是 LFS 指针）。"""

import hashlib
import json

from tools.ci.check_lfs_real import ART_ROOT, FONT_ROOTS, POINTER, check

FONT = b"real-font-bytes"


def make(root, font=FONT, png=b"\x89PNG real", hd_font=FONT, serif_font=FONT):
    for font_root, content in zip(FONT_ROOTS, (font, hd_font, serif_font), strict=True):
        fonts = root / font_root
        fonts.mkdir(parents=True)
        (fonts / "a.otf").write_bytes(content)
        (fonts / "source.json").write_text(
            json.dumps(
                {
                    "files": [
                        {"file": "a.otf", "sha256": hashlib.sha256(FONT).hexdigest()}
                    ]
                }
            ),
            encoding="utf-8",
        )
    import shutil
    from pathlib import Path

    shutil.copytree(
        Path(__file__).resolve().parents[2] / "content/music/remaster",
        root / "content/music/remaster",
    )
    art = root / ART_ROOT / "shared/ui"
    art.mkdir(parents=True)
    (art / "button.png").write_bytes(png)
    (art / "manifest.json").write_text("{}", encoding="utf-8")


def test_real_files_pass(tmp_path):
    make(tmp_path)
    assert check(tmp_path) == []


def test_font_pointer_fails(tmp_path):
    make(tmp_path, font=POINTER + b" spec/v1\noid sha256:x\nsize 1\n")
    assert any("字体仍是 LFS 指针" in error for error in check(tmp_path))


def test_hd_font_pointer_fails(tmp_path):
    make(tmp_path, hd_font=POINTER + b" spec/v1\noid sha256:x\nsize 1\n")
    errors = check(tmp_path)
    assert any("字体仍是 LFS 指针" in error and "hd_sans" in error for error in errors)


def test_font_sha_mismatch_fails(tmp_path):
    make(tmp_path, font=b"other")
    assert any("SHA256 不符" in error for error in check(tmp_path))


def test_art_pointer_fails(tmp_path):
    make(tmp_path, png=POINTER + b" spec/v1\n")
    assert any("美术仍是 LFS 指针" in error for error in check(tmp_path))


def test_missing_art_fails(tmp_path):
    make(tmp_path)
    (tmp_path / ART_ROOT / "shared/ui/button.png").unlink()
    assert any("没有 PNG" in error for error in check(tmp_path))


def test_music_pointer_and_sha_fail(tmp_path):
    make(tmp_path)
    music = tmp_path / "content/music/remaster/track_00.ogg"
    for payload in [POINTER + b" spec/v1", b"bad-ogg"]:
        music.write_bytes(payload)
        assert any("音乐" in error for error in check(tmp_path))


def test_unindexed_music_pointer_fails(tmp_path):
    make(tmp_path)
    (tmp_path / "content/music/remaster/extra.ogg").write_bytes(POINTER)
    assert any("音乐" in error for error in check(tmp_path))
