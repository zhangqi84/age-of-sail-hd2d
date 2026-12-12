"""开源合规与红线审计脚本。

检查项：
1. 禁止存在任何 P0 版权受限音频与 P1 内部/隐私目录；
2. 禁止跟踪文本文件中出现本机绝对路径或商业母带引用；
3. content/music/remaster/index.json 与 pool.json 仅保留纯原创曲目且与磁盘一致；
4. 在 --public-mode 下额外检查：零 Git LFS 规则、零大体积 Release 二进制资产进 Git、
   必需的 LICENSE / ASSET_LICENSE / THIRD_PARTY_NOTICES.md / assets-manifest.json 齐全。
"""

import argparse
import json
import re
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.oss.policy import (  # noqa: E402
    ASSETS_MANIFEST,
    FORBIDDEN_TEXT_PATTERNS,
    classify_release_asset,
    is_forbidden_path,
)

SKIP_SCAN_PATHS = {
    "tools/oss/policy.py",
    "tools/oss/audit.py",
    "tools/oss/sync_from_main.py",
    "docs/oss-branch-maintenance.md",
}

TEXT_SUFFIXES = {
    ".py",
    ".gd",
    ".gdshader",
    ".tscn",
    ".tres",
    ".json",
    ".md",
    ".txt",
    ".cfg",
    ".sh",
    ".yml",
    ".yaml",
    ".toml",
    ".ini",
    ".iss",
    ".c",
    ".h",
}

SKIP_DIRS = {
    ".git",
    ".godot",
    "data",
    "build",
    ".pytest_cache",
    ".ruff_cache",
    "__pycache__",
}


def iter_files(root: Path) -> list[str]:
    results = []
    for path in root.rglob("*"):
        if not path.is_file():
            continue
        rel = path.relative_to(root)
        if any(part in SKIP_DIRS for part in rel.parts):
            continue
        results.append(rel.as_posix())
    return sorted(results)


def audit(root: Path, public_mode: bool = False) -> list[str]:
    errors: list[str] = []
    files = iter_files(root)
    patterns = [re.compile(p) for p in FORBIDDEN_TEXT_PATTERNS]

    for rel in files:
        if is_forbidden_path(rel):
            errors.append(f"[红线路径] 禁止出现在开源分支：{rel}")
        if public_mode:
            pack = classify_release_asset(rel)
            if pack is not None:
                errors.append(
                    f"[零LFS违例] 应走 Release 包 ({pack}) 的资产不应留在公开 Git 仓：{rel}"
                )
        if rel in SKIP_SCAN_PATHS:
            continue
        path = root / rel
        if path.suffix.lower() in TEXT_SUFFIXES or path.name in (
            ".gitignore",
            ".gitattributes",
        ):
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            for pat in patterns:
                if pat.search(text):
                    errors.append(f"[敏感/违禁引用] {rel} 命中 {pat.pattern}")

    # 校验音乐索引与候选池无原版/母带残留
    idx_path = root / "content/music/remaster/index.json"
    if not idx_path.is_file():
        errors.append("[音乐索引] 缺少 content/music/remaster/index.json")
    else:
        idx = json.loads(idx_path.read_text(encoding="utf-8"))
        for row in idx.get("tracks", []):
            tid = str(row.get("id", ""))
            if not tid.startswith("ORIG:") or tid == "ORIG:empty_eyes":
                errors.append(f"[音乐索引] 含非纯原创条目：{tid}")

    pool_path = root / "content/music/remaster/pool.json"
    if pool_path.is_file():
        pool = json.loads(pool_path.read_text(encoding="utf-8"))
        for key, ids in pool.get("scenes", {}).items():
            if "ORIG:empty_eyes" in ids:
                errors.append(f"[音乐候选池] {key} 仍含 ORIG:empty_eyes")

    if public_mode:
        for required in (
            "LICENSE",
            "ASSET_LICENSE",
            "README.md",
            "THIRD_PARTY_NOTICES.md",
            "THIRD_PARTY_LICENSES.txt",
            ASSETS_MANIFEST,
            "tools/fetch_assets.py",
        ):
            if not (root / required).is_file():
                errors.append(f"[发布缺件] 公开仓库缺少必需文件：{required}")
        ga = root / ".gitattributes"
        if ga.is_file() and "filter=lfs" in ga.read_text(encoding="utf-8"):
            errors.append("[零LFS违例] 公开仓库 .gitattributes 不得包含 filter=lfs")

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[2],
        help="待审计目录（默认仓库根目录）",
    )
    parser.add_argument(
        "--public-mode",
        action="store_true",
        help="启用公开仓库严格检查（零 LFS、Release 资产已剥离、协议齐全）",
    )
    args = parser.parse_args()
    errors = audit(args.root.resolve(), public_mode=args.public_mode)
    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        print(f"AUDIT FAILED: {len(errors)} 项问题", file=sys.stderr)
        return 1
    mode = "public" if args.public_mode else "oss-branch"
    print(f"AUDIT OK ({mode}): {args.root.resolve()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
