"""验收：无（真实导出PCK清单载荷与SHA失败门自检）

设置NEWKOUKAI2_EXPORTED_PCK后在Windows真实导出上执行；默认CI明确skip该项。
直接解析PCK内manifest及载荷，不调用Godot，不读取工程或本地data目录。
同时传入NEWKOUKAI2_EXPORTED_DATA_VERSION作版本锚点。
条目数随内容版本变（RC17 为 224 项），要锚定时显式设置NEWKOUKAI2_EXPORTED_FILE_COUNT。
"""

import hashlib
import json
import os
from pathlib import Path
import struct

import pytest

from tools.art.export_check import (
    expand_data_packs,
    read_export,
    read_pck,
    verify_manifest,
)


def _write_fixture(path: Path, *, missing=False, corrupt=False) -> None:
    """小型格式4包验证解析/失败门；不替代外部真实导出验收。"""
    content = b"city map original bytes"
    manifest = {
        "files": [
            {
                "path": "maps/city/000.json",
                "sha256": hashlib.sha256(content).hexdigest(),
            }
        ]
    }
    payloads = {"data/manifest.json": json.dumps(manifest).encode()}
    if not missing:
        payloads["data/maps/city/000.json"] = b"changed" if corrupt else content
    payload = bytearray()
    index = bytearray(struct.pack("<I", len(payloads)))
    for name, data in payloads.items():
        encoded = name.encode()
        encoded += b"\0" * (-len(encoded) % 4)
        index += struct.pack("<I", len(encoded)) + encoded
        index += struct.pack("<QQ", len(payload), len(data))
        index += hashlib.md5(data).digest() + struct.pack("<I", 0)
        payload += data
    header = struct.pack("<6IQQ", 0x43504447, 4, 4, 7, 2, 2, 112, 112 + len(payload))
    path.write_bytes(header.ljust(112, b"\0") + payload + index)


def test_pck_manifest_uses_archive_bytes_only(tmp_path):
    archive = tmp_path / "complete.pck"
    _write_fixture(archive)
    assert verify_manifest(read_pck(archive)) == 1


def test_missing_map_payload_fails_even_if_local_file_exists(tmp_path, monkeypatch):
    archive = tmp_path / "missing.pck"
    _write_fixture(archive, missing=True)
    local = tmp_path / "data/maps/city/000.json"
    local.parent.mkdir(parents=True)
    local.write_bytes(b"city map original bytes")
    monkeypatch.chdir(tmp_path)
    with pytest.raises(ValueError, match="缺少清单载荷：maps/city/000.json"):
        verify_manifest(read_pck(archive))


def test_changed_map_payload_fails_sha_check(tmp_path):
    archive = tmp_path / "changed.pck"
    _write_fixture(archive, corrupt=True)
    with pytest.raises(ValueError, match="载荷SHA不符：maps/city/000.json"):
        verify_manifest(read_pck(archive))


def test_actual_windows_export_contains_every_manifest_payload():
    configured = os.environ.get("NEWKOUKAI2_EXPORTED_PCK")
    if not configured:
        pytest.skip(
            "需Windows真实导出：设置NEWKOUKAI2_EXPORTED_PCK；不读取本地工程/data"
        )
    # 与出包检查同一口径：先合并 art.pck、audio.pck，再把 data/*.nkp 数据包展开回 data/<路径>（#1120 起）。
    entries, errors = expand_data_packs(read_export(Path(configured)))
    assert errors == []
    expected_version = os.environ.get("NEWKOUKAI2_EXPORTED_DATA_VERSION")
    assert expected_version, "实际PCK验收必须显式设置NEWKOUKAI2_EXPORTED_DATA_VERSION"
    manifest = json.loads(entries["data/manifest.json"])
    assert manifest["data_version"] == expected_version
    assert manifest["verified"] and not manifest.get("synthetic", False)
    count = verify_manifest(entries)
    music = json.loads(entries["data/music/index.json"])
    assert music["tracks"] and music["requests"]
    for track in music["tracks"]:
        assert track["file"].startswith("music/")
        assert "data/" + track["file"] in entries
    ending = json.loads(entries["data/tables/ending_sequences.json"])
    assert set(ending["routes"]) == {str(i) for i in range(6)}
    assert len(ending["history"]) == 17 and len(ending["extra_175d"]) == 5
    expected = os.environ.get("NEWKOUKAI2_EXPORTED_FILE_COUNT")
    if expected:
        assert count == int(expected)
    print(f"真实PCK内manifest全部{count}项原载荷SHA通过，无工程/data回退")
