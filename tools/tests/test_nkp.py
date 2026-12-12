"""验收：无（工具自检：通用资源包 .nkp 读写，tools/pack/nkp.py；格式见 docs/architecture/nkp-format.md）。

写包后逐条回读一致；相同输入逐字节相同；PNG 原样存放、JSON 压缩；改动一个字节即校验失败；
单挑动作包（duel_pack.py）色板和逐帧像素回读一致；仓库里给 GDScript 读包器用的样例包与重新打出的逐字节相同。
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/pack"))
sys.path.insert(0, str(ROOT / "tools/hd2d"))
import nkp  # noqa: E402

SAMPLE = ROOT / "tests/fixtures/nkp/sample.nkp"


def sample_entries():
    """GDScript 用例 tests/unit/foundation/test_nkp_reader.gd 读的样例包内容。"""
    return [
        (
            "tables/ports.json",
            json.dumps({"ports": list(range(64))}).encode("utf-8"),
            None,
        ),
        ("images/dot.png", bytes.fromhex("89504e470d0a1a0a") + b"stand-in", None),
        ("frames/000.l8", bytes([0, 1, 2, 3] * 32), nkp.TYPE_L8),
        ("notes/short.txt", b"ab", None),
    ]


SAMPLE_META = {"pack": "test.sample", "kind": "data", "root": "data", "note": "样例"}


def test_round_trip_and_codecs(tmp_path):
    path = tmp_path / "a.nkp"
    digest = nkp.write(path, SAMPLE_META, sample_entries())
    assert digest == hashlib.sha256(path.read_bytes()).hexdigest()
    pack = nkp.Pack(path)
    assert pack.meta == SAMPLE_META
    assert pack.order == sorted(e[0] for e in sample_entries())
    for entry_id, raw, _ in sample_entries():
        assert pack.read(entry_id) == raw
    assert pack.entries["images/dot.png"][0] == nkp.CODEC_STORE, "PNG 原样存放"
    assert pack.entries["tables/ports.json"][0] == nkp.CODEC_DEFLATE
    assert pack.entries["notes/short.txt"][0] == nkp.CODEC_STORE, "压缩不变小就原样存放"
    assert pack.type_of("frames/000.l8") == nkp.TYPE_L8


def test_identical_content_is_stored_once(tmp_path):
    frame = bytes(range(256)) * 8
    path = tmp_path / "d.nkp"
    rows = [("a.png", frame, None), ("b.png", frame, None), ("c.png", b"x", None)]
    nkp.write(path, SAMPLE_META, rows)
    pack = nkp.Pack(path)
    assert pack.entries["a.png"][2] == pack.entries["b.png"][2], "同内容共用偏移"
    assert pack.read("b.png") == frame
    assert path.stat().st_size < len(frame) * 2


def test_empty_entry(tmp_path):
    nkp.write(tmp_path / "e.nkp", SAMPLE_META, [("empty.json", b"", None)])
    assert nkp.Pack(tmp_path / "e.nkp").read("empty.json") == b""


def test_deterministic(tmp_path):
    a = nkp.write(tmp_path / "a.nkp", SAMPLE_META, sample_entries())
    b = nkp.write(
        tmp_path / "b.nkp",
        dict(reversed(list(SAMPLE_META.items()))),
        sample_entries()[::-1],
    )
    assert a == b


def test_tampered_byte_fails(tmp_path):
    path = tmp_path / "a.nkp"
    nkp.write(path, SAMPLE_META, sample_entries())
    pack = nkp.Pack(path)
    offset = pack.entries["images/dot.png"][2]
    data = bytearray(path.read_bytes())
    data[offset] ^= 0xFF
    path.write_bytes(bytes(data))
    with pytest.raises(ValueError):
        nkp.Pack(path).read("images/dot.png")


@pytest.mark.parametrize("bad", ["/a", "a/../b", "A.png", "a//b", "a b", ""])
def test_rejects_bad_ids(tmp_path, bad):
    with pytest.raises(ValueError):
        nkp.write(tmp_path / "a.nkp", SAMPLE_META, [(bad, b"x", None)])


def test_rejects_duplicates_and_missing_meta(tmp_path):
    with pytest.raises(ValueError):
        nkp.write(
            tmp_path / "a.nkp", SAMPLE_META, [("a", b"1", None), ("a", b"2", None)]
        )
    with pytest.raises(ValueError):
        nkp.write(tmp_path / "a.nkp", {"pack": "x"}, [])


def test_pack_directory(tmp_path):
    source = tmp_path / "src"
    (source / "sub").mkdir(parents=True)
    (source / "sub/a.json").write_text("{}", encoding="utf-8")
    (source / "b.png").write_bytes(b"png")
    (source / ".gdignore").write_text("", encoding="utf-8")
    digest, count = nkp.pack_directory(source, tmp_path / "o.nkp", dict(SAMPLE_META))
    assert count == 2
    assert nkp.Pack(tmp_path / "o.nkp").order == ["b.png", "sub/a.json"]


def test_duel_frames_pack(tmp_path):
    duel_pack = pytest.importorskip("duel_pack")
    duel_pack.write(
        tmp_path / "idle.nkp",
        "duel.test.idle",
        "duel/test/idle",
        DUEL_HEADER,
        DUEL_PALETTE,
        DUEL_FRAMES,
    )
    pack = nkp.Pack(tmp_path / "idle.nkp")
    assert pack.meta["fps"] == 24 and pack.meta["loop"] is True
    assert pack.meta["kind"] == "frames"
    assert all("sha256" not in row for row in pack.meta["frame_list"])
    assert pack.read("palette.rgba") == DUEL_PALETTE
    assert [pack.read("000.l8"), pack.read("001.l8")] == DUEL_FRAMES
    assert duel_pack.read(tmp_path / "idle.nkp")[2] == DUEL_FRAMES


def tiny_png() -> bytes:
    """2×2 RGBA PNG，逐字节固定（不经 PIL，样例包才能逐字节重现）。"""
    import struct
    import zlib

    def chunk(kind: bytes, body: bytes) -> bytes:
        crc = zlib.crc32(kind + body) & 0xFFFFFFFF
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", crc)

    rows = b"".join(
        b"\x00" + bytes([200, 40, 40, 255, 40, 200, 40, 255]) for _ in range(2)
    )
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", 2, 2, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(rows, 9))
        + chunk(b"IEND", b"")
    )


ART_META = {"pack": "test.art", "kind": "art", "root": "hd2d"}
DUEL_HEADER = {
    "fps": 24,
    "loop": True,
    "frame_list": [{"size": [2, 2]}, {"size": [3, 1]}],
}
DUEL_PALETTE = bytes([0, 0, 0, 0, 255, 0, 0, 255])
DUEL_FRAMES = [bytes([0, 1, 1, 0]), bytes([1, 0, 1])]


def build_fixtures(folder: Path) -> None:
    """GDScript 用例读的样例包：sample.nkp（数据）、art_hd2d.nkp（一张 PNG）、duel_idle.nkp（动作包）。"""
    import duel_pack

    folder.mkdir(parents=True, exist_ok=True)
    nkp.write(folder / "sample.nkp", SAMPLE_META, sample_entries())
    nkp.write(folder / "art_hd2d.nkp", ART_META, [("ui/dot.png", tiny_png(), None)])
    duel_pack.write(
        folder / "duel_idle.nkp",
        "duel.test.idle",
        "duel/test",
        DUEL_HEADER,
        DUEL_PALETTE,
        DUEL_FRAMES,
    )
    layer = {"kind": "data", "root": "data"}
    nkp.write(
        folder / "ext_new.nkp",
        dict(layer, pack="ext_test"),
        [("tables/ext_test_ports.json", b'{"ext": true}', None)],
    )
    nkp.write(
        folder / "ext_overlap.nkp",
        dict(layer, pack="ext_test"),
        [("tables/ports.json", b'{"ext": true}', None)],
    )
    nkp.write(
        folder / "patch_ports.nkp",
        dict(layer, pack="patch_1"),
        [("tables/ports.json", b'{"patched": true}', None)],
    )


def test_fixtures_are_current(tmp_path):
    """样例包入库，GDScript 用例读它；内容或格式变了要重新生成：python tools/tests/test_nkp.py"""
    build_fixtures(tmp_path)
    names = (
        "sample.nkp",
        "art_hd2d.nkp",
        "duel_idle.nkp",
        "ext_new.nkp",
        "ext_overlap.nkp",
    )
    for name in names + ("patch_ports.nkp",):
        assert (SAMPLE.parent / name).read_bytes() == (tmp_path / name).read_bytes(), (
            name
        )


if __name__ == "__main__":
    build_fixtures(SAMPLE.parent)
    for name in sorted(p.name for p in SAMPLE.parent.glob("*.nkp")):
        print(name, hashlib.sha256((SAMPLE.parent / name).read_bytes()).hexdigest())
