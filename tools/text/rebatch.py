"""复核批次自动重算：合并 main 后修好 batches.json 与复核记录的冲突，不需要构建数据。

用法（在已合入 main 的工作树根目录）：
    python -m tools.text.rebatch [--repo 路径] [--stage]

1. records/*.json 有合并冲突时，取两侧记录的并集；同一 text_id 两侧都有，取日期较新的，
   日期相同取本分支一侧（ours）。batches.json 有冲突时任取一侧作底，下一步重算。
2. 只重算来源全在仓库里的批次（界面包 ui、剧情改写包 story，即 24-new-copy-1）：成员按
   content/text/ui、content/text/story_modern 的简体包重算条数与 ids_sha256。只有一批承接
   该来源时，首末 text_id 只放宽不收窄，新键排在首末之外也不会漏批。原版来源的批次成员由
   原版数据决定，PR 改不到，不动。
3. 删掉指向已不存在的 ui:/story: 键的复核记录（某个 PR 删了键时，旧记录会让构建失败），
   输出 JSON 的 pruned 列出删掉的 text_id；原版文本的记录不动。
4. --stage：把改动或解开冲突的文件 git add。

结果只由当前文件决定，重复运行不再改变任何文件。新文案仍要另行复核（confirm），
本命令不生成复核记录。
"""

import argparse
import json
import subprocess
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.content.evidence import json_bytes
from tools.content.text import load_package
from tools.text.review import (
    RECORDS_SCHEMA,
    SCHEMA_VERSION,
    _ids_sha,
    is_reviewable_ui,
    source_key,
)

REVIEW = Path("content/text/review")
REPO_SOURCES = {
    "ui": "content/text/ui/zh_hans.json",
    "story": "content/text/story_modern/zh_hans.json",
}
MARKER = "<<<<<<< "


def _conflicted(path: Path) -> bool:
    return path.is_file() and MARKER in path.read_text(encoding="utf-8")


def _stage(repo: Path, relative: Path, stage: int) -> dict:
    shown = subprocess.run(
        ["git", "show", f":{stage}:{relative.as_posix()}"],
        cwd=repo,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    return json.loads(shown.stdout) if shown.returncode == 0 else {}


def _merge_records(ours: list[dict], theirs: list[dict]) -> list[dict]:
    merged: dict[str, dict] = {row["text_id"]: row for row in theirs}
    for row in ours:
        other = merged.get(row["text_id"])
        if other is None or row["date"] >= other["date"]:
            merged[row["text_id"]] = row
    return sorted(merged.values(), key=lambda r: r["text_id"])


def resolve_conflicts(repo: Path) -> list[Path]:
    """解开复核目录里的合并冲突，返回改写过的文件。"""
    fixed = []
    for path in sorted((repo / REVIEW / "records").glob("*.json")):
        if not _conflicted(path):
            continue
        relative = path.relative_to(repo)
        ours, theirs = _stage(repo, relative, 2), _stage(repo, relative, 3)
        document = {
            "schema": RECORDS_SCHEMA,
            "version": SCHEMA_VERSION,
            "batch": path.stem,
            "records": _merge_records(
                ours.get("records", []), theirs.get("records", [])
            ),
        }
        path.write_bytes(json_bytes(document))
        fixed.append(path)
    batches = repo / REVIEW / "batches.json"
    if _conflicted(batches):
        relative = batches.relative_to(repo)
        base = _stage(repo, relative, 2) or _stage(repo, relative, 3)
        if not base:
            raise ValueError("batches.json 冲突两侧都读不出来")
        batches.write_bytes(json_bytes(base))
        fixed.append(batches)
    return fixed


def prune_orphans(repo: Path) -> list[str]:
    """删掉指向已不存在的 ui:/story: 键的记录（键被删后旧记录会让构建失败），返回删掉的 text_id。"""
    keys: set[str] = set()
    for relative in REPO_SOURCES.values():
        path = repo / relative
        if path.is_file():
            keys |= set(load_package(path)["entries"])
    pruned: list[str] = []
    for path in sorted((repo / REVIEW / "records").glob("*.json")):
        document = json.loads(path.read_text(encoding="utf-8"))
        keep = [
            r
            for r in document["records"]
            if not r["text_id"].startswith(("ui:", "story:")) or r["text_id"] in keys
        ]
        if len(keep) == len(document["records"]):
            continue
        pruned += sorted(
            {r["text_id"] for r in document["records"]} - {r["text_id"] for r in keep}
        )
        document["records"] = keep
        path.write_bytes(json_bytes(document))
    return sorted(pruned)


def repo_ids(repo: Path) -> dict[str, list[str]]:
    """仓库内来源（ui、story）的可复核 text_id，按来源分组并排序。"""
    result: dict[str, list[str]] = {}
    for source, relative in REPO_SOURCES.items():
        path = repo / relative
        if not path.is_file():
            continue
        entries = load_package(path)["entries"]
        ids = [k for k, v in entries.items() if source != "ui" or is_reviewable_ui(v)]
        result[source] = sorted(x for x in ids if source_key(x) == source)
    return result


def rebatch(repo: Path) -> list[str]:
    """重算仓库内来源的批次，返回条数或指纹有变化的批次 ID。"""
    path = repo / REVIEW / "batches.json"
    plan = json.loads(path.read_text(encoding="utf-8"))
    by_source = repo_ids(repo)
    changed = []
    for batch in plan["batches"]:
        sources = batch["sources"]
        if not set(sources) <= set(REPO_SOURCES):
            continue
        pool = sorted(x for s in sources for x in by_source.get(s, []))
        sharing = [b for b in plan["batches"] if set(b["sources"]) & set(sources)]
        if len(sharing) == 1 and pool:
            batch["first"], batch["last"] = (
                min(batch["first"], pool[0]),
                max(batch["last"], pool[-1]),
            )
        members = [x for x in pool if batch["first"] <= x <= batch["last"]]
        updated = {"count": len(members), "ids_sha256": _ids_sha(members)}
        if any(batch[k] != v for k, v in updated.items()):
            changed.append(batch["id"])
        batch.update(updated)
    data = json_bytes(plan)
    if path.read_bytes() != data:
        path.write_bytes(data)
    return changed


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--repo", type=Path, default=Path.cwd())
    parser.add_argument("--stage", action="store_true", help="改动的文件 git add")
    args = parser.parse_args()
    repo = args.repo.resolve()
    fixed = resolve_conflicts(repo)
    records = {
        p: p.read_bytes() for p in sorted((repo / REVIEW / "records").glob("*.json"))
    }
    pruned = prune_orphans(repo)
    batches = repo / REVIEW / "batches.json"
    before = batches.read_bytes()
    changed = rebatch(repo)
    touched = [p.relative_to(repo).as_posix() for p in fixed]
    for path, data in records.items():
        name = path.relative_to(repo).as_posix()
        if path.read_bytes() != data and name not in touched:
            touched.append(name)
    if (
        batches.read_bytes() != before
        and "content/text/review/batches.json" not in touched
    ):
        touched.append("content/text/review/batches.json")
    if args.stage and touched:
        subprocess.run(["git", "add", "--", *touched], cwd=repo, check=True)
    print(
        json.dumps(
            {
                "resolved": [p.name for p in fixed],
                "pruned": pruned,
                "rebatched": changed,
            },
            ensure_ascii=False,
        )
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
