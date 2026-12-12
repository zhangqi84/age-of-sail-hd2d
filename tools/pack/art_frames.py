#!/usr/bin/env python3
"""城市人物行走帧打包（docs/architecture/asset-packaging.md 第 5.2 节，线 1）。

城市路人 content/art/hd2d/npc/<区>/ 每区一个包，六主角 content/art/hd2d/characters/<人物>/ 每人一个包。
条目只收 frame_NNN.png，条目 ID 是相对该目录的原路径（如 walker_a/walk/left/frame_002.png），
包的 root 就是该目录（相对 content/art），所以 index.json 与调用方的路径都不用改：
ArtResolver 读文件一律经 PackFiles，先查已挂载的包，查不到再读散放文件（nkp-format.md 第 6、8 节）。
manifest.json、palette.json 等清单仍散放，美术工具与 halve_city_sprites.py 照旧读写。

包放在该目录旁（hd2d/npc/<区>.nkp、hd2d/characters/<人物>.nkp），登记在 content/art/packs.json。
美术产线仍出散放 PNG：入库前先 unpack，出完新帧再 pack，然后跑美术索引三件套（hd2d.md §5）。

用法：
  art_frames.py pack     把散放帧打进包，写 packs.json，删除已打包的 PNG 与 .import
  art_frames.py unpack   解回散放帧，删包与清单行（重出帧之前用）
  art_frames.py check    核对 packs.json 的整包 SHA、大小与条目数，逐条解压校验

其他工具用 packed_entries() 取“content/art 相对路径 → (包文件相对路径, 条目 sha256)”。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import nkp  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ART_ROOT = ROOT / "content/art"
CATALOG = "packs.json"
## 打包的目录组：相对 content/art 的父目录 → 包 ID 前缀
GROUPS = {"hd2d/npc": "art.hd2d.npc", "hd2d/characters": "art.hd2d.characters"}
FRAME = re.compile(r"^frame_[0-9]{3}\.png$")


def _catalog(art_root: Path) -> dict:
    path = art_root / CATALOG
    if not path.is_file():
        return {"format": "nkp", "version": nkp.VERSION, "packs": []}
    return json.loads(path.read_text(encoding="utf-8"))


def _write_catalog(art_root: Path, catalog: dict) -> None:
    path = art_root / CATALOG
    if not catalog["packs"]:
        if path.exists():
            path.unlink()
        return
    path.write_text(
        json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


def _ours(row: dict) -> bool:
    return any(
        str(row.get("pack", "")).startswith(prefix + ".") for prefix in GROUPS.values()
    )


def targets(art_root: Path) -> list[tuple[str, str]]:
    """要打包的目录（相对 content/art）与包 ID：每区、每个主角一个。"""
    found = []
    for parent, prefix in GROUPS.items():
        base = art_root / parent
        if not base.is_dir():
            continue
        for folder in sorted(p for p in base.iterdir() if p.is_dir()):
            found.append((f"{parent}/{folder.name}", f"{prefix}.{folder.name}"))
    return found


def _frames(folder: Path) -> list[Path]:
    return sorted(p for p in folder.rglob("frame_*.png") if FRAME.match(p.name))


def pack(art_root: Path = ART_ROOT) -> list[dict]:
    art_root = Path(art_root)
    catalog = _catalog(art_root)
    if any(_ours(row) for row in catalog["packs"]):
        raise ValueError(f"{art_root / CATALOG} 里已有人物帧包，先 unpack 再打包")
    rows = []
    for relative, pack_id in targets(art_root):
        folder = art_root / relative
        frames = _frames(folder)
        if not frames:
            continue
        output = folder.with_name(folder.name + ".nkp")
        entries = [
            (p.relative_to(folder).as_posix(), p.read_bytes(), None) for p in frames
        ]
        digest = nkp.write(
            output, {"pack": pack_id, "kind": "frames", "root": relative}, entries
        )
        rows.append(
            {
                "file": output.relative_to(art_root).as_posix(),
                "sha256": digest,
                "size": output.stat().st_size,
                "pack": pack_id,
                "root": relative,
                "entries": len(entries),
            }
        )
    catalog["packs"] = [row for row in catalog["packs"] if not _ours(row)] + rows
    _write_catalog(art_root, catalog)
    check(art_root)
    for relative, _pack_id in targets(art_root):
        for frame in _frames(art_root / relative):
            frame.unlink()
            sidecar = frame.with_name(frame.name + ".import")
            if sidecar.exists():
                sidecar.unlink()
        for folder in sorted((art_root / relative).rglob("*"), reverse=True):
            if folder.is_dir() and not any(folder.iterdir()):
                folder.rmdir()
    return rows


def unpack(art_root: Path = ART_ROOT) -> int:
    art_root = Path(art_root)
    catalog = _catalog(art_root)
    count = 0
    for row in catalog["packs"]:
        if not _ours(row):
            continue
        package = nkp.Pack(art_root / row["file"])
        base = art_root / row["root"]
        for entry_id in package.order:
            target = base / entry_id
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(package.read(entry_id))
            count += 1
        (art_root / row["file"]).unlink()
    catalog["packs"] = [row for row in catalog["packs"] if not _ours(row)]
    _write_catalog(art_root, catalog)
    return count


def check(art_root: Path = ART_ROOT) -> int:
    art_root = Path(art_root)
    checked = 0
    for row in _catalog(art_root)["packs"]:
        blob = (art_root / row["file"]).read_bytes()
        if (
            hashlib.sha256(blob).hexdigest() != row["sha256"]
            or len(blob) != row["size"]
        ):
            raise ValueError(f"{row['file']}: 整包 SHA 或大小与 {CATALOG} 不符")
        package = nkp.Pack(art_root / row["file"])
        if (
            package.meta.get("root") != row["root"]
            or len(package.order) != row["entries"]
        ):
            raise ValueError(f"{row['file']}: root 或条目数与 {CATALOG} 不符")
        for entry_id in package.order:
            package.read(entry_id)
            checked += 1
    return checked


def packed_entries(art_root: Path = ART_ROOT) -> dict[str, tuple[str, str]]:
    """content/art 里由包提供的文件：相对路径 → (包文件相对路径, 条目 sha256)。没有 packs.json 时为空。"""
    art_root = Path(art_root)
    result = {}
    for row in _catalog(art_root)["packs"]:
        package = nkp.Pack(art_root / row["file"])
        root = package.meta.get("root", "")
        for entry_id in package.order:
            digest = package.entries[entry_id][5].hex()
            result[f"{root}/{entry_id}" if root else entry_id] = (row["file"], digest)
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=("pack", "unpack", "check"))
    parser.add_argument(
        "--root", type=Path, default=ART_ROOT, help="美术目录（默认 content/art）"
    )
    args = parser.parse_args(argv)
    if args.command == "pack":
        rows = pack(args.root)
        print(
            f"ART_FRAMES_PACKED packs={len(rows)} entries={sum(r['entries'] for r in rows)}"
        )
    elif args.command == "unpack":
        print(f"ART_FRAMES_UNPACKED files={unpack(args.root)}")
    else:
        print(f"ART_FRAMES_OK entries={check(args.root)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
