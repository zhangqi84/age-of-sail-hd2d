"""验收：ACC-M09-VM（#264 真实标题循环的路线预算硬失败）。"""

import os
from pathlib import Path
import subprocess

import pytest

ROOT = Path(__file__).resolve().parents[2]


@pytest.mark.parametrize(
    "mode",
    [
        "title",
        "confirm",
        "number",
        "name",
        "text",
        "append",
        "continue",
        "map",
        "city",
        "sea",
        "battle",
        "duel",
    ],
)
def test_route_budget_stops_input_once(mode):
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
            "tests/support/route_exhaustion_probe.gd",
            "--",
            mode,
        ],
        capture_output=True,
        text=True,
        encoding="utf8",
        timeout=20,
    )
    output = result.stdout + result.stderr
    assert result.returncode == 1, output
    assert output.count("ROUTE_INPUT_EXHAUSTED") == 1, output
    assert "ROUTE_EXHAUSTION_RETURNED" not in output
    assert len(output) < 4000
