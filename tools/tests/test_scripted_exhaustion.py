"""验收：无（#179 应答耗尽的进程退出与有限日志回归）"""

import os
from pathlib import Path
import subprocess

import pytest

ROOT = Path(__file__).resolve().parents[2]


def test_exhausted_answers_fail_once_and_stop_current_coroutine():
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
            "tests/support/exhausted_answers_probe.gd",
        ],
        capture_output=True,
        text=True,
        encoding="utf8",
        timeout=20,
    )
    output = result.stdout + result.stderr
    assert result.returncode == 1, output
    assert output.count("EXHAUSTION_FAILURE") == 1
    assert "EXHAUSTION_RETURNED_TO_LOOP" not in output
    assert len(output) < 4000
