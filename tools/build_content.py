"""K03：经 SHA 校验的离线内容流水线，仅写项目 build/ 与 data/。"""

import sys
from pathlib import Path

# 在导入任何要求新语法或新标准库的步骤前给出明确错误。
if sys.version_info < (3, 11):
    raise SystemExit("需要 Python 3.11 或更高版本")

import argparse
import json

from jsonschema.exceptions import ValidationError

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from tools.content.state_tables import build_initial, build_tables
from tools.content.facilities import build_facilities
from tools.content.navigation import build_navigation
from tools.content.world import build_world
from tools.content.maps import build_maps
from tools.content.images import build_images
from tools.content.font import build_font
from tools.content.text import build_text
from tools.content.ending import build_ending
from tools.content.music import build_music
from tools.content.sfx import build_sfx
from tools.content.manifest import finalize, refresh_manifest
from tools.story.convert_snr import build_story
from tools.content.packs import build_packs

if __package__:
    from .content.ls_step import build_ls, verify_member  # noqa: F401
    from .content.sources import check_hashes  # noqa: F401
else:
    from content.ls_step import build_ls, verify_member  # noqa: F401
    from content.sources import check_hashes  # noqa: F401

REPO = Path(__file__).resolve().parents[1]
STEPS = {
    "ls": build_ls,
    "tables": build_tables,
    "initial": build_initial,
    "maps": build_maps,
    "images": build_images,
    "font": build_font,
    "text": build_text,
    "ending": build_ending,
    "music": build_music,
    "sfx": build_sfx,
    "story": build_story,
    "packs": build_packs,
}


def build(project: Path, original: Path, research: Path, verify: bool) -> dict:
    """保留 T4 调用入口，内部交给独立步骤。"""
    return build_ls(project, original, research, verify, REPO)


ALL_STEPS = (
    "ls",
    "tables",
    "initial",
    "maps",
    "images",
    "font",
    "text",
    "ending",
    "music",
    "sfx",
    "story",
    "packs",
)


def run_steps(
    names: str,
    project: Path,
    original: Path | None,
    research: Path | None,
    verify: bool,
    packs: Path | None = None,
) -> dict:
    selected = list(ALL_STEPS) if names.strip().lower() == "all" else names.split(",")
    if len(set(selected)) != len(selected) or any(
        name not in STEPS for name in selected
    ):
        raise ValueError("未知或重复步骤：" + names)
    if selected != ["sfx"] and original is None:
        raise ValueError(
            "只有单独sfx步骤可省略--original；其余步骤必须提供正版DOS原件目录"
        )
    reports = {}
    for name in selected:
        reports[name] = (
            build_packs(project, original, research, verify, REPO, packs)
            if name == "packs"
            else STEPS[name](project, original, research, verify, REPO)
        )
        if name == "tables":
            reports[name]["sources"].update(
                build_facilities(project, original, research, REPO)
            )
            reports[name]["sources"].update(
                build_navigation(project, original, research, REPO)
            )
            reports[name]["sources"].update(
                build_world(project, original, research, REPO)
            )
        reports[name]["verification_status"] = (
            "已核验" if reports[name].get("verified") else "未核验"
        )
        if reports[name].get("errors", reports[name].get("exceptions")):
            break
    if (
        "initial" in reports
        and len(reports) == len(selected)
        and not any(r.get("errors", r.get("exceptions")) for r in reports.values())
    ):
        reports["manifest"] = finalize(project, REPO, reports)
    elif (
        len(reports) == len(selected)
        and not any(r.get("errors", r.get("exceptions")) for r in reports.values())
        and (project.resolve() / "data/manifest.json").is_file()
    ):
        refreshed = refresh_manifest(project)
        if refreshed is not None:
            reports["manifest"] = refreshed
    return reports


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, required=True)
    parser.add_argument("--original", type=Path, help="DOS原件目录；单独sfx步骤可省略")
    parser.add_argument(
        "--research",
        type=Path,
        help="可选：私有研究 exports 目录；省略时使用仓库内置纯技术规格（tools/content/specs/）完成开源本地构建",
    )
    parser.add_argument(
        "--only",
        default="all",
        help="逗号分隔的步骤名称，或使用 all 运行完整 12 步（默认 all）",
    )
    parser.add_argument("--verify", action="store_true")
    parser.add_argument("--packs", type=Path, default=REPO / "content/packs")
    args = parser.parse_args()
    try:
        reports = run_steps(
            args.only,
            args.project,
            args.original,
            args.research,
            args.verify,
            args.packs,
        )
    except (OSError, ValueError, KeyError, ValidationError) as exc:
        parser.exit(1, f"失败：{exc}\n")
    report_path = args.project / "build" / "content-report.json"
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(
        json.dumps(reports, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    summary = {
        name: {
            key: value
            for key, value in report.items()
            if key
            in (
                "verified",
                "counts",
                "data_version",
                "tables",
                "verification_status",
                "build_mode",
            )
        }
        for name, report in reports.items()
    }
    for name, report in reports.items():
        summary[name]["exception_count"] = len(report.get("exceptions", []))
        summary[name]["error_count"] = len(report.get("errors", []))
    print(
        json.dumps({"steps": summary, "report": str(report_path)}, ensure_ascii=False)
    )
    return (
        1
        if any(
            report.get("errors", report.get("exceptions"))
            for report in reports.values()
        )
        else 0
    )


if __name__ == "__main__":
    raise SystemExit(main())
