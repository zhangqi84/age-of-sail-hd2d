"""开源分支（oss/main）与公开仓库（age-of-sail-hd2d）的统一策略声明。

未来每次从私有主线 main 合并更新到 oss/main 后，均以本文件的规则作为唯一真理源，
驱动同步清理（sync_from_main.py）、红线审计（audit.py）与发布拆包（export_public.py）。
"""

from pathlib import PurePosixPath

PUBLIC_REPO_SLUG = "age-of-sail-hd2d"
ASSETS_MANIFEST = "content/assets-manifest.json"

# P0：绝不可进入开源分支或公开仓库的版权受限音频及派生索引
FORBIDDEN_FILES = (
    "content/music/remaster/orig_empty_eyes.ogg",
    *(f"content/music/remaster/track_{i:02d}.ogg" for i in range(22)),
    "content/music/remaster/story_joao_opening.ogg",
    "content/art/shared/title/opening_music.ogg",
    "content/art/shared/title/opening_music.ogg.import",
    *(f"content/audio/sfx/sfx_{i}.ogg" for i in range(8)),
    "content/audio/sfx/index.json",
)

# P1：不应进入开源分支或公开仓库的内部开发、原型、交接与私有目录
FORBIDDEN_PREFIXES = (
    "art_source/",
    "prototypes/",
    ".claude/",
    "CLAUDE.md",
    "AGENTS.md",
    "docs/handover-",
    "docs/collaboration/",
    "docs/validation/",
    "docs/research/",
    "docs/research-gap-closure-2026-10-15.md",
    "docs/lisbon_placeholder_v1.png",
    "docs/reports/",
    "docs/superpowers/",
    "tools/tests/test_source_packs.py",
)

# 禁止出现在公开仓库文本中的个人路径与高危引用（audit.py 自身与 policy.py 除外）
FORBIDDEN_TEXT_PATTERNS = (
    r"/Users/zhangqi",
    r"/Volumes/Game-Workspace",
    r"/Volumes/Mac-Offload",
    r"orig_empty_eyes",
    r"ORIG:empty_eyes",
)

# 公开仓库（零 LFS）改由 GitHub Releases 资产包分发的大体积二进制后缀
RELEASE_BINARY_SUFFIXES = frozenset(
    {
        ".png",
        ".webp",
        ".jpg",
        ".jpeg",
        ".ogv",
        ".ogg",
        ".nkp",
        ".glb",
        ".gltf",
        ".otf",
        ".ttf",
        ".woff2",
        ".bin",
    }
)

# 拆分为 2 个严格 <= 2 GB 的 GitHub Releases 资产包
ASSET_PACKS = (
    {
        "name": "assets-hd2d",
        "filename": "assets-hd2d.zip",
        "description": "HD-2D 城市/海上/海战/单挑 3D 与精灵美术资产（content/art/hd2d/）",
        "prefixes": ("content/art/hd2d/",),
    },
    {
        "name": "assets-shared",
        "filename": "assets-shared.zip",
        "description": "共享界面/立绘/设施/结局/片头视频、HD 字库与 11 首纯原创配乐",
        "prefixes": (
            "content/art/shared/",
            "content/fonts/",
            "content/music/remaster/",
        ),
    },
)


def is_forbidden_path(rel_posix: str) -> bool:
    if rel_posix in FORBIDDEN_FILES:
        return True
    for prefix in FORBIDDEN_PREFIXES:
        if prefix.endswith("/"):
            if rel_posix.startswith(prefix) or rel_posix + "/" == prefix:
                return True
        elif prefix.endswith("-"):
            if rel_posix.startswith(prefix):
                return True
        elif rel_posix == prefix:
            return True
    return False


def classify_release_asset(rel_posix: str) -> str | None:
    """判断某个仓库内文件路径是否应打入 GitHub Releases 资产包（公开仓零 LFS）。"""
    path = PurePosixPath(rel_posix)
    if path.name in (".gdignore", "README.md") or path.suffix.lower() in (
        ".json",
        ".txt",
        ".md",
        ".uid",
        ".import",
    ):
        return None
    # content/art/hd2d/sea/chunks/** 下含无后缀二进制区块文件，整体打入 assets-hd2d
    if rel_posix.startswith("content/art/hd2d/sea/chunks/"):
        return "assets-hd2d"
    if path.suffix.lower() not in RELEASE_BINARY_SUFFIXES:
        return None
    for pack in ASSET_PACKS:
        if any(rel_posix.startswith(prefix) for prefix in pack["prefixes"]):
            return pack["name"]
    return None
