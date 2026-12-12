"""从 oss/main 一键导出零 LFS、单次 Orphan 初始提交的公开 GitHub 仓库与 Release 资产包。

用法：
    python3 tools/oss/export_public.py \
        --public-dir /path/to/age-of-sail-hd2d \
        --release-dir /path/to/releases \
        --tag v0.9.0-oss \
        --repo zhangqi84/age-of-sail-hd2d
"""

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.oss.audit import audit  # noqa: E402
from tools.oss.pack_assets import build_packs  # noqa: E402
from tools.oss.policy import (  # noqa: E402
    ASSETS_MANIFEST,
    PUBLIC_REPO_SLUG,
    classify_release_asset,
    is_forbidden_path,
)

PUBLIC_GITATTRIBUTES = """# 文本统一 LF，零 Git LFS 依赖（大体积美术/字库/原创音乐通过 GitHub Releases 资产包分发）。
* text=auto eol=lf
*.png binary
*.jpg binary
*.jpeg binary
*.webp binary
*.ogg binary
*.ogv binary
*.wav binary
*.mp3 binary
*.zip binary
*.bin binary
*.nkp binary
*.glb binary
*.exe binary
*.dll binary
*.ttf binary
*.otf binary
*.woff2 binary
*.iss -text
"""

PUBLIC_GITIGNORE_APPEND = """
# 开源公开仓零 LFS：以下大体积新制资产由 tools/fetch_assets.py 从 GitHub Releases 拉取解压，不纳入 Git 跟踪
content/art/hd2d/**/*.png
content/art/hd2d/**/*.webp
content/art/hd2d/**/*.nkp
content/art/hd2d/**/*.glb
content/art/hd2d/**/*.bin
content/art/hd2d/sea/chunks/**
content/art/shared/**/*.png
content/art/shared/**/*.webp
content/art/shared/**/*.ogv
content/art/shared/**/*.nkp
content/fonts/**/*.otf
content/fonts/**/*.ttf
content/fonts/**/*.woff2
content/music/remaster/*.ogg
"""


def export_public(
    root: Path,
    public_dir: Path,
    release_dir: Path,
    tag: str,
    repo_slug: str,
    commit_message: str,
    write_manifest_back: bool = False,
) -> None:
    # 1. 先审计源 oss/main 分支
    source_errors = audit(root, public_mode=False)
    if source_errors:
        raise RuntimeError("源分支审计未通过，拒绝导出：\n" + "\n".join(source_errors))

    # 2. 打包 2 个 <= 2 GB 的 GitHub Releases 资产包
    build_packs(
        root,
        release_dir,
        tag=tag,
        repo_slug=repo_slug,
        write_manifest=write_manifest_back,
    )

    # 3. 准备干净的公开仓库输出目录
    if public_dir.exists():
        shutil.rmtree(public_dir)
    public_dir.mkdir(parents=True, exist_ok=True)

    copied = 0
    skipped_assets = 0
    tracked = subprocess.run(
        ["git", "ls-files"],
        cwd=root,
        capture_output=True,
        text=True,
        check=True,
    ).stdout.splitlines()
    for rel in sorted(set(tracked)):
        if is_forbidden_path(rel):
            raise RuntimeError(f"检测到违禁文件：{rel}")
        if classify_release_asset(rel) is not None:
            skipped_assets += 1
            continue
        src = root / rel
        if not src.is_file():
            continue
        dst = public_dir / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        copied += 1

    # 写入刚刚生成的 assets-manifest.json
    manifest_dst = public_dir / ASSETS_MANIFEST
    manifest_dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(release_dir / "assets-manifest.json", manifest_dst)

    # 写入零 LFS 的 .gitattributes 和补充忽略规则的 .gitignore
    (public_dir / ".gitattributes").write_text(PUBLIC_GITATTRIBUTES, encoding="utf-8")
    gitignore_path = public_dir / ".gitignore"
    base_gitignore = (
        gitignore_path.read_text(encoding="utf-8").rstrip("\n")
        if gitignore_path.is_file()
        else ""
    )
    if "tools/fetch_assets.py" not in base_gitignore:
        gitignore_path.write_text(
            base_gitignore + "\n" + PUBLIC_GITIGNORE_APPEND.lstrip("\n"),
            encoding="utf-8",
        )

    # 4. 严格公开仓审计（零 LFS、无违禁音频、无 Release 二进制残留、协议齐全）
    public_errors = audit(public_dir, public_mode=True)
    if public_errors:
        raise RuntimeError("公开导出仓严格审计失败：\n" + "\n".join(public_errors))

    # 5. 初始化全新 Orphan 单次提交 Git 仓库（零私有历史，不配置 remote，绝不自动 push）
    subprocess.run(["git", "init", "-b", "main"], cwd=public_dir, check=True)
    subprocess.run(["git", "add", "-A"], cwd=public_dir, check=True)
    subprocess.run(
        ["git", "commit", "-m", commit_message],
        cwd=public_dir,
        check=True,
    )
    print(
        f"公开仓导出完成：{public_dir}（纳入 {copied} 个仓库文件，剥离 {skipped_assets} 个 Release 资产包文件）"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[2],
        help="oss/main 仓库根目录",
    )
    parser.add_argument(
        "--public-dir", type=Path, required=True, help="公开仓库导出路径"
    )
    parser.add_argument(
        "--release-dir", type=Path, required=True, help="Release 资产包输出路径"
    )
    parser.add_argument("--tag", default="v0.9.0-oss", help="GitHub Release 标签名")
    parser.add_argument(
        "--repo",
        default=f"zhangqi84/{PUBLIC_REPO_SLUG}",
        help="公开仓库 owner/repo",
    )
    parser.add_argument(
        "--message",
        default="Initial open-source release (v0.9.0-oss)",
        help="Orphan 初始提交说明",
    )
    parser.add_argument(
        "--write-manifest-back",
        action="store_true",
        help="将生成的 content/assets-manifest.json 同步写回 oss/main",
    )
    args = parser.parse_args()
    export_public(
        args.root.resolve(),
        args.public_dir.resolve(),
        args.release_dir.resolve(),
        tag=args.tag,
        repo_slug=args.repo,
        commit_message=args.message,
        write_manifest_back=args.write_manifest_back,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
