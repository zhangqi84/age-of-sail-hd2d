"""需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
STORY-22：C 级事件清单 content/story/tier_c.json 与分级清单一致，并进导出包。"""

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TIER_C = ROOT / "content/story/tier_c.json"
TIERS = ROOT / "content/story/tiers.json"
DOC = ROOT / "docs/story/presentation-tiers.md"


def test_tier_c_is_regenerated_from_tier_document():
    run = subprocess.run(
        [sys.executable, str(ROOT / "tools/story/build_tier_c.py"), "--check"],
        capture_output=True,
        text=True,
    )
    assert run.returncode == 0, run.stderr


def test_tier_c_count_matches_document_statistics():
    stats = DOC.read_text(encoding="utf-8").split("## 5. 统计")[1]
    total = re.search(r"^\| 合计 \| (\d+) \| (\d+) \| (\d+) \|", stats, re.MULTILINE)
    events = json.loads(TIER_C.read_text(encoding="utf-8"))["events"]
    assert len(events) == int(total.group(3))
    a_events = {
        row["event"] for row in json.loads(TIERS.read_text(encoding="utf-8"))["events"]
    }
    assert not a_events & set(events), "A 级事件不能同时是 C 级"


def test_tier_c_is_exported():
    presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
    for line in presets.splitlines():
        if line.startswith("include_filter=") and "content/story/tiers.json" in line:
            assert "content/story/tier_c.json" in line
