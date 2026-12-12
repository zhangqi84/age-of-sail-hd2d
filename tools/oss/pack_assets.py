"""将 oss/main 的大体积新制美术、字库与纯原创音乐拆包为 <= 2 GB/包的 GitHub Releases 资产包。

用法：
    python3 tools/oss/pack_assets.py \
        --out-dir /path/to/releases \
        --tag v0.9.0-oss \
        --repo zhangqi84/age-of-sail-hd2d \
        --write-manifest
"""

import argparse
import hashlib
import json
import sys
import zipfile
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.oss.policy import (  # noqa: E402
    ASSET_PACKS,
    ASSETS_MANIFEST,
    PUBLIC_REPO_SLUG,
    classify_release_asset,
    is_forbidden_path,
)

# GitHub Releases 单文件硬上限为 2 GiB (2,147,483,648 B)，保守限制在 2,000,000,000 B 内。
MAX_PACK_BYTES = 2_000_000_000


def _sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def collect_pack_files(root: Path) -> dict[str, list[str]]:
    buckets: dict[str, list[str]] = {pack["name"]: [] for pack in ASSET_PACKS}
    content_dir = root / "content"
    for path in sorted(content_dir.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(root).as_posix()
        if is_forbidden_path(rel):
            raise ValueError(f"打包前检测到违禁文件：{rel}")
        pack_name = classify_release_asset(rel)
        if pack_name is not None:
            buckets[pack_name].append(rel)
    return buckets


def build_packs(
    root: Path,
    out_dir: Path,
    tag: str,
    repo_slug: str,
    write_manifest: bool = False,
) -> dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    buckets = collect_pack_files(root)
    manifest_packs = []
    sha_lines = []

    for pack in ASSET_PACKS:
        name = pack["name"]
        filename = pack["filename"]
        members = buckets[name]
        if not members:
            raise ValueError(f"资产包 {name} 为空，请确认工作树已完整检出 content/")
        zip_path = out_dir / filename
        # 绝大多数美术/视频/音频已压缩（png/webp/ogv/ogg），使用 ZIP_STORED 速度极快且体积几乎一致
        with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_STORED) as zf:
            for rel in members:
                zf.write(root / rel, arcname=rel)
        size = zip_path.stat().st_size
        if size > MAX_PACK_BYTES:
            raise ValueError(
                f"资产包 {filename} 超过 2 GB 限制：{size} > {MAX_PACK_BYTES}"
            )
        digest = _sha256_file(zip_path)
        sha_lines.append(f"{digest}  {filename}")
        manifest_packs.append(
            {
                "name": name,
                "filename": filename,
                "description": pack["description"],
                "file_count": len(members),
                "size": size,
                "sha256": digest,
                "url": f"https://github.com/{repo_slug}/releases/download/{tag}/{filename}",
            }
        )
        print(
            f"packed {filename}: {len(members)} files, {size / (1024**2):.1f} MiB, sha256={digest[:16]}..."
        )

    manifest = {
        "schema": "age-of-sail-hd2d-assets/v1",
        "repo": repo_slug,
        "release_tag": tag,
        "packs": manifest_packs,
    }
    (out_dir / "SHA256SUMS.txt").write_text(
        "\n".join(sha_lines) + "\n", encoding="utf-8"
    )
    (out_dir / "assets-manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    if write_manifest:
        target = root / ASSETS_MANIFEST
        target.write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
    return manifest


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[2],
        help="oss/main 仓库根目录",
    )
    parser.add_argument(
        "--out-dir", type=Path, required=True, help="Release 包输出目录"
    )
    parser.add_argument("--tag", default="v0.9.0-oss", help="GitHub Release 标签名")
    parser.add_argument(
        "--repo",
        default=f"zhangqi84/{PUBLIC_REPO_SLUG}",
        help="GitHub 公开仓库 owner/repo",
    )
    parser.add_argument(
        "--write-manifest",
        action="store_true",
        help="同时将 assets-manifest.json 写回仓库 content/assets-manifest.json",
    )
    args = parser.parse_args()
    build_packs(
        args.root.resolve(),
        args.out_dir.resolve(),
        args.tag,
        args.repo,
        write_manifest=args.write_manifest,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
