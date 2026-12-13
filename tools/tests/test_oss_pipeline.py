"""开源分支治理、拆包、拉取校验与红线审计的单元测试。"""

import hashlib
import json
import zipfile

import pytest

from tools import fetch_assets
from tools.oss import audit, policy


def test_policy_classifies_forbidden_and_release_assets():
    banned_cd = "content/music/remaster/" + "orig_empty_" + "eyes.ogg"
    assert policy.is_forbidden_path(banned_cd)
    assert policy.is_forbidden_path("content/music/remaster/track_00.ogg")
    assert policy.is_forbidden_path("content/music/remaster/story_joao_opening.ogg")
    assert policy.is_forbidden_path("content/art/shared/title/opening_music.ogg")
    assert policy.is_forbidden_path("content/audio/sfx/sfx_4.ogg")
    assert policy.is_forbidden_path("art_source/ui/foo.png")
    assert policy.is_forbidden_path("prototypes/hd2d_spike/lisbon.gd")
    assert policy.is_forbidden_path("AGENTS.md")
    assert not policy.is_forbidden_path("content/music/remaster/orig_city_china.ogg")
    assert not policy.is_forbidden_path("content/art/shared/title/opening.ogv")

    assert (
        policy.classify_release_asset("content/art/hd2d/sea/chunks/c_0_0")
        == "assets-hd2d"
    )
    assert (
        policy.classify_release_asset("content/art/hd2d/city/lisbon/model/a.glb")
        == "assets-hd2d"
    )
    assert (
        policy.classify_release_asset("content/art/shared/title/opening.ogv")
        == "assets-shared"
    )
    assert (
        policy.classify_release_asset("content/fonts/hd_sans/NK2HanSansSC-Medium.otf")
        == "assets-shared"
    )
    assert (
        policy.classify_release_asset("content/music/remaster/orig_city_china.ogg")
        == "assets-shared"
    )
    assert policy.classify_release_asset("content/music/remaster/index.json") is None
    assert policy.classify_release_asset("content/art/export_manifest.json") is None


def test_fetch_assets_local_roundtrip_and_tamper_detection(tmp_path):
    release_dir = tmp_path / "releases"
    release_dir.mkdir()
    zip_path = release_dir / "assets-shared.zip"
    with zipfile.ZipFile(zip_path, "w") as zf:
        zf.writestr("content/music/remaster/orig_test.ogg", b"OggS-dummy")
    digest = hashlib.sha256(zip_path.read_bytes()).hexdigest()

    project = tmp_path / "proj"
    (project / "content").mkdir(parents=True)
    manifest = {
        "schema": "age-of-sail-hd2d-assets/v1",
        "repo": "example/age-of-sail-hd2d",
        "release_tag": "v0.9.0-oss",
        "packs": [
            {
                "name": "assets-shared",
                "filename": "assets-shared.zip",
                "file_count": 1,
                "size": zip_path.stat().st_size,
                "sha256": digest,
                "url": "https://example.invalid/assets-shared.zip",
            }
        ],
    }
    (project / "content/assets-manifest.json").write_text(
        json.dumps(manifest), encoding="utf-8"
    )

    extracted = fetch_assets.fetch(project, local_dir=release_dir)
    assert extracted == {"assets-shared.zip": 1}
    assert (
        project / "content/music/remaster/orig_test.ogg"
    ).read_bytes() == b"OggS-dummy"

    # 篡改包内容必须触发 SHA256 校验失败
    zip_path.write_bytes(b"corrupted")
    with pytest.raises(ValueError, match="SHA256"):
        fetch_assets.fetch(project, local_dir=release_dir)


def test_safe_extract_blocks_path_traversal(tmp_path):
    bad_zip = tmp_path / "bad.zip"
    with zipfile.ZipFile(bad_zip, "w") as zf:
        zf.writestr("../escape.txt", b"boom")
    with pytest.raises(ValueError, match="非法压缩包路径"):
        fetch_assets.safe_extract(bad_zip, tmp_path / "dest")


def test_audit_catches_forbidden_files_and_personal_paths(tmp_path):
    banned_id = "ORIG:" + "empty_" + "eyes"
    banned_file = "orig_empty_" + "eyes.ogg"
    banned_path = "/Users/" + "zhangqi" + "/secret"
    (tmp_path / "content/music/remaster").mkdir(parents=True)
    (tmp_path / "content/music/remaster/index.json").write_text(
        json.dumps({"tracks": [{"id": banned_id, "file": banned_file}]}),
        encoding="utf-8",
    )
    (tmp_path / "content/music/remaster" / banned_file).write_bytes(b"x")
    (tmp_path / "README.md").write_text(f"path: {banned_path}\n", encoding="utf-8")

    errors = audit.audit(tmp_path, public_mode=False)
    assert any(banned_file in e for e in errors)
    assert any(banned_id in e for e in errors)
    assert any("/Users/" in e for e in errors)


def test_clean_room_specs_have_no_original_text():
    from pathlib import Path

    repo = Path(__file__).resolve().parents[2]
    specs_dir = repo / "tools/content/specs"
    required = {
        "dos_charset.json",
        "text_layout.json",
        "ending_sequences.json",
        "maps_palettes.json",
        "images_catalog.json",
        "music_id_map.json",
        "font_anomalies.json",
        "opl_lut.json",
        "original-sfx.json",
    }
    for name in required:
        assert (specs_dir / name).is_file(), f"缺少纯技术规格：{name}"

    charset = json.loads((specs_dir / "dos_charset.json").read_text(encoding="utf-8"))
    assert len(charset) >= 2300
    assert all(
        len(ch) == 1 or ch.startswith(("<", "⟦CODE:")) for ch in charset.values()
    )

    text_layout_raw = (specs_dir / "text_layout.json").read_text(encoding="utf-8")
    assert "verified_transcription_text" not in text_layout_raw
    text_layout = json.loads(text_layout_raw)
    assert len(text_layout["entries"]) >= 7300
    allowed_keys = {
        "text_id",
        "source",
        "offset",
        "length",
        "member",
        "record_index",
        "controls",
        "terminator",
        "line_break_count",
        "prefix",
        "suffix",
    }
    for row in text_layout["entries"]:
        assert "raw_hex" not in row
        assert set(row.keys()) <= allowed_keys


def test_decode_dos_raw_and_refresh_manifest(tmp_path):
    from tools.content.manifest import refresh_manifest
    from tools.content.text import _decode_dos_raw

    charset = {"8140": "大", "8141": "海"}
    raw = bytes.fromhex("8140814121")
    assert _decode_dos_raw(raw, [], charset) == "大海!"
    raw_ctrl = bytes.fromhex("81400a8141")
    ctrls = [
        {"entry_byte_offset": 2, "raw_hex": "0a", "kind": "byte", "display": "\\n"}
    ]
    assert _decode_dos_raw(raw_ctrl, ctrls, charset) == "大\n海"

    data_dir = tmp_path / "data"
    (data_dir / "sfx").mkdir(parents=True)
    (data_dir / "sfx/index.json").write_text('{"tracks": []}\n', encoding="utf-8")
    manifest = {
        "schema": "manifest",
        "schema_version": 1,
        "data_version": "m2-000000000000000000000000",
        "verified": True,
        "sources": {},
        "files": [],
        "exceptions": [],
        "limitations": [],
    }
    (data_dir / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    refreshed = refresh_manifest(tmp_path)
    assert refreshed is not None
    assert refreshed["files"] == 1
    updated = json.loads((data_dir / "manifest.json").read_text(encoding="utf-8"))
    assert [f["path"] for f in updated["files"]] == ["sfx/index.json"]
