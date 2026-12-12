"""一键拉取并校验 GitHub Releases 上的 HD-2D 新制美术与原创配乐资产包（纯标准库，零 LFS）。

用法：
    python3 tools/fetch_assets.py                          # 从 GitHub Releases 自动下载并解压到 content/
    python3 tools/fetch_assets.py --local-dir ./releases   # 从本地已下载的 zip 目录校验并解压
    python3 tools/fetch_assets.py --base-url https://mirror.example.com/releases
"""

import argparse
import hashlib
import json
import sys
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
MANIFEST_REL = Path("content/assets-manifest.json")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def safe_extract(zip_path: Path, dest_root: Path) -> int:
    """防路径穿越安全解压：仅允许写入 content/ 内部相对路径。"""
    resolved_root = dest_root.resolve()
    count = 0
    with zipfile.ZipFile(zip_path, "r") as zf:
        for info in zf.infolist():
            if info.is_dir():
                continue
            rel = PurePosixPath(info.filename)
            if (
                rel.is_absolute()
                or ".." in rel.parts
                or not rel.parts
                or rel.parts[0] != "content"
            ):
                raise ValueError(
                    f"非法压缩包路径（仅允许 content/ 内）：{info.filename}"
                )
            target = (resolved_root / rel.as_posix()).resolve()
            if not target.is_relative_to(resolved_root / "content"):
                raise ValueError(f"路径越界：{info.filename}")
            target.parent.mkdir(parents=True, exist_ok=True)
            with zf.open(info, "r") as src, target.open("wb") as dst:
                while chunk := src.read(1024 * 1024):
                    dst.write(chunk)
            count += 1
    return count


def download_file(url: str, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + ".part")
    req = urllib.request.Request(
        url, headers={"User-Agent": "age-of-sail-hd2d-fetch-assets/1.0"}
    )
    print(f"正在下载：{url}")
    with urllib.request.urlopen(req) as resp, tmp.open("wb") as out:
        total = int(resp.headers.get("Content-Length") or 0)
        done = 0
        while chunk := resp.read(1024 * 1024):
            out.write(chunk)
            done += len(chunk)
            if total > 0:
                pct = done * 100.0 / total
                print(
                    f"\r  进度：{done / (1024**2):.1f} / {total / (1024**2):.1f} MiB ({pct:.1f}%)",
                    end="",
                    flush=True,
                )
        if total > 0:
            print()
    tmp.replace(dest)


def fetch(
    root: Path,
    manifest_path: Path | None = None,
    local_dir: Path | None = None,
    base_url: str | None = None,
    cache_dir: Path | None = None,
    verify_only: bool = False,
) -> dict[str, int]:
    manifest_file = manifest_path or (root / MANIFEST_REL)
    if not manifest_file.is_file():
        raise FileNotFoundError(f"缺少资产包清单：{manifest_file}")
    manifest = json.loads(manifest_file.read_text(encoding="utf-8"))
    packs = manifest.get("packs", [])
    if not packs:
        raise ValueError("资产包清单 packs 为空")

    work_cache = cache_dir or (root / "build/release-assets-cache")
    extracted: dict[str, int] = {}

    for pack in packs:
        filename = pack["filename"]
        expected_sha = pack["sha256"]
        if local_dir is not None:
            archive = local_dir / filename
            if not archive.is_file():
                raise FileNotFoundError(f"本地目录缺少资产包：{archive}")
        else:
            archive = work_cache / filename
            need_download = True
            if archive.is_file() and sha256_file(archive) == expected_sha:
                print(f"命中已校验缓存：{archive}")
                need_download = False
            if need_download:
                url = f"{base_url.rstrip('/')}/{filename}" if base_url else pack["url"]
                download_file(url, archive)

        actual_sha = sha256_file(archive)
        if actual_sha != expected_sha:
            raise ValueError(
                f"资产包 {filename} SHA256 校验失败：期望 {expected_sha}，实际 {actual_sha}"
            )
        print(f"SHA256 校验通过：{filename} ({actual_sha[:16]}...)")
        if not verify_only:
            count = safe_extract(archive, root)
            extracted[filename] = count
            print(f"已解压 {count} 个文件到 {root / 'content'}")
    return extracted


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root", type=Path, default=ROOT, help="项目根目录（默认脚本所在仓库根）"
    )
    parser.add_argument(
        "--manifest",
        type=Path,
        help="资产包清单路径（默认 content/assets-manifest.json）",
    )
    parser.add_argument(
        "--local-dir", type=Path, help="从本地目录读取已下载的 Release 压缩包，不联网"
    )
    parser.add_argument(
        "--base-url", help="自定义下载基址（例如镜像站点，末尾自动拼接资产包文件名）"
    )
    parser.add_argument(
        "--cache-dir", type=Path, help="下载缓存目录（默认 build/release-assets-cache）"
    )
    parser.add_argument(
        "--verify-only", action="store_true", help="仅校验资产包 SHA256，不解压"
    )
    args = parser.parse_args()
    try:
        fetch(
            args.root.resolve(),
            manifest_path=args.manifest.resolve() if args.manifest else None,
            local_dir=args.local_dir.resolve() if args.local_dir else None,
            base_url=args.base_url,
            cache_dir=args.cache_dir.resolve() if args.cache_dir else None,
            verify_only=args.verify_only,
        )
    except (OSError, ValueError) as exc:
        print(f"失败：{exc}", file=sys.stderr)
        return 1
    print("全部资产包就绪！")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
