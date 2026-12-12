"""验收：无（导入后空字体缓存保护，测试工具链；主导 2026-12-07 定）。

run_tests.sh 导入后的空字体缓存保护（12-07 线 1 导入崩溃留下 0 字节 fontdata）。

用替身 godot（shell 脚本）在临时工程里模拟导入结果，不启动真实引擎：
- 导入留下空 fontdata → 删掉重导一次、日志写明“检测到空字体缓存，已重导”，第二次正常就继续；
- 重导后仍为空 → 非 0 退出；
- 上次导入崩溃留下的空缓存 → 导入前先删并写明；
- 正常导入 → 只导一次、不提示。
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]

pytestmark = pytest.mark.skipif(
    sys.platform == "win32", reason="bash 版脚本；Windows 走 run_tests.ps1"
)

# 替身 godot：--version 报官方版本号；--import 按计数决定留下空的还是有内容的 fontdata；其余调用（GUT）直接成功。
FAKE_GODOT = """#!/usr/bin/env bash
if [[ "$1" == "--version" ]]; then echo 4.7.2.stable.official.ed1daf0bf; exit 0; fi
for arg in "$@"; do
  if [[ "$arg" == "--import" ]]; then
    n=$(( $(cat "$FAKE_STATE/count" 2>/dev/null || echo 0) + 1 ))
    echo "$n" > "$FAKE_STATE/count"
    mkdir -p "$FAKE_PROJECT/.godot/imported"
    target="$FAKE_PROJECT/.godot/imported/nk2_han_serif_sc_bold.otf-abc.fontdata"
    mode=$(sed -n "${n}p" "$FAKE_STATE/plan")
    case "$mode" in
      empty) : > "$target" ;;
      crash) : > "$target"; echo "handle_crash: Program crashed with signal 11"; echo "ERROR: crash"; exit 134 ;;
      *) echo data > "$target" ;;
    esac
    exit 0
  fi
done
exit 0
"""


def _project(tmp_path: Path, plan: list[str]) -> tuple[Path, dict[str, str]]:
    project = tmp_path / "project"
    (project / "tools").mkdir(parents=True)
    shutil.copy(ROOT / "tools" / "run_tests.sh", project / "tools" / "run_tests.sh")
    state = tmp_path / "state"
    state.mkdir()
    (state / "plan").write_text("\n".join(plan) + "\n", encoding="utf-8")
    godot = tmp_path / "godot"
    godot.write_text(FAKE_GODOT, encoding="utf-8")
    godot.chmod(0o755)
    env = dict(os.environ)
    env.update(
        {
            "GODOT_BIN": str(godot),
            "FAKE_STATE": str(state),
            "FAKE_PROJECT": str(project),
        }
    )
    env.pop("NEWKOUKAI2_SKIP_IMPORT", None)
    env.pop("NEWKOUKAI2_SCENARIO", None)
    return project, env


def _run(project: Path, env: dict[str, str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["bash", str(project / "tools" / "run_tests.sh")],
        env=env,
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )


def _imports(tmp_path: Path) -> int:
    return int((tmp_path / "state" / "count").read_text(encoding="utf-8").strip())


def _fontdata(project: Path) -> Path:
    return project / ".godot" / "imported" / "nk2_han_serif_sc_bold.otf-abc.fontdata"


def test_clean_import_runs_once_without_notice(tmp_path: Path) -> None:
    project, env = _project(tmp_path, ["ok"])
    result = _run(project, env)
    assert result.returncode == 0, result.stderr
    assert _imports(tmp_path) == 1
    assert "空字体缓存" not in result.stderr


def test_empty_font_cache_is_dropped_and_reimported(tmp_path: Path) -> None:
    project, env = _project(tmp_path, ["empty", "ok"])
    result = _run(project, env)
    assert result.returncode == 0, result.stderr
    assert _imports(tmp_path) == 2
    assert "检测到空字体缓存，已重导" in result.stderr
    assert _fontdata(project).stat().st_size > 0


def test_still_empty_after_reimport_fails(tmp_path: Path) -> None:
    project, env = _project(tmp_path, ["empty", "empty"])
    result = _run(project, env)
    assert result.returncode != 0
    assert _imports(tmp_path) == 2
    assert "重导后字体缓存仍为空" in result.stderr


def test_crashed_import_with_empty_cache_retries_once(tmp_path: Path) -> None:
    project, env = _project(tmp_path, ["crash", "ok"])
    result = _run(project, env)
    assert result.returncode == 0, result.stderr
    assert _imports(tmp_path) == 2
    assert "检测到空字体缓存，已重导" in result.stderr


def test_stale_empty_cache_from_earlier_crash_is_removed_first(tmp_path: Path) -> None:
    project, env = _project(tmp_path, ["ok"])
    _fontdata(project).parent.mkdir(parents=True)
    _fontdata(project).write_bytes(b"")
    result = _run(project, env)
    assert result.returncode == 0, result.stderr
    assert _imports(tmp_path) == 1
    assert "上次导入中断留下" in result.stderr
    assert _fontdata(project).stat().st_size > 0
