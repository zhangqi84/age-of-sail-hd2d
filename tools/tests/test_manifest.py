"""需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-X-CONTENT
完整内容包的路径边界及跨平台源码指纹。
"""

import json
import re

import pytest
from tools.content.manifest import PAYLOAD_PATTERN, content_version
from tools.schema.generate import schemas


def test_payload_whitelist_matches_schema():
    pattern = schemas()["manifest"]["properties"]["files"]["items"]["properties"][
        "path"
    ]["pattern"]
    assert pattern == PAYLOAD_PATTERN
    for path in [
        "maps/city/000.json",
        "images/test.idx.png",
        "font/original/atlas.png",
        "music/track_00.ogg",
        "text/zh_hans.json",
        "initial_state.json",
    ]:
        assert re.fullmatch(pattern, path)
    for path in [
        "music/../secret.json",
        "C:/file.json",
        "/text/x.json",
        "text//x.json",
        "text/Bad.json",
        "text/x.exe",
    ]:
        assert not re.fullmatch(pattern, path)


def _payload(root):
    data = root / "data"
    (data / "tables").mkdir(parents=True)
    (data / "music").mkdir()
    (data / "tables/goods.json").write_bytes(b'{"goods": []}\n')
    (data / "music/index.json").write_bytes(b'{"compiler": "/machine/a"}\n')
    return data


def test_content_version_depends_only_on_outputs(tmp_path):
    """版本只由产物决定，导入器源码改写不影响（#176）。"""
    data = _payload(tmp_path)
    initial = {"meta": {"data_version": ""}, "x": 1}
    first = content_version(data, initial, {"a": "1"}, ["tables"])
    assert first == content_version(data, dict(initial), {"a": "1"}, ["tables"])
    (data / "music/index.json").write_bytes(b'{"compiler": "/machine/b"}\n')
    assert content_version(data, initial, {"a": "1"}, ["tables"]) == first
    (data / "tables/goods.json").write_bytes(b'{"goods": [1]}\n')
    assert content_version(data, initial, {"a": "1"}, ["tables"]) != first


def test_content_version_tracks_initial_state(tmp_path):
    data = _payload(tmp_path)
    base = content_version(data, {"meta": {"data_version": ""}, "x": 1}, {}, [])
    changed = content_version(data, {"meta": {"data_version": ""}, "x": 2}, {}, [])
    assert base != changed


def _music_payload(data, pcm="a" * 64):
    (data / "music/track_00.ogg").write_bytes(b"platform-a vorbis")
    (data / "music/index.json").write_text(
        json.dumps({"tracks": [{"file": "music/track_00.ogg", "pcm_sha256": pcm}]}),
        encoding="utf-8",
    )


def test_music_version_uses_pcm_but_manifest_keeps_encoded_sha(tmp_path):
    from tools.content.manifest import payload_files

    data = _payload(tmp_path)
    _music_payload(data)
    first = content_version(data, {}, {}, ["music"])
    first_files = payload_files(data)
    (data / "music/track_00.ogg").write_bytes(b"platform-b vorbis")
    assert content_version(data, {}, {}, ["music"]) == first
    assert payload_files(data) != first_files
    _music_payload(data, "b" * 64)
    assert content_version(data, {}, {}, ["music"]) != first


@pytest.mark.parametrize(
    "tracks",
    [
        [],
        [{"file": "music/track_00.ogg"}],
        [{"file": "music/track_00.ogg", "pcm_sha256": "bad"}],
        [{"file": "music/track_00.ogg", "pcm_sha256": "a" * 64}] * 2,
    ],
)
def test_music_version_rejects_missing_invalid_or_duplicate_pcm(tmp_path, tracks):
    data = _payload(tmp_path)
    _music_payload(data)
    (data / "music/index.json").write_text(
        json.dumps({"tracks": tracks}), encoding="utf-8"
    )
    with pytest.raises(ValueError, match="PCM"):
        content_version(data, {}, {}, ["music"])


def test_remaster_real_sha_changes_version_without_fm_pcm(tmp_path):
    from tools.content.manifest import payload_files

    data = _payload(tmp_path)
    (data / "music/remaster/licenses").mkdir(parents=True)
    (data / "music/remaster/track_00.ogg").write_bytes(b"real remaster")
    (data / "music/remaster/licenses/musescore_general_license.md").write_bytes(b"MIT")
    first = content_version(data, {}, {}, ["music"])
    assert any(
        row["path"].endswith("musescore_general_license.md")
        for row in payload_files(data)
    )
    (data / "music/remaster/track_00.ogg").write_bytes(b"different remaster")
    assert content_version(data, {}, {}, ["music"]) != first


def test_generated_godot_manifest_accepts_exact_license_payload():
    """解码实际运行时生成常量，再以同一manifest校验器验证路径边界。"""
    from pathlib import Path
    from jsonschema import Draft202012Validator

    runtime = (
        Path(__file__).resolve().parents[2] / "core/data/content_specs.gd"
    ).read_text(encoding="utf-8")
    documents, _ = json.JSONDecoder().raw_decode(
        runtime.split("const DOCUMENTS: Dictionary =", 1)[1].lstrip()
    )
    manifest = documents["manifest"]
    expected = {
        key: value
        for key, value in schemas()["manifest"].items()
        if key not in ("$schema", "$defs")
    }
    assert manifest == expected
    path_spec = manifest["properties"]["files"]["items"]["properties"]["path"]
    validator = Draft202012Validator(path_spec)
    assert validator.is_valid("music/remaster/licenses/musescore_general_license.md")
    for path in [
        "music/remaster/licenses/other.md",
        "music/remaster/licenses/../secret.md",
        "C:/secret.md",
    ]:
        assert not validator.is_valid(path)
