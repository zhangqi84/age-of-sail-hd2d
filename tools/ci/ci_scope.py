"""CI 范围判定：按事件和改动文件决定本次运行哪些作业。

只用标准库，CI 中在安装依赖之前运行。判定结果写入 GITHUB_OUTPUT，
原因写入 GITHUB_STEP_SUMMARY。拿不到改动列表时一律按“全部运行”处理，
宁可多跑，不可漏检。
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import os
from pathlib import Path
import re
import subprocess
import sys

# 不被任何代码、工具或测试读取的文件。只有改动全部落在这里时才跳过检查。
# docs/ 下被工具读取的文件（研究规格、acc-trace、data-fields、schemas、inputs）
# 不在此列，改动它们仍会运行检查。
INERT = (
    "art_source/**",
    "local/**",
    "README.md",
    "AGENTS.md",
    "CLAUDE.md",
    "docs/art/**",
    "docs/collaboration/**",
    "docs/validation/**",
    "docs/reports/**",
    "docs/product-decisions.md",
    "docs/direction-decisions.md",
    "docs/project-plan.md",
    "docs/*.png",
    "docs/architecture/modules/**",
    "docs/architecture/CHANGELOG.md",
    "docs/architecture/README.md",
    "docs/architecture/core-contracts.md",
    "docs/architecture/extensibility.md",
    "docs/architecture/hd2d.md",
    "docs/architecture/platforms.md",
    "docs/architecture/data-schema.md",
    "docs/architecture/story-ops.md",
)

# 直接影响导出或平台适配的文件：PR 上加跑 Windows 与 Android 导出。
EXPORT_RISK = (
    ".github/workflows/**",
    "project.godot",
    "export_presets.cfg",
    "default_bus_layout.tres",
    "icon.*",
    "addons/**",
    "game/platform/**",
    "tools/export_game.py",
    "tools/ci/**",
    "content/fonts/**",
    "**.import",
)
# addons/gut 是测试框架，不进导出包。
EXPORT_RISK_EXCLUDE = ("addons/gut/**",)

# macOS 运行器按 10 倍计费：PR 上只有改到这些 macOS 导出直接相关的文件才加跑；
# main 合并时改到任一 EXPORT_RISK 文件才加跑；发布标签和手动打包总是运行。
MACOS_RISK = (
    ".github/workflows/**",
    "project.godot",
    "export_presets.cfg",
    "tools/export_game.py",
    "tools/ci/prepare_godot.py",
    "tools/ci/smoke_export.py",
)

# main 合并后再加上运行时代码、素材和 LFS 规则：导出包里才会暴露的问题
# （例如只在导出后失效的图像读取）由这一层兜住。长期开着的 PR 的累计差异
# 常含 .gitattributes，放在 PR 层会让每次推送都导出。
EXPORT_MAIN_EXTRA = (
    ".gitattributes",
    "game/**",
    "content/**",
    "core/data/**",
    "tools/content/**",
)

EXPORT_CHOICES = ("none", "all")

# 桌面导出矩阵；由脚本输出，避免工作流里 include 追加出意外组合。
DESKTOP = {
    "windows": {
        "platform": "windows",
        "os": "windows-latest",
        "preset": "Windows Desktop",
        "output": "build/newkoukai2.exe",
    },
    "macos": {
        "platform": "macos",
        "os": "macos-latest",
        "preset": "macOS",
        "output": "build/newkoukai2.app",
    },
}


@dataclass(frozen=True)
class Scope:
    checks: bool
    export: bool  # Windows 与 Android 导出
    macos: bool
    reason: str

    def desktop(self) -> list[dict[str, str]]:
        names = (["windows"] if self.export else []) + (["macos"] if self.macos else [])
        return [DESKTOP[name] for name in names]


def _pattern(glob: str) -> re.Pattern[str]:
    """`*` 不跨目录，`**` 跨任意层目录。"""
    parts = re.split(r"(\*\*|\*)", glob)
    body = "".join(
        ".*" if part == "**" else "[^/]*" if part == "*" else re.escape(part)
        for part in parts
    )
    return re.compile(body)


def _match(path: str, patterns: tuple[str, ...]) -> bool:
    return any(_pattern(pattern).fullmatch(path) for pattern in patterns)


def is_inert(path: str) -> bool:
    return _match(path, INERT)


def is_export_risk(path: str) -> bool:
    return _match(path, EXPORT_RISK) and not _match(path, EXPORT_RISK_EXCLUDE)


def is_macos_risk(path: str) -> bool:
    return _match(path, MACOS_RISK)


def decide(
    event: str,
    ref: str,
    files: list[str] | None,
    *,
    draft: bool = False,
    export_input: str = "none",
) -> Scope:
    """files 为 None 表示拿不到改动列表。"""
    if event == "workflow_dispatch":
        if export_input not in EXPORT_CHOICES:
            raise ValueError(f"未知的导出选项：{export_input}")
        full = export_input == "all"
        return Scope(True, full, full, f"手动触发，导出={export_input}")
    if event == "push" and ref.startswith("refs/tags/v"):
        return Scope(True, True, True, "发布标签：全部检查与导出")
    if files is None:
        return Scope(True, True, True, "拿不到改动列表，全部运行")
    code = [path for path in files if not is_inert(path)]
    if not code:
        return Scope(
            False, False, False, f"只改了 {len(files)} 个文档或素材源文件，跳过检查"
        )
    if event == "pull_request":
        if draft:
            return Scope(
                False, False, False, "草稿 PR 不运行测试；转为待评审时会重新运行"
            )
        risky = [path for path in code if is_export_risk(path)]
        if not risky:
            return Scope(
                True,
                False,
                False,
                f"{len(code)} 个代码文件改动，运行静态检查与单元测试",
            )
        macos = any(is_macos_risk(path) for path in risky)
        return Scope(
            True,
            True,
            macos,
            f"改到导出相关文件（如 {risky[0]}），加跑导出"
            + ("（含 macOS）" if macos else "（macOS 留到 main）"),
        )
    if event == "push" and ref == "refs/heads/main":
        risky = [
            path
            for path in code
            if is_export_risk(path) or _match(path, EXPORT_MAIN_EXTRA)
        ]
        if not risky:
            return Scope(
                True, False, False, "main 合并只涉及核心逻辑、测试或工具，不导出"
            )
        # 运行时代码与素材的导出问题 Windows 同样能暴露；macOS 只在导出配置、
        # 平台代码或工作流改动时加跑，发布标签和手动打包总是全平台。
        macos = any(is_export_risk(path) for path in code)
        return Scope(
            True,
            True,
            macos,
            f"main 合并含运行时或导出改动（如 {risky[0]}）"
            + ("" if macos else "，macOS 留到发布标签或手动打包"),
        )
    return Scope(True, True, True, f"未预期的事件 {event} {ref}，全部运行")


def changed_files(base: str) -> list[str] | None:
    if not base or set(base) == {"0"}:
        return None
    if subprocess.run(
        ["git", "cat-file", "-e", f"{base}^{{commit}}"], check=False
    ).returncode:
        fetched = subprocess.run(
            ["git", "fetch", "--no-tags", "--depth=1", "origin", base], check=False
        )
        if fetched.returncode:
            return None
    result = subprocess.run(
        ["git", "diff", "--name-only", "--no-renames", base, "HEAD"],
        check=False,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    if result.returncode:
        return None
    return [line for line in result.stdout.splitlines() if line]


# ---- 复验场景范围（服务器 rgut 复验用，与 GitHub 工作流无关） ----
# 场景由 tests/scenarios/scenario_runner.gd 无头驱动 core 流程，不加载 game/ 表现层，
# 所以只改表现层、素材、文档时只跑两条覆盖面最广的；改到 core 的某一块时加跑相关场景；
# 判不出相关性的改动一律跑全部。selection 返回 None 表示全部，命令行输出空串，
# rgut.sh 不带 --scenarios 时本来就跑 tests/scenarios 顶层全部：出错只会多跑，不会漏跑。

SCENARIO_DIR = "tests/scenarios"

# 每次都跑：城内交易→出港→航行→到港，以及新游戏与标题。
SCENARIO_ALWAYS = ("joao_natural_trade_seville", "joao_new_game_refusals")

ROUTES = tuple(
    f"route_{hero}" for hero in ("al", "catalina", "ernst", "joao", "otto", "pieter")
)
SAVE_SCENARIOS = (
    "joao_e2e_save_load_no_battle",
    "joao_natural_save_load_seville",
    "route_catalina",
    "route_otto",
)
SEA_SCENARIOS = (
    "joao_loop_ceuta_seville",
    "joao_day3_sea_story",
    "joao_natural_save_load_seville",
)
BATTLE_SCENARIOS = ("joao_constructed_battle", "joao_constructed_duel", "route_joao")
LANDING_SCENARIOS = ("codex-r5-scholar",)
ECONOMY_SCENARIOS = ("joao_loop_ceuta_seville", "joao_e2e_save_load_no_battle")

# 不影响场景的改动：表现层、素材、文档、其他测试与工具。只跑 SCENARIO_ALWAYS。
SCENARIO_IRRELEVANT = (
    "game/**",
    "art_source/**",
    "local/**",
    "docs/**",
    "*.md",
    ".github/**",
    "export_presets.cfg",
    "**.import",
    "addons/gut/**",
    "content/art/**",
    "content/hd2d/**",
    "content/audio/**",
    "content/music/**",
    "content/fonts/**",
    "content/text/review/**",
    "tests/game/**",
    "tests/art/**",
    "tests/perf/**",
    "tests/scenarios/natural/**",
    "tests/scenarios/sail/**",
    "tools/ci/**",
    "tools/tests/**",
    "tools/art/**",
    "tools/export_game.py",
)

# 按先后匹配，命中第一条即定；未命中任何一条、也不在 SCENARIO_IRRELEVANT 的改动跑全部。
SCENARIO_RULES: tuple[tuple[tuple[str, ...], tuple[str, ...]], ...] = (
    (("tests/scenarios/route/**",), ROUTES),
    (("tests/scenarios/scholar_scenario.gd",), LANDING_SCENARIOS),
    (
        ("core/flows/story/**", "core/rules/story/**", "content/story/**"),
        ROUTES + ("joao_day3_sea_story",),
    ),
    (
        (
            "core/persist/**",
            "core/model/save_meta.gd",
            "core/app/save_entry_flow.gd",
            "core/app/save_menu_spec.gd",
            "core/app/suspend_flow.gd",
            "core/app/title_flow.gd",
        ),
        SAVE_SCENARIOS,
    ),
    (
        (
            "core/flows/combat/**",
            "core/rules/combat/**",
            "core/app/battle_*",
            "core/app/duel_*",
            "core/app/hostile_entry_flow.gd",
        ),
        BATTLE_SCENARIOS,
    ),
    (
        (
            "core/flows/world/landing*",
            "core/flows/world/collector_flow.gd",
            "core/flows/world/exploration_init.gd",
            "core/flows/world/cartographer_flow.gd",
            "core/flows/world/treasure_map_flow.gd",
            "core/model/discovery_state.gd",
        ),
        LANDING_SCENARIOS,
    ),
    (
        (
            "core/flows/navigation/**",
            "core/rules/navigation/**",
            "core/flows/time/**",
            "core/rules/time/**",
            "core/flows/world/**",
            "core/rules/world/**",
            "core/app/sea_*",
        ),
        SEA_SCENARIOS,
    ),
    (
        (
            "core/flows/economy/**",
            "core/rules/economy/**",
            "core/flows/city/**",
            "core/rules/city/**",
            "core/app/facility_*",
            "core/app/port_flow.gd",
            "core/app/city_*",
            "core/app/notable_facility_flow.gd",
        ),
        ECONOMY_SCENARIOS,
    ),
    (
        ("core/flows/fleet/**", "core/rules/fleet/**"),
        ("joao_loop_ceuta_seville", "route_joao"),
    ),
)


def _scenario_key(path: str) -> str:
    # .gd.uid 与对应脚本同属一处；剥掉后缀按脚本判定。
    return path[: -len(".uid")] if path.endswith(".uid") else path


def scenario_selection(files: list[str] | None) -> tuple[list[str] | None, str]:
    """返回 (场景名列表或 None, 原因)；None 表示跑全部顶层场景。"""
    if files is None:
        return None, "拿不到改动列表，跑全部场景"
    picked: set[str] = set(SCENARIO_ALWAYS)
    for raw in files:
        path = _scenario_key(raw)
        if (
            path.startswith(SCENARIO_DIR + "/")
            and path.endswith(".json")
            and path.count("/") == 2
        ):
            picked.add(Path(path).stem)
            continue
        if _match(path, SCENARIO_IRRELEVANT):
            continue
        for patterns, scenarios in SCENARIO_RULES:
            if _match(path, patterns):
                picked.update(scenarios)
                break
        else:
            return None, f"{raw} 判不出相关场景，跑全部"
    return sorted(picked), f"{len(files)} 个改动文件，选 {len(picked)} 条场景"


def scenario_arg(selection: list[str] | None) -> str:
    """rgut.sh --scenarios 的取值；空串表示不传参、跑全部。"""
    if selection is None:
        return ""
    return ",".join(f"{SCENARIO_DIR}/{name}.json" for name in selection)


def worktree_files(base: str) -> list[str] | None:
    """base..HEAD 加上未提交与未跟踪的改动，与 rgut.sh 传到服务器的文件一致。"""
    committed = changed_files(base)
    if committed is None:
        return None
    extra: list[str] = []
    for cmd in (
        ["git", "diff", "--name-only", "--no-renames", "HEAD"],
        ["git", "ls-files", "--others", "--exclude-standard"],
    ):
        result = subprocess.run(
            cmd, check=False, capture_output=True, text=True, encoding="utf-8"
        )
        if result.returncode:
            return None
        extra += [line for line in result.stdout.splitlines() if line]
    return sorted(set(committed) | set(extra))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--event")
    parser.add_argument("--ref")
    parser.add_argument(
        "--base", default="", help="比较基准提交；PR 传合并提交的第一父提交"
    )
    parser.add_argument("--draft", default="false")
    parser.add_argument("--export", default="none")
    parser.add_argument(
        "--scenarios",
        action="store_true",
        help="只输出复验要跑的场景（逗号分隔，空串=全部），需配合 --base",
    )
    args = parser.parse_args(argv)
    if args.scenarios:
        selection, reason = scenario_selection(worktree_files(args.base))
        print(scenario_arg(selection))
        print(reason, file=sys.stderr)
        return 0
    if not args.event or not args.ref:
        parser.error("需要 --event 与 --ref（或用 --scenarios）")
    files = None
    if args.event in ("pull_request", "push") and not args.ref.startswith("refs/tags/"):
        files = changed_files(args.base)
    scope = decide(
        args.event,
        args.ref,
        files,
        draft=args.draft == "true",
        export_input=args.export,
    )
    lines = [
        f"checks={str(scope.checks).lower()}",
        f"export={str(scope.export).lower()}",
        f"macos={str(scope.macos).lower()}",
        f"desktop={json.dumps(scope.desktop(), ensure_ascii=False)}",
    ]
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with Path(output).open("a", encoding="utf-8") as handle:
            handle.write("\n".join(lines) + "\n")
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with Path(summary).open("a", encoding="utf-8") as handle:
            handle.write(
                f"### CI 范围\n\n- 检查：{scope.checks}\n- Windows/Android 导出：{scope.export}\n- macOS 导出：{scope.macos}\n"
                f"- 原因：{scope.reason}\n- 改动文件数：{'未知' if files is None else len(files)}\n"
            )
    print("\n".join(lines))
    print(scope.reason)
    return 0


if __name__ == "__main__":
    sys.exit(main())
