"""验收：无（工具自检：人物行走帧打包，tools/pack/art_frames.py）。

合成一个美术目录，打包后散放帧消失、packs.json 记录各包，
条目路径与原相对路径一致、内容逐字节相同；unpack 还原；build_art_index 的帧数按包里的条目数。"""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/pack"))
sys.path.insert(0, str(ROOT / "tools/hd2d"))

import art_frames  # noqa: E402


def _art(tmp_path: Path) -> tuple[Path, dict[str, bytes]]:
    art = tmp_path / "art"
    frames = {
        "hd2d/npc/africa/walker_a/walk/left/frame_000.png": b"left0",
        "hd2d/npc/africa/walker_a/walk/left/frame_001.png": b"left1",
        "hd2d/npc/africa/walker_a/walk/right/frame_000.png": b"left0",
        "hd2d/characters/joao/idle/down/frame_000.png": b"idle0",
    }
    for relative, payload in frames.items():
        path = art / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(payload)
        path.with_name(path.name + ".import").write_text("[remap]\n", encoding="utf-8")
    (art / "hd2d/npc/africa/manifest.json").write_text("{}", encoding="utf-8")
    return art, frames


def test_pack_replaces_loose_frames(tmp_path: Path) -> None:
    art, frames = _art(tmp_path)
    rows = art_frames.pack(art)
    assert {row["pack"] for row in rows} == {
        "art.hd2d.npc.africa",
        "art.hd2d.characters.joao",
    }
    assert (art / "hd2d/npc/africa.nkp").is_file()
    assert (art / "hd2d/npc/africa/manifest.json").is_file()
    assert not list(art.rglob("frame_*.png"))
    assert not list(art.rglob("*.import"))
    catalog = json.loads((art / "packs.json").read_text(encoding="utf-8"))
    assert [row["root"] for row in catalog["packs"]] == [
        "hd2d/npc/africa",
        "hd2d/characters/joao",
    ]
    packed = art_frames.packed_entries(art)
    assert set(packed) == set(frames)
    assert art_frames.check(art) == len(frames)


def test_unpack_restores_bytes(tmp_path: Path) -> None:
    art, frames = _art(tmp_path)
    art_frames.pack(art)
    assert art_frames.unpack(art) == len(frames)
    for relative, payload in frames.items():
        assert (art / relative).read_bytes() == payload
    assert not (art / "packs.json").exists()
    assert not list(art.rglob("*.nkp"))


def test_frame_count_reads_packs(tmp_path: Path, monkeypatch) -> None:
    import build_art_index

    art, _frames = _art(tmp_path)
    art_frames.pack(art)
    monkeypatch.setattr(build_art_index, "ART", art / "hd2d")
    packed = art_frames.packed_entries(art)
    assert build_art_index.frame_count("npc/africa/walker_a/walk/left", packed) == 2
    assert build_art_index.frame_count("characters/joao/idle/down", packed) == 1
