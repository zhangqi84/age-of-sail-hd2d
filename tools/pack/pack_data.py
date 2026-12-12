#!/usr/bin/env python3
"""把构建好的数据目录按类别打成 .nkp（docs/architecture/nkp-format.md 第 10 节）。

  pack_data.py pack <数据目录> [--keep-loose]   打包并写 packs.json；默认删除已打包的散放文件
  pack_data.py check <数据目录>                核对 packs.json、整包 SHA，以及 manifest.json 每个
                                               打包文件的 SHA 与包内条目一致
  pack_data.py unpack <数据目录>               解回散放文件并删除包（重跑构建步骤前用）
  pack_data.py tree <目录> --pack <包 ID>       整个目录打成一个包（content/story 演出元数据等）

类别与包：tables（表格）、events（事件）、maps（地图）、images（原版派生图）各一个包，
root 就是类别目录名，条目 ID 是目录内的相对路径，所以 manifest.json 的路径不用改。
文本按语言各打一个包（root 为 text）：text_zh_hans、text_zh_hant 含该语言的原版显示层、ui、
story_modern；原版繁体 zh_hant_original 是两种语言共同的回退终点，单独成 text_original。
text/index.json 是校勘元数据，运行时不读，留作散放文件。
manifest.json、initial_state.json、packs.json 以及 music、sfx、font、packs 目录不打包
（音乐、音效、字库已是大单文件）。发布导出排除原版图时去掉 images、maps 两个包。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import nkp  # noqa: E402

CATALOG = "packs.json"
CATEGORIES = ("tables", "events", "maps", "images")
TEXT = "text"
TEXT_LOOSE = ("index.json",)
TEXT_ORIGINAL = "zh_hant_original"


def text_pack_id(locale: str) -> str:
    return "text.original" if locale == TEXT_ORIGINAL else f"text.{locale}"


def text_groups(folder: Path) -> dict[str, list[Path]]:
    """text 目录按语言分组：文件名（不含扩展名）就是语言码，ui/、story_modern/ 下同名文件归同一语言。"""
    groups: dict[str, list[Path]] = {}
    for path in sorted(folder.rglob("*.json")):
        relative = path.relative_to(folder).as_posix()
        if relative in TEXT_LOOSE:
            continue
        groups.setdefault(path.stem, []).append(path)
    return groups


def pack(data: Path, keep_loose: bool = False) -> list[dict]:
    data = Path(data)
    if (data / CATALOG).exists():
        raise ValueError(f"{data}: 已有 {CATALOG}，先 unpack 再打包")
    rows = []
    for category in CATEGORIES:
        folder = data / category
        if not folder.is_dir():
            continue
        meta = {"pack": f"data.{category}", "kind": "data", "root": category}
        output = data / f"{category}.nkp"
        digest, count = nkp.pack_directory(folder, output, meta)
        rows.append(
            {
                "file": output.name,
                "sha256": digest,
                "size": output.stat().st_size,
                "pack": meta["pack"],
                "root": category,
                "entries": count,
            }
        )
    text = data / TEXT
    groups = text_groups(text) if text.is_dir() else {}
    for locale, paths in groups.items():
        meta = {"pack": text_pack_id(locale), "kind": "text", "root": TEXT}
        output = data / f"{meta['pack'].replace('.', '_')}.nkp"
        entries = [
            (p.relative_to(text).as_posix(), p.read_bytes(), None) for p in paths
        ]
        digest = nkp.write(output, meta, entries)
        rows.append(
            {
                "file": output.name,
                "sha256": digest,
                "size": output.stat().st_size,
                "pack": meta["pack"],
                "root": TEXT,
                "entries": len(entries),
            }
        )
    catalog = {"format": "nkp", "version": nkp.VERSION, "packs": rows}
    (data / CATALOG).write_text(
        json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    check(data)
    if not keep_loose:
        for category in CATEGORIES:
            folder = data / category
            if not folder.is_dir():
                continue
            for path in sorted(folder.rglob("*"), reverse=True):
                if path.is_dir():
                    path.rmdir()
                else:
                    path.unlink()
            folder.rmdir()
        for paths in groups.values():
            for path in paths:
                path.unlink()
        for folder in sorted(text.rglob("*"), reverse=True) if groups else []:
            if folder.is_dir() and not any(folder.iterdir()):
                folder.rmdir()
    return rows


def pack_for_export(data: Path, stage: Path, exclude=None) -> list[dict]:
    """导出用（tools/export_game.py）：把数据目录（散放或已打包都行）按类别重新打包写到 stage，
    不改数据目录。exclude(相对路径) 为真的文件不进包（发布导出排除原版图）；一个类别的文件
    全被排除就不出这个包。返回 packs.json 的各行。"""
    data, stage = Path(data), Path(stage)
    stage.mkdir(parents=True, exist_ok=True)
    packed = packed_files(data)
    rows = []
    for category in CATEGORIES:
        names = {name for name in packed if name.startswith(category + "/")}
        folder = data / category
        if folder.is_dir():
            names |= {
                path.relative_to(data).as_posix()
                for path in folder.rglob("*")
                if path.is_file() and not path.name.startswith(".")
            }
        names = sorted(name for name in names if not (exclude and exclude(name)))
        if not names:
            continue
        meta = {"pack": f"data.{category}", "kind": "data", "root": category}
        output = stage / f"{category}.nkp"
        entries = [
            (name[len(category) + 1 :], read_bytes(data, name, packed), None)
            for name in names
        ]
        digest = nkp.write(output, meta, entries)
        rows.append(
            {
                "file": output.name,
                "sha256": digest,
                "size": output.stat().st_size,
                "pack": meta["pack"],
                "root": category,
                "entries": len(entries),
            }
        )
    catalog = {"format": "nkp", "version": nkp.VERSION, "packs": rows}
    (stage / CATALOG).write_text(
        json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return rows


def pack_tree(folder: Path, pack_id: str, kind: str = "data") -> dict:
    """把 folder 整个目录打成一个包（root 为空，条目 ID 即原相对路径），写 folder/packs.json。
    用于 content/story 这类小 JSON 目录；源文件保留，只在导出或打包检出里删除散放文件。"""
    folder = Path(folder)
    output = folder / f"{pack_id.replace('.', '_')}.nkp"
    files = sorted(
        p
        for p in folder.rglob("*")
        if p.is_file()
        and not p.name.startswith(".")
        and p.name != CATALOG
        and p.suffix != ".nkp"
    )
    entries = [(p.relative_to(folder).as_posix(), p.read_bytes(), None) for p in files]
    digest = nkp.write(output, {"pack": pack_id, "kind": kind, "root": ""}, entries)
    row = {
        "file": output.name,
        "sha256": digest,
        "size": output.stat().st_size,
        "pack": pack_id,
        "root": "",
        "entries": len(entries),
    }
    (folder / CATALOG).write_text(
        json.dumps({"format": "nkp", "version": nkp.VERSION, "packs": [row]}, indent=2)
        + "\n",
        encoding="utf-8",
    )
    return row


def packed_files(data: Path) -> dict[str, tuple[nkp.Pack, str]]:
    """数据目录里由包提供的文件：相对路径 → (包, 条目 ID)。没有 packs.json 时为空。"""
    data = Path(data)
    catalog_path = data / CATALOG
    if not catalog_path.exists():
        return {}
    result = {}
    for row in json.loads(catalog_path.read_text(encoding="utf-8"))["packs"]:
        package = nkp.Pack(data / row["file"])
        root = package.meta.get("root", "")
        for entry_id in package.order:
            result[f"{root}/{entry_id}" if root else entry_id] = (package, entry_id)
    return result


def read_bytes(data: Path, relative: str, packed: dict | None = None) -> bytes:
    """数据目录里的文件原文：包里有就从包里读（已校验），否则读散放文件。"""
    packed = packed_files(data) if packed is None else packed
    if relative in packed:
        package, entry_id = packed[relative]
        return package.read(entry_id)
    return (Path(data) / relative).read_bytes()


def check(data: Path) -> int:
    data = Path(data)
    catalog = json.loads((data / CATALOG).read_text(encoding="utf-8"))
    for row in catalog["packs"]:
        blob = (data / row["file"]).read_bytes()
        if (
            hashlib.sha256(blob).hexdigest() != row["sha256"]
            or len(blob) != row["size"]
        ):
            raise ValueError(f"{row['file']}: 整包 SHA 或大小与清单不符")
    packed = packed_files(data)
    manifest = json.loads((data / "manifest.json").read_text(encoding="utf-8"))
    checked = 0
    for row in manifest.get("files", []):
        if row["path"] not in packed:
            continue
        content = read_bytes(data, row["path"], packed)
        if hashlib.sha256(content).hexdigest() != row["sha256"]:
            raise ValueError(f"{row['path']}: 包内内容与 manifest SHA 不符")
        checked += 1
    return checked


def unpack(data: Path) -> int:
    data = Path(data)
    packed = packed_files(data)
    for relative, (package, entry_id) in packed.items():
        out = data / relative
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(package.read(entry_id))
    catalog = json.loads((data / CATALOG).read_text(encoding="utf-8"))
    for row in catalog["packs"]:
        (data / row["file"]).unlink()
    (data / CATALOG).unlink()
    return len(packed)


def main(argv) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawTextHelpFormatter
    )
    parser.add_argument("command", choices=("pack", "check", "unpack", "tree"))
    parser.add_argument("--pack", default="story", help="tree 命令的包 ID")
    parser.add_argument("data", type=Path)
    parser.add_argument("--keep-loose", action="store_true")
    args = parser.parse_args(argv)
    if args.command == "pack":
        rows = pack(args.data, args.keep_loose)
        for row in rows:
            print(f"{row['file']}：{row['entries']} 条，{row['size']} 字节")
    elif args.command == "check":
        print(f"核对通过：manifest 里 {check(args.data)} 个打包文件与包内一致")
    elif args.command == "tree":
        row = pack_tree(args.data, args.pack)
        print(f"{row['file']}：{row['entries']} 条，{row['size']} 字节")
    else:
        print(f"解回 {unpack(args.data)} 个文件")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
