"""验收：无（工具自检：数据目录按类别打包，tools/pack/pack_data.py）。

合成一个数据目录：打包后散放文件消失、packs.json 记录各包；manifest 路径照旧可读、SHA 一致；
check 能发现包被改动；unpack 逐字节还原。
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/pack"))
import pack_data  # noqa: E402


def _data(folder: Path) -> dict[str, bytes]:
    files = {
        "tables/ports.json": b'{"ports": [1, 2, 3]}',
        "events/snr0.json": json.dumps({"nodes": {"a": 1}}).encode(),
        "maps/city/lisbon.json": b"{}",
        "images/index.json": b'{"assets": []}',
        "text/zh_hans.json": b'{"locale": "zh_Hans"}',
        "text/ui/zh_hans.json": b'{"locale": "zh_Hans", "ui": true}',
        "text/story_modern/zh_hans.json": b'{"locale": "zh_Hans", "story": true}',
        "text/zh_hant.json": b'{"locale": "zh_Hant"}',
        "text/zh_hant_original.json": b'{"locale": "zh_Hant_original"}',
        "text/index.json": b'{"counts": {}}',
        "initial_state.json": b"{}",
    }
    for relative, content in files.items():
        path = folder / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
    manifest = {
        "files": [
            {"path": relative, "sha256": hashlib.sha256(content).hexdigest()}
            for relative, content in files.items()
        ]
    }
    (folder / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    return files


def test_pack_check_unpack(tmp_path):
    files = _data(tmp_path)
    rows = pack_data.pack(tmp_path)
    assert [row["pack"] for row in rows] == [
        "data.tables",
        "data.events",
        "data.maps",
        "data.images",
        "text.zh_hans",
        "text.zh_hant",
        "text.original",
    ]
    assert not (tmp_path / "tables").exists() and not (tmp_path / "maps").exists()
    assert sorted(p.name for p in tmp_path.glob("text_*.nkp")) == [
        "text_original.nkp",
        "text_zh_hans.nkp",
        "text_zh_hant.nkp",
    ], "文本按语言各一包，原版繁体单独成包"
    assert sorted(
        p.relative_to(tmp_path).as_posix() for p in (tmp_path / "text").rglob("*")
    ) == ["text/index.json"], "只剩运行时不读的校勘元数据"
    hans = [r for r in rows if r["pack"] == "text.zh_hans"][0]
    assert hans["entries"] == 3 and hans["root"] == "text"
    assert (tmp_path / "initial_state.json").exists()
    for relative, content in files.items():
        assert pack_data.read_bytes(tmp_path, relative) == content
    assert pack_data.check(tmp_path) == 9
    with pytest.raises(ValueError):
        pack_data.pack(tmp_path)
    assert pack_data.unpack(tmp_path) == 9
    for relative, content in files.items():
        assert (tmp_path / relative).read_bytes() == content
    assert not (tmp_path / "packs.json").exists()


def test_check_detects_changed_pack(tmp_path):
    _data(tmp_path)
    pack_data.pack(tmp_path)
    blob = bytearray((tmp_path / "tables.nkp").read_bytes())
    blob[50] ^= 1
    (tmp_path / "tables.nkp").write_bytes(bytes(blob))
    with pytest.raises(ValueError):
        pack_data.check(tmp_path)


def test_pack_tree_keeps_relative_paths(tmp_path):
    (tmp_path / "presentation").mkdir()
    (tmp_path / "presentation/snr1_00000032.json").write_text("{}", encoding="utf-8")
    (tmp_path / "tiers.json").write_text('{"a": 1}', encoding="utf-8")
    row = pack_data.pack_tree(tmp_path, "story")
    assert row["entries"] == 2 and row["root"] == ""
    packed = pack_data.packed_files(tmp_path)
    assert sorted(packed) == ["presentation/snr1_00000032.json", "tiers.json"]
    assert pack_data.read_bytes(tmp_path, "tiers.json", packed) == b'{"a": 1}'


def test_pack_for_export_reads_loose_or_packed_and_excludes(tmp_path):
    """导出用打包（线 4 tools/export_game.py）：散放或已打包的数据目录都能重新打包到暂存目录，
    不改数据目录；发布排除原版图时整个 images 包不出，maps 包里去掉 PNG。"""
    files = _data(tmp_path / "data")
    (tmp_path / "data/maps/tilesets").mkdir(parents=True)
    (tmp_path / "data/maps/tilesets/t.png").write_bytes(b"tile")
    for packed in (False, True):
        data = tmp_path / "data"
        if packed:
            pack_data.pack(data)
        stage = tmp_path / f"stage-{packed}"
        rows = pack_data.pack_for_export(
            data,
            stage,
            lambda name: name.startswith("images/") or name.endswith(".png"),
        )
        assert [row["file"] for row in rows] == [
            "tables.nkp",
            "events.nkp",
            "maps.nkp",
        ], "images 全被排除就不出包"
        catalog = json.loads((stage / "packs.json").read_text(encoding="utf-8"))
        assert catalog["packs"] == rows
        found = pack_data.packed_files(stage)
        assert "maps/tilesets/t.png" not in found and "maps/city/lisbon.json" in found
        for relative in ("tables/ports.json", "events/snr0.json"):
            assert pack_data.read_bytes(stage, relative, found) == files[relative]
        assert (data / "manifest.json").exists(), "数据目录不动"
    everything = pack_data.pack_for_export(tmp_path / "data", tmp_path / "debug")
    assert [row["entries"] for row in everything] == [1, 1, 2, 1], "调试导出全带"
