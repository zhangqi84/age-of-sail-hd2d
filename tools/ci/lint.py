"""T3c：排除第三方插件和冻结原型，检查全部维护中的脚本。"""

from pathlib import Path
import re
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.text.pending_line3 import pending_line3, summary  # noqa: E402


ROOT = Path(__file__).resolve().parents[2]
FROZEN = {
    "game/scenes/ports/lisbon.gd",
    "game/scripts/pixel_art.gd",
    "game/scripts/player.gd",
}

# hd2d.md §11.2、§11.4 V0 验收 4：hd2d 视图不读原版图像、不依赖 classic 视图。
HD2D_FORBIDDEN = re.compile(
    r"resolve_file|resolve_indexed|&\"classic\"|views/classic/|\bClassic[A-Z]\w*"
)


def check_hd2d_isolation() -> int:
    failures = []
    for folder in ("game/views/hd2d", "game/scenes/hd2d"):
        for path in sorted((ROOT / folder).rglob("*")):
            if path.suffix not in (".gd", ".tscn", ".gdshader"):
                continue
            for number, line in enumerate(
                path.read_text(encoding="utf-8").splitlines(), 1
            ):
                if HD2D_FORBIDDEN.search(line):
                    relative = path.relative_to(ROOT).as_posix()
                    failures.append(f"{relative}:{number}: {line.strip()}")
    for failure in failures:
        print(f"hd2d 视图不得引用原版图像或 classic 视图：{failure}")
    return 1 if failures else 0


# C2（规划 2026-11-10）：鼠标类用例走真实点击路径（RealInput），不直接发 pressed（RC-279 的教训）。
# 存量写在白名单里，只减不增：迁完的文件必须同时删掉名单行；名单里的文件不存在也报错，防止名单腐烂。
# 确实在测信号本身的行，在同一行加注释“lint: allow-emit-pressed 原因”。
EMIT_PRESSED = re.compile(
    r"(?<!\w)pressed\.emit\(|emit_signal\(\s*&?[\"']pressed[\"']|(?<!\w)gui_input\.emit\("
)
EMIT_PRESSED_FOLDERS = ("tests/game", "tests/scenarios")
EMIT_PRESSED_ALLOWLIST = "tests/support/emit_pressed_allowlist.txt"


# C2 第 3 组（主导 2026-11-26）：海战作答信号 hud.command、地图与手牌的 picked 也不直接发，改真实点击、
# 按键或点格子（tests/support/battle_input.gd）。同样只减不增；确实在测信号本身的行加“lint: allow-emit-signal 原因”。
EMIT_SIGNAL = re.compile(r"(?<![\w.])(?:\w+\.)*(?:command|picked)\.emit\(")
EMIT_SIGNAL_ALLOWLIST = "tests/support/emit_signal_allowlist.txt"


def check_emit_pressed() -> int:
    return _check_emits(
        EMIT_PRESSED,
        EMIT_PRESSED_ALLOWLIST,
        "lint: allow-emit-pressed",
        "已不再直接发 pressed，请从白名单删掉：",
        "用例要经 RealInput 真实点击，不直接发 pressed：",
    )


def check_emit_signal() -> int:
    return _check_emits(
        EMIT_SIGNAL,
        EMIT_SIGNAL_ALLOWLIST,
        "lint: allow-emit-signal",
        "已不再直接发 command / picked，请从白名单删掉：",
        "用例要经真实点击、按键或点格子（BattleInput），不直接发 command / picked：",
    )


def _check_emits(
    pattern: re.Pattern, allowlist: str, allow: str, stale: str, banned: str
) -> int:
    listed = []
    for line in (ROOT / allowlist).read_text(encoding="utf-8").splitlines():
        entry = line.split("#", 1)[0].strip()
        if entry:
            listed.append(entry)
    failures = []
    hits = {}
    for folder in EMIT_PRESSED_FOLDERS:
        for path in sorted((ROOT / folder).rglob("*.gd")):
            relative = path.relative_to(ROOT).as_posix()
            for number, line in enumerate(
                path.read_text(encoding="utf-8").splitlines(), 1
            ):
                if pattern.search(line) and allow not in line:
                    hits.setdefault(relative, []).append(
                        f"{relative}:{number}: {line.strip()}"
                    )
    for entry in listed:
        if not (ROOT / entry).is_file():
            failures.append(f"白名单里的文件不存在，请删掉这一行：{entry}")
        elif entry not in hits:
            failures.append(stale + entry)
    for relative, rows in hits.items():
        if relative not in listed:
            failures.extend(banned + row for row in rows)
    for failure in failures:
        print(failure)
    return 1 if failures else 0


def report_pending_line3() -> None:
    """只提示不失败；出 RC 包前由 tools/text/pending_line3.py --strict 把关。"""
    rows = pending_line3(ROOT / "content/text/review")
    if rows:
        print(f"提示：{summary(rows)}，出 RC 包前须由线 3 复核改署为 0")


def main() -> int:
    report_pending_line3()
    if check_hd2d_isolation():
        return 1
    if check_emit_pressed():
        return 1
    if check_emit_signal():
        return 1
    scripts = sorted(
        str(path.relative_to(ROOT))
        for folder in ("core", "game", "tests")
        for path in (ROOT / folder).rglob("*.gd")
        if path.relative_to(ROOT).as_posix() not in FROZEN
    )
    for arguments in (
        ["gdlint", *scripts],
        ["gdformat", "--check", *scripts],
        ["python3", "tools/hd2d/build_desc_index.py", "--check"],
        ["python3", "tools/hd2d/build_art_index.py", "--check"],
        ["ruff", "check", "tools"],
        ["ruff", "format", "--check", "tools"],
    ):
        result = subprocess.run(arguments, cwd=ROOT, check=False)
        if result.returncode:
            return result.returncode
    return 0


if __name__ == "__main__":
    sys.exit(main())
