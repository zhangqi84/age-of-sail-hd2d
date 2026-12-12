"""CI：确认字体、美术、交响音乐是实际文件，而不是 LFS 指针。

字体按 source.json、交响音乐按 index.json 核对 SHA256；音乐另核采样格式、
结束帧与循环边界；content/art 下的每个文件都不能是指针。
只用标准库，在安装依赖之前运行。
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import sys

POINTER = b"version https://git-lfs"
FONT_ROOTS = (
    Path("content/fonts/fusion_pixel"),
    Path("content/fonts/hd_sans"),
    Path("content/fonts/hd_serif"),
)
ART_ROOT = Path("content/art")


def check(root: Path) -> list[str]:
    # CI 既支持模块入口，也支持直接运行脚本。
    if __package__ in (None, ""):
        sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
    from tools.content.music_remaster import validate_remaster

    errors: list[str] = []
    try:
        validate_remaster(root)
    except (ValueError, OSError, KeyError, TypeError) as error:
        errors.append("交响音乐校验失败：" + str(error))
    for font_root in FONT_ROOTS:
        source = json.loads(
            (root / font_root / "source.json").read_text(encoding="utf-8")
        )
        fonts = [row for row in source["files"] if row["file"].endswith(".otf")]
        if not fonts:
            errors.append(f"字体来源清单为空: {font_root}")
        for row in fonts:
            path = root / font_root / row["file"]
            content = path.read_bytes()
            if content.startswith(POINTER):
                errors.append(f"字体仍是 LFS 指针: {path}")
            elif hashlib.sha256(content).hexdigest() != row["sha256"]:
                errors.append(f"字体 SHA256 不符: {path}")
    art = [path for path in sorted((root / ART_ROOT).rglob("*")) if path.is_file()]
    if not any(path.suffix == ".png" for path in art):
        errors.append(f"{ART_ROOT} 下没有 PNG，LFS 拉取范围可能有误")
    for path in art:
        with path.open("rb") as handle:
            if handle.read(len(POINTER)) == POINTER:
                errors.append(f"美术仍是 LFS 指针: {path}")
    return errors


def main() -> int:
    errors = check(Path.cwd())
    for error in errors[:20]:
        print(error, file=sys.stderr)
    if errors:
        print(f"共 {len(errors)} 处问题", file=sys.stderr)
        return 1
    print("字体、美术与交响音乐均为实际文件；字体与音乐的来源 SHA 已核对")
    return 0


if __name__ == "__main__":
    sys.exit(main())
