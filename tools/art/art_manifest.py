"""H1 #229：生成或核对 content/art 的导出清单。

导出插件 addons/raw_classic_export/modern_art_export.gd 只按这份清单把现代美术
原样打进包，并逐个校验 SHA256；清单过期、路径不安全或与各集 manifest.json
记录的 SHA 不一致时报错退出，不静默跳过。

用法：
    python tools/art/art_manifest.py            # 重写 content/art/export_manifest.json
    python tools/art/art_manifest.py --check    # 只核对，过期则退出 1
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/pack"))
import art_frames  # noqa: E402

ART_ROOT = Path("content/art")
MANIFEST_NAME = "export_manifest.json"
GENERATOR = "tools/art/art_manifest.py"
SCHEMA_VERSION = 1
POINTER = b"version https://git-lfs"
# P5：运行时路径只用小写 ASCII；目录分隔只用正斜杠。
SAFE_PATH = re.compile(r"^[a-z0-9_-]+(/[a-z0-9_-]+)*\.[a-z0-9]+$")
# 编辑器生成物与系统文件不属于素材，不进清单也不进包。
IGNORED_SUFFIXES = (".import", ".uid")
IGNORED_NAMES = {".DS_Store", ".gdignore", MANIFEST_NAME}


def safe_path(relative: str) -> bool:
    return bool(SAFE_PATH.match(relative)) and ".." not in relative.split("/")


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def collect(art_root: Path) -> list[dict]:
    """列出集目录下全部素材文件；LFS 指针或不安全路径直接报错。"""
    rows: list[dict] = []
    for path in sorted(art_root.rglob("*")):
        if not path.is_file() or path.name in IGNORED_NAMES:
            continue
        if path.name.endswith(IGNORED_SUFFIXES):
            continue
        relative = path.relative_to(art_root).as_posix()
        if not safe_path(relative):
            raise ValueError("素材路径不是小写 ASCII 安全路径: " + relative)
        content = path.read_bytes()
        if content.startswith(POINTER):
            raise ValueError("素材仍是 LFS 指针，先拉取实际文件: " + relative)
        rows.append(
            {
                "path": relative,
                "sha256": hashlib.sha256(content).hexdigest(),
                "size": len(content),
            }
        )
    if not rows:
        raise ValueError(f"{art_root} 下没有素材")
    return rows


def _declared(
    node: object, base: Path, repo: Path, out: list[tuple[Path, str]]
) -> None:
    """递归收集各集 manifest 中“文件 + sha256”的记录。"""
    if isinstance(node, dict):
        digest = node.get("sha256")
        for key in ("file", "path", "package_file", "pack"):
            value = node.get(key)
            if isinstance(digest, str) and isinstance(value, str):
                target = (
                    repo / value if value.startswith("content/art/") else base / value
                )
                out.append((target, digest))
        palette = node.get("palette_file")
        if isinstance(palette, str) and isinstance(node.get("palette_sha256"), str):
            out.append((repo / palette, node["palette_sha256"]))
        for child in node.values():
            _declared(child, base, repo, out)
    elif isinstance(node, list):
        for child in node:
            _declared(child, base, repo, out)


def cross_check(art_root: Path, rows: list[dict]) -> list[str]:
    """各集 manifest 记录的 SHA 必须与实际文件一致（来源文件不在集目录内，跳过）。
    打进 .nkp 的人物帧（tools/pack/art_frames.py）按包里条目的 SHA 核对。"""
    repo = art_root.resolve().parents[1]
    actual = {row["path"]: row["sha256"] for row in rows}
    packed = {
        relative: digest
        for relative, (_pack, digest) in art_frames.packed_entries(art_root).items()
    }
    errors: list[str] = []
    for manifest in sorted(art_root.rglob("manifest.json")):
        declared: list[tuple[Path, str]] = []
        _declared(
            json.loads(manifest.read_text(encoding="utf-8")),
            manifest.parent,
            repo,
            declared,
        )
        for target, digest in declared:
            resolved = target.resolve()
            if not resolved.is_relative_to(art_root.resolve()):
                continue
            relative = resolved.relative_to(art_root.resolve()).as_posix()
            if not resolved.is_file() and relative not in packed:
                continue
            if actual.get(relative, packed.get(relative)) != digest:
                errors.append(
                    f"{manifest.relative_to(art_root).as_posix()} 记录的 SHA 不符: {relative}"
                )
    return errors


def build(art_root: Path) -> dict:
    rows = collect(art_root)
    errors = cross_check(art_root, rows)
    if errors:
        raise ValueError("\n".join(errors))
    return {"files": rows, "generator": GENERATOR, "schema_version": SCHEMA_VERSION}


def dump(document: dict) -> str:
    return json.dumps(document, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT, help="仓库根目录")
    parser.add_argument("--check", action="store_true", help="只核对，不写文件")
    args = parser.parse_args(argv)
    art_root = args.root / ART_ROOT
    try:
        text = dump(build(art_root))
    except ValueError as error:
        print(error, file=sys.stderr)
        return 1
    target = art_root / MANIFEST_NAME
    if args.check:
        if not target.is_file() or target.read_text(encoding="utf-8") != text:
            print(f"{target} 已过期，运行 python {GENERATOR} 重新生成", file=sys.stderr)
            return 1
        print(f"ART_MANIFEST_OK files={len(json.loads(text)['files'])}")
        return 0
    target.write_text(text, encoding="utf-8")
    print(f"ART_MANIFEST_WRITTEN files={len(json.loads(text)['files'])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
