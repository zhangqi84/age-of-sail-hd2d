#!/usr/bin/env python3
"""单挑人物动作包读写，以及把逐帧 L8 PNG 打成包。

一个角色的一个动作打成一个资源包 duel/<slug>/<state>.nkp（docs/architecture/nkp-format.md 第 7 节、
docs/art/hd2d-battle.md §4.3）。Godot 不导入，运行时由 ArtResolver 经 NkpReader 读存储字节、
PackedByteArray.decompress 逐帧解压。

包内容：
  包元数据：pack = duel.<slug>.<state>，kind = frames，root = hd2d/duel/<slug>/<state>；
      另有 fps、facing、height_px，以及清单里该动作除 asset_key/dir/frames/frame_list 外的全部字段
      （loop、hit_frame、return_frame、key_frame、join_frame 等），
      frame_list（每帧 offset、size、pin、planted、front、reach、feet、blade；像素摘要记在索引里）
  条目 palette.rgba：RGBA8 色板（序号 0 为透明）
  条目 000.l8、001.l8…：逐帧 L8 像素（宽高取 frame_list[i].size），deflate 压缩
用法：
  duel_pack.py migrate <duel 目录> [<slug> ...]   把逐帧 PNG 打成包、改写 manifest.json，并逐帧逐字节核对
  duel_pack.py check <duel 目录>                  解开全部包，逐帧核对 sha256
"""

import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "pack"))
import nkp  # noqa: E402

SUFFIX = ".nkp"
# 动作级字段里留在 manifest.json 的键；其余（loop、hit_frame、return_frame、key_frame、join_frame 等）全进包元数据
MANIFEST_STATE_KEYS = ("asset_key", "dir", "frames", "frame_list")
CHARACTER_KEYS = ("fps", "facing", "height_px")
PACK_KEYS = ("pack", "kind", "root")
PALETTE_ID = "palette.rgba"


def frame_id(index):
    return f"{index:03d}.l8"


def write(path, pack_id, root, header, palette_rgba, frames_l8):
    """写一个动作包。header 为 dict（frame_list 每行须有 size）；palette_rgba 为 RGBA8 字节；
    frames_l8 为逐帧 L8 像素字节（长度须等于该帧 size 宽×高）。返回整包 sha256。"""
    rows = header.get("frame_list", [])
    if len(rows) != len(frames_l8):
        raise ValueError(f"{path}: frame_list {len(rows)} 行，像素 {len(frames_l8)} 帧")
    if len(palette_rgba) % 4:
        raise ValueError(f"{path}: 色板长度 {len(palette_rgba)} 不是 4 的倍数")
    for row, pixels in zip(rows, frames_l8):
        width, height = row["size"]
        if len(pixels) != width * height:
            raise ValueError(
                f"{path}: 帧尺寸 {width}x{height} 与像素 {len(pixels)} 字节不符"
            )
    meta = dict(header)
    meta["frame_list"] = [
        {key: value for key, value in row.items() if key != "sha256"} for row in rows
    ]
    meta.update({"pack": pack_id, "kind": "frames", "root": root})
    entries = [(PALETTE_ID, bytes(palette_rgba), nkp.TYPE_RGBA8)]
    entries += [
        (frame_id(index), bytes(pixels), nkp.TYPE_L8)
        for index, pixels in enumerate(frames_l8)
    ]
    return nkp.write(path, meta, entries)


def read(path):
    """读一个动作包，返回 (动作头, palette_rgba, frames_l8)；动作头不含 pack/kind/root。
    任何一条 sha256 不符、帧数或帧尺寸与 frame_list 不符即报错。"""
    pack = nkp.Pack(path)
    header = {key: value for key, value in pack.meta.items() if key not in PACK_KEYS}
    rows = header.get("frame_list", [])
    frame_ids = [entry for entry in pack.order if entry != PALETTE_ID]
    if frame_ids != [frame_id(index) for index in range(len(rows))]:
        raise ValueError(
            f"{path}: 帧条目 {len(frame_ids)} 个与 frame_list {len(rows)} 行不符"
        )
    frames = []
    for index, row in enumerate(rows):
        pixels = pack.read(frame_id(index))
        width, height = row["size"]
        if len(pixels) != width * height:
            raise ValueError(f"{path}: 第 {index} 帧尺寸与像素不符")
        frames.append(pixels)
    return header, pack.read(PALETTE_ID), frames


def _png_l8(path):
    from PIL import Image

    with Image.open(path) as image:
        if image.mode != "L":
            raise ValueError(f"{path}: 不是 L8 灰度（{image.mode}）")
        return image.size, image.tobytes()


def _png_rgba(path):
    from PIL import Image

    with Image.open(path) as image:
        return image.convert("RGBA").tobytes()


def migrate_character(folder):
    """把 folder（duel/<slug>）的逐帧 PNG 打成包、改写 manifest.json；返回 (动作数, 帧数, PNG 字节, 包字节)。
    PNG 不删，由调用方核对后再删。"""
    folder = Path(folder)
    manifest_path = folder / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    palette_row = manifest["palette"]
    palette_path = folder / palette_row["file"]
    if hashlib.sha256(palette_path.read_bytes()).hexdigest() != palette_row["sha256"]:
        raise ValueError(f"{palette_path}: sha256 与清单不符")
    palette = _png_rgba(palette_path)
    png_bytes = pack_bytes = frame_total = 0
    for name, spec in manifest["states"].items():
        rows = spec["frame_list"]
        frames = []
        for index, row in enumerate(rows):
            png = folder / spec["dir"] / f"{index:03d}.png"
            raw = png.read_bytes()
            if hashlib.sha256(raw).hexdigest() != row["sha256"]:
                raise ValueError(f"{png}: sha256 与清单不符")
            size, pixels = _png_l8(png)
            if list(size) != list(row["size"]):
                raise ValueError(f"{png}: 尺寸 {size} 与清单 {row['size']} 不符")
            png_bytes += len(raw)
            frames.append(pixels)
            frame_total += 1
        header = {key: manifest[key] for key in CHARACTER_KEYS if key in manifest}
        header.update({k: v for k, v in spec.items() if k not in MANIFEST_STATE_KEYS})
        header["frame_list"] = [
            {k: v for k, v in row.items() if k != "sha256"} for row in rows
        ]
        pack = folder / f"{name}{SUFFIX}"
        digest = write(
            pack,
            f"duel.{folder.name}.{name}",
            f"hd2d/duel/{folder.name}/{name}",
            header,
            palette,
            frames,
        )
        _, _, back = read(pack)
        if back != frames:
            raise ValueError(f"{pack}: 回读像素与 PNG 不一致")
        pack_bytes += pack.stat().st_size
        slim = {key: spec[key] for key in ("asset_key",) if key in spec}
        slim.update({"pack": pack.name, "sha256": digest, "frames": len(rows)})
        manifest["states"][name] = slim
    manifest["frame_format"] = (
        "每个动作一个 .nkp 资源包（docs/architecture/nkp-format.md 第 7 节，tools/hd2d/duel_pack.py）："
        "包元数据为动作头，条目 palette.rgba（RGBA8 色板）与 000.l8…（deflate 压缩的 L8 逐帧像素），"
        "像素值为色板序号，0 为透明"
    )
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return len(manifest["states"]), frame_total, png_bytes, pack_bytes


def check(duel):
    total = 0
    for manifest_path in sorted(Path(duel).glob("*/manifest.json")):
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        for name, spec in manifest.get("states", {}).items():
            if "pack" not in spec:
                continue
            pack = manifest_path.parent / spec["pack"]
            if hashlib.sha256(pack.read_bytes()).hexdigest() != spec["sha256"]:
                raise ValueError(f"{pack}: 整包 sha256 与清单不符")
            _, _, frames = read(pack)
            if len(frames) != spec["frames"]:
                raise ValueError(f"{pack}: 帧数与清单不符")
            total += len(frames)
    return total


def main(argv):
    if len(argv) >= 2 and argv[0] == "migrate":
        duel = Path(argv[1])
        slugs = argv[2:] or sorted(
            p.parent.name
            for p in duel.glob("*/manifest.json")
            if (p.parent / "palette.png").exists()
        )
        sums = [0, 0, 0, 0]
        for slug in slugs:
            row = migrate_character(duel / slug)
            sums = [a + b for a, b in zip(sums, row)]
            print(
                f"{slug}: 动作 {row[0]}，帧 {row[1]}，逐帧逐字节一致；PNG {row[2]} 字节 → 包 {row[3]} 字节"
            )
        print(
            f"合计 {len(slugs)} 人，动作 {sums[0]}，帧 {sums[1]}；PNG {sums[2]} 字节 → 包 {sums[3]} 字节"
        )
        return 0
    if len(argv) == 2 and argv[0] == "check":
        print(f"核对通过：{check(argv[1])} 帧")
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
