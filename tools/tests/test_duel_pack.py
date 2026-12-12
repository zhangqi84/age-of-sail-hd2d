"""验收：无（工具自检：单挑动作包 .nkp 的读写与迁移，tools/hd2d/duel_pack.py）。

合成一个两动作人物：逐帧 L8 PNG + 色板 + 清单，迁移成动作包后逐帧像素与 PNG 相同、清单瘦身为
包名/整包 sha256/帧数；包被改动一个字节即读不出。
"""

from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import pytest

PIL = pytest.importorskip("PIL.Image")
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/hd2d"))
import duel_pack  # noqa: E402


def _character(folder: Path) -> dict:
    folder.mkdir(parents=True)
    palette = PIL.new("RGBA", (4, 1))
    palette.putpixel((1, 0), (200, 40, 40, 255))
    palette.putpixel((2, 0), (40, 200, 40, 255))
    palette.save(folder / "palette.png")
    states = {}
    pixels = {}
    for state, count in (("idle", 2), ("attack", 3)):
        (folder / state).mkdir()
        rows = []
        for number in range(count):
            image = PIL.new("L", (3 + number, 4))
            image.putpixel((1, 1), 1 + number % 2)
            path = folder / state / f"{number:03d}.png"
            image.save(path)
            pixels[(state, number)] = image.tobytes()
            rows.append(
                {
                    "offset": [-1 - number, -4],
                    "size": [3 + number, 4],
                    "pin": float(number),
                    "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                }
            )
        states[state] = {
            "asset_key": f"t:duel:{state}",
            "dir": state,
            "frames": count,
            "loop": state == "idle",
            "hit_frame": None if state == "idle" else 1,
            "return_frame": None,
            "frame_list": rows,
        }
    manifest = {
        "slug": "t",
        "fps": 24,
        "facing": "right",
        "height_px": 4,
        "palette": {
            "file": "palette.png",
            "sha256": hashlib.sha256((folder / "palette.png").read_bytes()).hexdigest(),
        },
        "states": states,
    }
    (folder / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    return pixels


def test_migrate_keeps_every_pixel_and_slims_manifest(tmp_path: Path) -> None:
    pixels = _character(tmp_path / "t")
    states, frames, _, _ = duel_pack.migrate_character(tmp_path / "t")
    assert (states, frames) == (2, 5)
    manifest = json.loads((tmp_path / "t/manifest.json").read_text(encoding="utf-8"))
    attack = manifest["states"]["attack"]
    assert set(attack) == {"asset_key", "pack", "sha256", "frames"}
    pack = tmp_path / "t" / attack["pack"]
    assert hashlib.sha256(pack.read_bytes()).hexdigest() == attack["sha256"]
    header, palette, decoded = duel_pack.read(pack)
    assert header["hit_frame"] == 1 and header["fps"] == 24 and not header["loop"]
    assert [row["pin"] for row in header["frame_list"]] == [0.0, 1.0, 2.0]
    assert palette[4:8] == bytes((200, 40, 40, 255))
    assert decoded == [pixels[("attack", n)] for n in range(3)]
    assert duel_pack.check(tmp_path) == 5


def test_tampered_pack_is_rejected(tmp_path: Path) -> None:
    _character(tmp_path / "t")
    duel_pack.migrate_character(tmp_path / "t")
    pack = tmp_path / "t/idle.nkp"
    data = bytearray(pack.read_bytes())
    data[-1] ^= 0xFF
    pack.write_bytes(bytes(data))
    with pytest.raises(Exception):
        duel_pack.read(pack)
