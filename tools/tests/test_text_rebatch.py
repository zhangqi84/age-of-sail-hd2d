"""需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
tools.text.rebatch：合并冲突后重算界面批次，结果确定、重复运行不变。
"""

import json
import subprocess
from pathlib import Path

from tools.content.evidence import json_bytes
from tools.text import rebatch
from tools.text.review import BATCHES_SCHEMA, RECORDS_SCHEMA, SCHEMA_VERSION, _ids_sha


def _record(text_id: str, date: str, reviewer: str) -> dict:
    return {
        "action": "confirm",
        "basis": "测试",
        "date": date,
        "locale": "zh_Hans",
        "reviewer": reviewer,
        "sha256": "0" * 64,
        "status": "approved",
        "text_id": text_id,
    }


def _write(repo: Path, ui: dict, records: list[dict], count: int) -> None:
    (repo / "content/text/ui").mkdir(parents=True, exist_ok=True)
    (repo / "content/text/review/records").mkdir(parents=True, exist_ok=True)
    (repo / "content/text/ui/zh_hans.json").write_bytes(
        json_bytes({"locale": "zh_Hans", "entries": ui})
    )
    plan = {
        "schema": BATCHES_SCHEMA,
        "version": SCHEMA_VERSION,
        "batches": [
            {
                "count": count,
                "first": "story:a",
                "id": "24-new-copy-1",
                "ids_sha256": "x",
                "last": "ui:m",
                "sources": ["ui", "story"],
                "title": "测试",
            }
        ],
    }
    (repo / "content/text/review/batches.json").write_bytes(json_bytes(plan))
    (repo / "content/text/review/records/24-new-copy-1.json").write_bytes(
        json_bytes(
            {
                "schema": RECORDS_SCHEMA,
                "version": SCHEMA_VERSION,
                "batch": "24-new-copy-1",
                "records": records,
            }
        )
    )


def _git(repo: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@t", *args],
        cwd=repo,
        capture_output=True,
        text=True,
    )


def test_merge_conflict_resolves_and_rebatches_idempotently(tmp_path: Path) -> None:
    repo = tmp_path
    _git(repo, "init", "-q", "-b", "main")
    text = {"text": "甲", "controls": []}
    alias = {"text_id": "dos-zh:MENU.DAT:byte:00000001"}
    _write(
        repo,
        {"ui:a": text, "ui:alias": alias},
        [_record("ui:a", "2026-10-01", "用户")],
        1,
    )
    _git(repo, "add", "-A")
    _git(repo, "commit", "-q", "-m", "base")
    _git(repo, "checkout", "-q", "-b", "pr")
    _write(
        repo,
        {"ui:a": text, "ui:alias": alias, "ui:b": text},
        [_record("ui:a", "2026-10-01", "用户"), _record("ui:b", "2026-10-02", "pr")],
        2,
    )
    _git(repo, "commit", "-qam", "pr")
    _git(repo, "checkout", "-q", "main")
    # 主线另加一条，并且排在原来末尾 ui:m 之后。
    _write(
        repo,
        {"ui:a": text, "ui:alias": alias, "ui:z": text},
        [_record("ui:a", "2026-10-03", "主线"), _record("ui:z", "2026-10-02", "main")],
        2,
    )
    _git(repo, "commit", "-qam", "main")
    _git(repo, "checkout", "-q", "pr")
    _git(repo, "merge", "-q", "main")
    # 界面包冲突不归本工具，这里手动并好。
    _write_ui = {"ui:a": text, "ui:alias": alias, "ui:b": text, "ui:z": text}
    (repo / "content/text/ui/zh_hans.json").write_bytes(
        json_bytes({"locale": "zh_Hans", "entries": _write_ui})
    )
    fixed = rebatch.resolve_conflicts(repo)
    # 两侧条数恰好相同时 batches.json 不冲突，只有记录冲突；条数不对由下一步重算。
    assert "24-new-copy-1.json" in {p.name for p in fixed}
    changed = rebatch.rebatch(repo)
    assert changed == ["24-new-copy-1"]
    plan = json.loads((repo / "content/text/review/batches.json").read_text())
    batch = plan["batches"][0]
    members = ["ui:a", "ui:b", "ui:z"]
    assert batch["count"] == 3 and batch["ids_sha256"] == _ids_sha(members)
    assert batch["first"] == "story:a" and batch["last"] == "ui:z", "末尾只放宽"
    records = json.loads(
        (repo / "content/text/review/records/24-new-copy-1.json").read_text()
    )["records"]
    by_id = {r["text_id"]: r for r in records}
    assert sorted(by_id) == members
    assert by_id["ui:a"]["reviewer"] == "主线", "同一条取日期较新的一侧"
    snapshot = [
        p.read_bytes() for p in sorted((repo / "content/text/review").rglob("*.json"))
    ]
    assert rebatch.resolve_conflicts(repo) == []
    assert rebatch.rebatch(repo) == []
    again = [
        p.read_bytes() for p in sorted((repo / "content/text/review").rglob("*.json"))
    ]
    assert again == snapshot, "重复运行不改任何文件"


def test_prune_orphan_records_only_for_removed_ui_and_story_keys(
    tmp_path: Path,
) -> None:
    repo = tmp_path
    text = {"text": "甲", "controls": []}
    records = [
        _record("ui:a", "2026-10-01", "用户"),
        _record("ui:gone", "2026-10-01", "用户"),
        _record("story:gone", "2026-10-01", "用户"),
        _record("dos-zh:MESSAGE.DAT:byte:00000001", "2026-10-01", "用户"),
    ]
    _write(repo, {"ui:a": text}, records, 1)
    assert rebatch.prune_orphans(repo) == ["story:gone", "ui:gone"]
    kept = json.loads(
        (repo / "content/text/review/records/24-new-copy-1.json").read_text()
    )["records"]
    assert [r["text_id"] for r in kept] == ["ui:a", "dos-zh:MESSAGE.DAT:byte:00000001"]
    assert rebatch.prune_orphans(repo) == [], "重复运行不再删"
