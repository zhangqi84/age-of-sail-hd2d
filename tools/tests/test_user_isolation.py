"""验收：无（#179 真实 GUT 预钩子失败必须非零退出）"""

import os
from pathlib import Path
import subprocess

import pytest

ROOT = Path(__file__).resolve().parents[2]


def test_failed_user_directory_aborts_gut_with_nonzero_exit():
    godot = os.environ.get("GODOT_BIN")
    if not godot:
        pytest.skip("需官方 Godot；设置 GODOT_BIN")
    result = subprocess.run(
        [
            godot,
            "--headless",
            "--path",
            str(ROOT),
            "-s",
            "addons/gut/gut_cmdln.gd",
            "-gpre_run_script=res://tests/support/isolation_failure_probe.gd",
            "-gtest=res://tests/game/test_test_isolation.gd",
            "-gexit",
        ],
        capture_output=True,
        text=True,
        encoding="utf8",
        timeout=30,
    )
    output = result.stdout + result.stderr
    assert result.returncode != 0, output
    assert "ISOLATION_CREATE_FAILED" in output
    assert "ERROR:" in output
    assert "* test_gut_has_unique_user_directory_before_tests_run" not in output
