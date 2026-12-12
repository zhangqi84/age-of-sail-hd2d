"""导出前校验完整内容；Godot日志错误也视为失败，不发布损坏包。

#229：默认调试导出（保留忠实2D所需的原版图像）；--release 为发布导出，导出插件排除
data/images/ 与 data/maps/ 下的 PNG 并打开 ArtResolver 严格模式。--pack-only 只导出数据包
（.pck/.zip），不需要导出模板，也不涉及签名。--check-art 在导出后用
tools/art/export_check.py 检查产物里的美术载荷。
--release 另核对默认语言（简体）文本：审校全部 approved、没有过期批次、界面包里没有
未绑定原文的占位条目（K04 §4、docs/text/review.md），兜底键只警告；--allow-text-gaps 只把这些问题降为警告，
供内部测试包用。
Windows、macOS 预设按资源打包设计 §5.3 分包：导出后另打 art.pck、audio.pck，放在基础包旁
（macOS 在 .app 的 Contents/Resources）；--pack-only 同样打出这两个包。
数据按类别打成 .nkp 进包（docs/architecture/nkp-format.md）：导出前把 tables、events、maps、
images 重新打包到临时目录，经环境变量 NK2_EXPORT_DATA_PACKS 交给导出插件，散放文件不再进包；
发布导出不出 images 包，maps 包去掉原版图块 PNG。
完整导出（非 --pack-only）后，把第三方清单、许可全文与引擎许可放到产物旁的 licenses/；
桌面预设另把未签名应用的打开说明（tools/export/how_to_open/）放到产物旁的 how-to-open.txt。
"""

import argparse
import hashlib
import json
from pathlib import Path
import os
import shutil
import subprocess
import tempfile

try:
    from tools.art import export_check
    from tools.export import build_notices
    from tools.pack import pack_data
except ModuleNotFoundError:  # 以脚本运行时 sys.path[0] 是 tools/
    from art import export_check
    from export import build_notices
    from pack import pack_data


def verify_data(project: Path, *, allow_synthetic: bool = False) -> None:
    root = (project / "data").resolve()
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    if manifest.get("synthetic") and not allow_synthetic:
        raise ValueError("合成内容仅允许显式 --allow-synthetic 的测试导出")
    if not manifest.get("verified") or not manifest.get("files"):
        raise ValueError("内容清单未验证或为空")
    # 数据按类别打成 .nkp（tools/pack/pack_data.py）后，清单里的路径由包提供，逐条按包内原文核对。
    packed = pack_data.packed_files(root)
    if packed:
        pack_data.check(root)
    for row in manifest["files"]:
        path = (root / row["path"]).resolve()
        if not path.is_relative_to(root):
            raise ValueError("内容路径缺失或越界: " + row["path"])
        if row["path"] in packed:
            content = pack_data.read_bytes(root, row["path"], packed)
        elif path.is_file():
            content = path.read_bytes()
        else:
            raise ValueError("内容路径缺失或越界: " + row["path"])
        if hashlib.sha256(content).hexdigest() != row["sha256"]:
            raise ValueError("内容SHA不符: " + row["path"])


# 发布包的默认语言；界面包与剧情改写包按构建合并后的审校标记检查。
TEXT_LOCALE = "zh_hans"
TEXT_PACKS = ("ui", "story_modern")
# 兜底键：只在遇到未登记的消息号时才出现（各自先发 *_missing 诊断），不是流程直接引用的文案。
# 发布时不拦，只警告并列出（主导 2026-10-23 定）。对应 city_text.gd、combat_text.gd、
# facility_text.gd、task_ui.gd 的 message()/text() 回落分支。
FALLBACK_KEYS = frozenset(
    ("ui:city.message", "ui:combat.message", "ui:facility.message", "ui:story.message")
)


def _unbound(root: Path) -> list[str]:
    keys = []
    for pack in TEXT_PACKS:
        path = root / pack / (TEXT_LOCALE + ".json")
        if not path.is_file():
            continue
        entries = json.loads(path.read_text(encoding="utf-8"))["entries"]
        keys += [
            key
            for key, entry in entries.items()
            if entry.get("binding_status") == "unbound"
        ]
    return sorted(keys)


def fallback_placeholders(project: Path) -> list[str]:
    """包里仍有的兜底占位键；只警告，不拦发布。"""
    root = (project / "data/text").resolve()
    return [key for key in _unbound(root) if key in FALLBACK_KEYS]


def text_gaps(project: Path) -> list[str]:
    """默认语言文本不满足发布要求的问题；空列表表示可以发布。"""
    root = (project / "data/text").resolve()
    index = json.loads((root / "index.json").read_text(encoding="utf-8"))
    review = index.get("counts", {}).get("review")
    if not review:
        return ["data/text/index.json 缺少 counts.review，内容构建未合并审校记录"]
    gaps = []
    if review.get("machine", 0):
        gaps.append("简体有 %d 条未审校（machine）" % review["machine"])
    for field in ("stale", "misfiled", "outdated_batches"):
        if review.get(field):
            gaps.append("审校 %s：%s" % (field, ", ".join(map(str, review[field]))))
    if review.get("unbatched", 0):
        gaps.append("简体有 %d 条没有分入审校批次" % review["unbatched"])
    unbound = [key for key in _unbound(root) if key not in FALLBACK_KEYS]
    if unbound:
        gaps.append("%d 条未绑定原文的占位：%s" % (len(unbound), ", ".join(unbound)))
    return gaps


def verify_text(project: Path, *, allow_gaps: bool = False) -> None:
    fallback = fallback_placeholders(project)
    if fallback:
        print(
            "WARNING: 发布包仍有 %d 个兜底占位键（遇到未登记消息号才出现，不拦发布）：%s"
            % (len(fallback), ", ".join(fallback))
        )
    gaps = text_gaps(project)
    if not gaps:
        return
    if not allow_gaps:
        raise ValueError("发布文本未达标：\n- " + "\n- ".join(gaps))
    for gap in gaps:
        print("WARNING: 发布文本未达标（--allow-text-gaps）：" + gap)


# 首发不签名（用户 2026-10-21 决定）：随包附上各平台“如何打开未签名应用”的说明。
HOW_TO_OPEN = {"macOS": "macos.txt", "Windows Desktop": "windows.txt"}


def copy_how_to_open(preset: str, output: Path) -> Path | None:
    name = HOW_TO_OPEN.get(preset)
    if name is None:
        return None
    target = output.parent / "how-to-open.txt"
    shutil.copyfile(
        Path(__file__).resolve().parent / "export/how_to_open" / name, target
    )
    return target


## 资源打包设计 §5.3：这些预设带 split_packs 特性，美术、音频另打 art.pck、audio.pck。
SPLIT_PRESETS = ("Windows Desktop", "macOS")


def pack_dir(output: Path) -> Path:
    """分包放在基础包旁：macOS .app 在 Contents/Resources，其余在产物同一目录。"""
    if output.suffix == ".app":
        return output / "Contents/Resources"
    return output.parent


def split_command(godot: str, project: Path, output: Path) -> list[str]:
    return [
        godot,
        "--headless",
        "--path",
        str(project.resolve()),
        "-s",
        "res://tools/export/pack_tool.gd",
        "--",
        "split",
        "--out",
        str(pack_dir(output).resolve()),
    ]


# 导出插件（addons/raw_classic_export/raw_export.gd）从这个目录取数据包，与 PACKS_ENV 同名。
DATA_PACKS_ENV = "NK2_EXPORT_DATA_PACKS"


def stage_data_packs(project: Path, stage: Path, release: bool) -> list[dict]:
    """把工程数据目录按类别打成导出用的 .nkp；发布导出排除原版图（与导出插件同一规则）。"""
    exclude = export_check.is_classic_image if release else None
    return pack_data.pack_for_export(project / "data", stage, exclude)


def run_godot(command: list[str], env: dict[str, str] | None = None) -> None:
    """Godot 日志里的 ERROR 行也算失败，不发布损坏包。"""
    result = subprocess.run(
        command,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        encoding="utf-8",
        errors="replace",
    )
    print(result.stdout, end="")
    if (
        result.returncode
        or "ERROR:" in result.stdout
        or "SCRIPT ERROR:" in result.stdout
    ):
        raise SystemExit(result.returncode or 1)


def export_command(
    godot: str, project: Path, preset: str, output: Path, release: bool, pack_only: bool
) -> list[str]:
    """Godot 只有 --export-pack 一种只导出数据包的入口，它按发布模式导出；
    调试数据包要在 --export-debug 之后再给 --export-pack（实测 4.7.2）。"""
    command = [godot, "--headless", "--path", str(project.resolve())]
    target = [preset, str(output.resolve())]
    if release:
        command += ["--export-pack" if pack_only else "--export-release", *target]
    else:
        command += ["--export-debug", *target]
        if pack_only:
            command += ["--export-pack", *target]
    return command


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--preset", default="Windows Desktop")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--allow-synthetic", action="store_true")
    parser.add_argument(
        "--release", action="store_true", help="发布导出（排除原版图像）"
    )
    parser.add_argument(
        "--pack-only", action="store_true", help="只导出 .pck/.zip 数据包"
    )
    parser.add_argument("--check-art", action="store_true", help="导出后检查美术载荷")
    parser.add_argument(
        "--allow-text-gaps",
        action="store_true",
        help="发布导出时把未审校、未绑定的文本降为警告（只用于内部测试包）",
    )
    args = parser.parse_args()
    verify_data(args.project, allow_synthetic=args.allow_synthetic)
    if args.release:
        try:
            verify_text(args.project, allow_gaps=args.allow_text_gaps)
        except ValueError as error:
            raise SystemExit(str(error))
    if not build_notices.is_current(args.project):
        raise SystemExit(
            "THIRD_PARTY_LICENSES.txt 不是最新，先运行 tools/export/build_notices.py"
        )
    with tempfile.TemporaryDirectory(prefix="nk2-data-packs-") as stage:
        rows = stage_data_packs(args.project, Path(stage), args.release)
        print("NK2_DATA_PACKS " + " ".join(f"{r['file']}={r['entries']}" for r in rows))
        run_godot(
            export_command(
                args.godot,
                args.project,
                args.preset,
                args.output,
                args.release,
                args.pack_only,
            ),
            os.environ | {DATA_PACKS_ENV: stage},
        )
    if args.preset in SPLIT_PRESETS:
        run_godot(split_command(args.godot, args.project, args.output))
    if not args.pack_only:
        build_notices.package(args.godot, args.project, args.output.parent / "licenses")
        copy_how_to_open(args.preset, args.output)
    if args.check_art:
        mode = "release" if args.release else "debug"
        code = export_check.main(
            ["--export", str(args.output), "--mode", mode, "--root", str(args.project)]
        )
        if code:
            raise SystemExit(code)


if __name__ == "__main__":
    main()
