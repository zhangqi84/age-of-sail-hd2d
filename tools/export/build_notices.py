"""生成发布包与游戏内“许可证”页共用的第三方许可全文 THIRD_PARTY_LICENSES.txt。

清单与说明见根目录 THIRD_PARTY_NOTICES.md。本脚本只把仓库里已入库的许可原文按固定顺序
原样拼接，不改动其中任何字词；Godot 引擎及其内置组件的许可由引擎运行时 API 给出
（Engine.get_license_text/get_copyright_info/get_license_info），游戏内页面与
tools/export/dump_engine_licenses.gd 直接从所用引擎读取，不在此重复。

--check 只核对仓库里的文件是否与生成结果一致，供测试和导出前检查使用。
"""

import argparse
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = "THIRD_PARTY_LICENSES.txt"
# (标题, 用途, 许可原文路径)；顺序即输出顺序。
SOURCES: tuple[tuple[str, str, str], ...] = (
    (
        "MuseScore_General SoundFont v0.2 (MIT)",
        "交响改编背景音乐（content/music/remaster/）的渲染音色库",
        "content/music/remaster/licenses/musescore_general_license.md",
    ),
    (
        "Fusion Pixel Font 2026.10.16 (SIL OFL 1.1)",
        "像素界面与忠实 2D 视图的中文显示字库（content/fonts/fusion_pixel/）",
        "content/fonts/fusion_pixel/ofl.txt",
    ),
    (
        "Source Han Sans 思源黑体 2.005R 子集，改名 NK2 Han Sans SC/TC (SIL OFL 1.1)",
        "HD-2D 界面中文显示字库（content/fonts/hd_sans/）；按保留字体名 “Source” 条款改名",
        "content/fonts/hd_sans/ofl.txt",
    ),
    (
        "Source Han Serif 思源宋体 2.003R 子集，改名 NK2 Han Serif SC/TC (SIL OFL 1.1)",
        "羊皮纸类卡片（委托卡、短讯卡、大事卡）的中文显示字库（content/fonts/hd_serif/）；按保留字体名 “Source” 条款改名",
        "content/fonts/hd_serif/ofl.txt",
    ),
    (
        "Ark Pixel Font (SIL OFL 1.1)",
        "Fusion Pixel Font 的来源字库",
        "content/fonts/fusion_pixel/licenses/ark-pixel/ofl.txt",
    ),
    (
        "Cubic 11 / 俐方體11號 (SIL OFL 1.1)",
        "Fusion Pixel Font 的来源字库",
        "content/fonts/fusion_pixel/licenses/cubic-11/ofl.txt",
    ),
    (
        "Galmuri (SIL OFL 1.1)",
        "Fusion Pixel Font 的来源字库",
        "content/fonts/fusion_pixel/licenses/galmuri/license.txt",
    ),
)
RULE = "=" * 72


def render(root: Path = ROOT) -> str:
    parts = [
        "大航海时代Ⅱ RE 第三方许可全文",
        "",
        "本文件由 tools/export/build_notices.py 生成，逐字收录随游戏分发的第三方资源许可。",
        "资源清单与致谢见 THIRD_PARTY_NOTICES.md。Godot 引擎及其内置组件的许可见游戏内",
        "“帮助 → 许可证”页，或发布包中的 GODOT_LICENSES.txt。",
        "",
    ]
    for title, usage, path in SOURCES:
        text = (root / path).read_text(encoding="utf-8").replace("\r\n", "\n")
        parts += [
            RULE,
            title,
            "用途：" + usage,
            "原文：" + path,
            RULE,
            "",
            text.rstrip("\n"),
            "",
        ]
    return "\n".join(parts) + "\n"


def is_current(root: Path = ROOT) -> bool:
    target = root / OUTPUT
    return target.is_file() and target.read_text(encoding="utf-8") == render(root)


def package(godot: str, project: Path, destination: Path) -> list[Path]:
    """把清单、许可全文和所用引擎的许可声明放进发布包旁的 licenses/ 目录。"""
    destination.mkdir(parents=True, exist_ok=True)
    written = []
    for name in ("THIRD_PARTY_NOTICES.md", OUTPUT):
        written.append(Path(shutil.copyfile(project / name, destination / name)))
    engine = destination / "GODOT_LICENSES.txt"
    subprocess.run(
        [
            godot,
            "--headless",
            "--path",
            str(project.resolve()),
            "--script",
            "res://tools/export/dump_engine_licenses.gd",
            "--",
            str(engine.resolve()),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
    )
    if not engine.is_file() or engine.stat().st_size == 0:
        raise RuntimeError("未能写出 GODOT_LICENSES.txt")
    written.append(engine)
    return written


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--check", action="store_true", help="只核对，不写文件")
    args = parser.parse_args(argv)
    if args.check:
        if not is_current(args.root):
            print(
                OUTPUT
                + " 与许可原文不一致，请运行 python tools/export/build_notices.py"
            )
            return 1
        return 0
    (args.root / OUTPUT).write_text(render(args.root), encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
