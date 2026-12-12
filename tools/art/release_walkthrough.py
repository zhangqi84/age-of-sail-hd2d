"""M7-17：发布严格模式全阶段走查，逐项列出缺失素材。

在源码工程里用 NEWKOUKAI2_VIEWS=release 跑场景（ScenarioViewHarness 打开 ArtResolver 严格模式，
视图恒为 HD-2D），覆盖港口、海上（自然切片）、海战、单挑（构造场景）。每个场景收集：
- SCENARIO_ART_STRICT：严格模式下解析不到的现代素材（art.strict_missing）；
- SCENARIO_VIEW_GAPS：HD-2D 占位（灰盒、剪影，只记 warn）和缺 HD-2D 场景的阶段；
- SCENARIO_VIEWS：实际实例化的视图脚本，确认没有走 classic。
剧情演出与结局不经场景夹具，另用 tests/art/release_story_ending_walk.gd 装配真实 GameMain，
播放回想画廊的全部剧情事件与六主线、退休、授爵结局，收集严格缺图。
再并上 tools/art/coverage.py 的需求清单缺失项，输出 JSON 与 Markdown。

占位诊断按占位键在一个进程里只记一次，所以每个场景单独起一个 Godot 进程。

用法：
    python tools/art/release_walkthrough.py --data <内容目录> --out <目录> [--godot godot]
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
SCENARIOS = (
    ("port_sea", "tests/scenarios/joao_e2e_save_load_no_battle.json"),
    ("battle", "tests/scenarios/joao_constructed_battle.json"),
    ("duel", "tests/scenarios/joao_constructed_duel.json"),
)
MARKERS = ("SCENARIO_ART_STRICT ", "SCENARIO_VIEW_GAPS ", "SCENARIO_VIEWS ")
STORY_ENDING_SCRIPT = "res://tests/art/release_story_ending_walk.gd"
STORY_ENDING_MARKER = "RELEASE_STORY_ENDING_MISSING "


def parse_log(text: str) -> dict:
    """取三类标记行；同一标记出现多次时取最后一次。"""
    result: dict = {"strict": None, "gaps": None, "views": None}
    keys = dict(zip(MARKERS, ("strict", "gaps", "views")))
    for line in text.splitlines():
        for marker, key in keys.items():
            if line.startswith(marker):
                result[key] = json.loads(line[len(marker) :])
    return result


def classic_views(views: list[str] | None) -> list[str]:
    return [path for path in views or [] if "/views/classic/" in path]


def parse_story_ending(text: str) -> list | None:
    """取剧情与结局走查的缺图列表；没有标记行（脚本没跑完）返回 None。"""
    result = None
    for line in text.splitlines():
        if line.startswith(STORY_ENDING_MARKER):
            result = json.loads(line[len(STORY_ENDING_MARKER) :])
    return result


def run_story_ending(godot: str, data: Path, out: Path) -> dict:
    detail = out / "story_ending.json"
    command = [
        godot,
        "--headless",
        "--path",
        str(ROOT),
        "--script",
        STORY_ENDING_SCRIPT,
        "--",
        "--data",
        str(data),
        "--out",
        str(detail),
    ]
    result = subprocess.run(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        encoding="utf-8",
        errors="replace",
    )
    (out / "story_ending.log").write_text(result.stdout, encoding="utf-8")
    row: dict = {
        "code": result.returncode,
        "missing": parse_story_ending(result.stdout),
    }
    if detail.exists():
        report = json.loads(detail.read_text(encoding="utf-8"))
        row["story"] = report.get("story", [])
        row["endings"] = report.get("endings", [])
    return row


def run_scenario(godot: str, data: Path, scenario: str, log: Path) -> tuple[int, dict]:
    env = dict(
        os.environ,
        NEWKOUKAI2_DATA=str(data),
        NEWKOUKAI2_VIEWS="release",
        NEWKOUKAI2_SCENARIO=str(ROOT / scenario),
    )
    command = [
        godot,
        "--headless",
        "--path",
        str(ROOT),
        "-s",
        "tests/scenarios/scenario_runner.gd",
    ]
    result = subprocess.run(
        command,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        encoding="utf-8",
        errors="replace",
    )
    log.write_text(result.stdout, encoding="utf-8")
    return result.returncode, parse_log(result.stdout)


def render(report: dict) -> str:
    lines = [
        "# 发布严格模式走查",
        "",
        "由 `tools/art/release_walkthrough.py` 生成。",
        "",
        "| 阶段 | 场景 | 退出码 | 严格缺图 | HD-2D 占位/缺场景 | 走了 classic 视图 |",
        "|---|---|---:|---:|---:|---|",
    ]
    for row in report["scenarios"]:
        lines.append(
            f"| {row['stage']} | `{Path(row['scenario']).name}` | {row['code']} | "
            f"{len(row['strict'] or [])} | {len(row['gaps'] or [])} | "
            f"{'、'.join(row['classic']) or '无'} |"
        )
    for row in report["scenarios"]:
        if row["strict"] or row["gaps"]:
            lines += ["", f"## {row['stage']}", ""]
            for item in row["strict"] or []:
                lines.append(f"- 严格缺图 `{item.get('id')}`：{item.get('reason')}")
            for item in row["gaps"] or []:
                lines.append(
                    f"- {item['code']}：`{json.dumps(item['data'], ensure_ascii=False)}`"
                )
    story_ending = report.get("story_ending")
    if story_ending:
        missing = story_ending.get("missing")
        lines += ["", "## 剧情演出与结局", ""]
        if missing is None:
            lines.append(
                f"走查没跑完（退出码 {story_ending['code']}），见 story_ending.log。"
            )
        else:
            lines.append(
                f"退出码 {story_ending['code']}；剧情事件 {len(story_ending.get('story', []))} 个、"
                f"结局 {len(story_ending.get('endings', []))} 种，严格缺图 {len(missing)} 项。"
            )
            for group in ("story", "endings"):
                for item in story_ending.get(group, []):
                    if item.get("missing"):
                        name = item.get("event") or item.get("ending")
                        ids = "、".join(f"`{row['id']}`" for row in item["missing"])
                        lines.append(f"- {name}：{ids}")
    coverage = report.get("coverage")
    if coverage:
        lines += ["", "## 需求清单缺失（coverage.py）", ""]
        lines.append(f"共缺 {len(coverage['missing'])} 项，按需求组：")
        lines.append("")
        lines.append("| 需求组 | 缺失 |")
        lines.append("|---|---:|")
        for group, count in sorted(
            coverage["by_group"].items(), key=lambda item: -item[1]
        ):
            lines.append(f"| {group} | {count} |")
    return "\n".join(lines) + "\n"


def coverage_summary(out: Path) -> dict | None:
    target = out / "coverage"
    target.mkdir(exist_ok=True)
    code = subprocess.run(
        [sys.executable, str(ROOT / "tools/art/coverage.py"), "--out", str(target)],
        stdout=subprocess.DEVNULL,
    ).returncode
    path = target / "art_coverage.json"
    if code or not path.exists():
        return None
    data = json.loads(path.read_text(encoding="utf-8"))
    by_group = {
        group: row["missing"] for group, row in data["groups"].items() if row["missing"]
    }
    return {"missing": data["missing"], "by_group": by_group}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args(argv)
    args.out.mkdir(parents=True, exist_ok=True)
    rows = []
    for stage, scenario in SCENARIOS:
        code, parsed = run_scenario(
            args.godot, args.data, scenario, args.out / f"{stage}.log"
        )
        rows.append(
            {
                "stage": stage,
                "scenario": scenario,
                "code": code,
                **parsed,
                "classic": classic_views(parsed["views"]),
            }
        )
    story_ending = run_story_ending(args.godot, args.data, args.out)
    report = {
        "scenarios": rows,
        "story_ending": story_ending,
        "coverage": coverage_summary(args.out),
    }
    (args.out / "release_walkthrough.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    (args.out / "release_walkthrough.md").write_text(render(report), encoding="utf-8")
    failed = any(row["code"] or row["classic"] for row in rows) or bool(
        story_ending["code"]
    )
    print(
        "RELEASE_WALKTHROUGH "
        + " ".join(
            f"{row['stage']}:code={row['code']},strict={len(row['strict'] or [])},"
            f"gaps={len(row['gaps'] or [])},classic={len(row['classic'])}"
            for row in rows
        )
        + f" story_ending:code={story_ending['code']},"
        + f"strict={len(story_ending['missing'] or [])}"
    )
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
