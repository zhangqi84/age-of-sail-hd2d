"""需求：REQ-M09-ROUTES   验收：ACC-X-STORY-STATIC、ACC-M09-ROUTES
#230 剧情可达性审计：tests/oracles/story/reachability.json 与 docs/story/reachability.md 的一致性。
构建产物目录由环境变量 NEWKOUKAI2_DATA 注入（含 events/index.json），缺失时跳过重算比对；产物不入库。
"""

import json
import os
from pathlib import Path
import re

import pytest

from tools.story.reachability import build_report, dump, read_tiers, render_markdown

ROOT = Path(__file__).resolve().parents[2]
ORACLE = ROOT / "tests/oracles/story/reachability.json"
DOC = ROOT / "docs/story/reachability.md"
TIERS = ROOT / "docs/story/presentation-tiers.md"
ROUTE_RULES = ROOT / "core/rules/story/route_rules.gd"
# docs/architecture/modules/story.md §2：7 个脚本、745 个入口。
ENTRY_COUNT = 745
REASONS = {"shadowed", "phase_unreachable", "executor_gap"}


def _oracle() -> dict:
    return json.loads(ORACLE.read_text(encoding="utf-8"))


def _data() -> Path:
    configured = os.environ.get("NEWKOUKAI2_DATA", "")
    if not configured:
        pytest.skip("未配置 NEWKOUKAI2_DATA；构建产物不入库")
    path = Path(configured)
    if not (path / "events/index.json").is_file():
        pytest.skip("NEWKOUKAI2_DATA 下没有 events/index.json")
    return path


def test_oracle_counts_cover_every_entry_once():
    report = _oracle()
    ids = [row["id"] for row in report["entries"]]
    assert len(ids) == len(set(ids)) == ENTRY_COUNT
    counts = report["counts"]
    assert counts["entries"] == counts["index_entries"] == ENTRY_COUNT
    assert counts["reachable"] + counts["unreachable"] == ENTRY_COUNT
    assert sum(counts["roles"].values()) == ENTRY_COUNT
    assert counts["unreachable"] == sum(
        1 for row in report["entries"] if not row["reachable"]
    )


def test_every_unreachable_entry_has_reason():
    for row in _oracle()["entries"]:
        if row["reachable"]:
            assert "unreachable" not in row and row["role"] != "unreachable"
            continue
        reason = row["unreachable"]
        assert reason["code"] in REASONS, row["id"]
        assert reason["detail"], row["id"]
        assert row["role"] == "unreachable"


def test_oracle_carries_no_original_text_ids():
    text = ORACLE.read_text(encoding="utf-8")
    assert ".MES:" not in text and "text_id" not in text


def test_routes_reach_route_rules_endings():
    source = ROUTE_RULES.read_text(encoding="utf-8")
    endings = {
        int(hero): ([int(c), int(s)], node)
        for hero, c, s, node in re.findall(
            r"(\d+): \[(\d+), (\d+), \"([^\"]+)\"\]", source
        )
    }
    report = _oracle()
    by_id = {row["id"]: row for row in report["entries"]}
    assert sorted(int(k) for k in report["routes"]) == sorted(endings)
    for hero, route in report["routes"].items():
        phase, node = endings[int(hero)]
        assert route["ending"]["phase"] == phase
        assert route["ending"]["node"] == node
        assert route["ending"]["kind"] == int(hero)
        assert route["ending_reachable"]
        assert route["chain"][-1] == route["ending"]["entry"]
        for entry_id in route["chain"]:
            assert by_id[entry_id]["reachable"]
            assert by_id[entry_id]["role"] in ("main", "pending")
            assert by_id[entry_id]["hero_id"] == int(hero)


def test_document_matches_oracle():
    assert DOC.read_text(encoding="utf-8") == render_markdown(
        _oracle(), read_tiers(TIERS)
    )


def test_rebuilt_report_matches_oracle_and_index():
    data = _data()
    index = json.loads((data / "events/index.json").read_text(encoding="utf-8"))
    report = build_report(data)
    assert report["counts"]["entries"] == index["counts"]["entries"] == ENTRY_COUNT
    assert dump(report) == ORACLE.read_text(encoding="utf-8")
