"""DEC-TEXT-REVIEW：简体复核批次与 approved 记录。

存储（全部只新增，不改原版字节层与 text_id）：
- content/text/review/batches.json：批次划分。每批只记来源、首末 text_id、条数和
  成员 ID 列表的 SHA，成员由当前文本按规则重算，不入库原文。
- content/text/review/records/<批次>.json：逐条 approved 记录，含复核人、批次、日期
  和复核时简体条目的指纹（text、controls、bindings 的 SHA）。文本之后若被改动，
  指纹不再匹配，该条自动退回 machine 并在统计里记为 stale，必须重新复核。

记录分两种（action 字段）：
- confirm（缺省）：确认当前文本，sha256 是当前条目的指纹；
- rewrite：把条目改写成定稿。base_sha256 是改前条目的指纹，text 与 controls_at 是
  定稿文字和各控制的新位置，sha256 是改后条目的指纹。构建时只有改前指纹对得上才
  改写；对不上记为 stale，条目保持 machine，绝不静默覆盖。

内容构建（text 步骤）调用 apply_review() 把记录合进 data/text；未复核条目保持
review: machine。

繁体显示层（zh_Hant）的改写记录另存 content/text/review/zh_hant_rewrites.json，字段与
简体 rewrite 相同（另加必填 basis，写明理由与 DEC 编号）。只改 zh_Hant 包，繁体原版
文本（zh_Hant_original）不动；改前指纹对不上直接报错，构建失败（DEC-ORIGINAL-TEXT-FIX）。
"""

import argparse
import hashlib
import json
import math
import re
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.content.evidence import json_bytes

BATCHES_SCHEMA = "text_review_batches"
HANT_SCHEMA = "text_hant_rewrites"
HANT_REWRITES = "zh_hant_rewrites.json"
HANT_LOCALE = "zh_Hant"
RECORDS_SCHEMA = "text_review_records"
SCHEMA_VERSION = 1
MIN_BATCH, MAX_BATCH = 200, 400
REVIEW_LOCALE = "zh_Hans"
DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
SHA = re.compile(r"^[0-9a-f]{64}$")
PLACEHOLDER = re.compile(r"\{(\d+):([^{}]+)\}")
ACTIONS = ("confirm", "rewrite")

# 按来源文件或场景分组；不足 200 条的来源与相邻场景合批。新增来源（如扩展包）
# 必须先在这里登记分组，否则 plan 报错，避免文本悄悄漏出复核范围。
GROUPS: tuple[tuple[str, str, tuple[str, ...]], ...] = (
    ("main", "主程序界面、表项与提示（MAIN.EXE）", ("MAIN.EXE",)),
    ("message", "城市、设施与航海对话（MESSAGE.DAT）", ("MESSAGE.DAT",)),
    ("menu", "菜单文案（MENU.DAT）", ("MENU.DAT",)),
    ("colony", "发现物名称与说明（COLONY.DAT）", ("COLONY.DAT",)),
    (
        "names-items",
        "随机姓名片段与物品说明（NAME.TBL、ITEM.MES）",
        ("NAME.TBL", "ITEM.MES"),
    ),
    (
        "opening-ending",
        "序章、片头片尾、结局与图像文字（SNR0.MES、OPEN.EXE、END.EXE、KOUKAI2.DAT、图像转录）",
        ("SNR0.MES", "OPEN.EXE", "END.EXE", "KOUKAI2.DAT", "image-text"),
    ),
    *((f"snr{n}", f"剧情脚本（SNR{n}.MES）", (f"SNR{n}.MES",)) for n in range(1, 7)),
    ("new-copy", "现代新写文案（界面包、剧情改写包）", ("ui", "story")),
)


def source_key(text_id: str) -> str:
    """dos-zh:<文件>:byte:… → 文件名；ui:/story:/image-text: 各为一类。"""
    if text_id.startswith(("ui:", "story:", "image-text:")):
        return text_id.split(":", 1)[0]
    parts = text_id.split(":")
    return parts[1] if parts[0] == "dos-zh" and len(parts) >= 3 else parts[0]


def is_reviewable_ui(entry: dict) -> bool:
    """界面键里引用原文的别名（text_id/variants）随原文复核，不单独成条。"""
    return "text" in entry and "text_id" not in entry and "variants" not in entry


def fingerprint(entry: dict) -> str:
    view = {
        "bindings": entry.get("bindings", []),
        "controls": entry.get("controls", []),
        "text": entry["text"],
    }
    return hashlib.sha256(json_bytes(view)).hexdigest()


def _ids_sha(ids: list[str]) -> str:
    return hashlib.sha256("\n".join(ids).encode("utf-8")).hexdigest()


def plan_batches(ids: list[str]) -> list[dict]:
    """按 GROUPS 把可复核 text_id 均分为 200–400 条一批。"""
    by_source: dict[str, list[str]] = {}
    for text_id in ids:
        by_source.setdefault(source_key(text_id), []).append(text_id)
    planned = {source for _, _, sources in GROUPS for source in sources}
    unknown = sorted(set(by_source) - planned)
    if unknown:
        raise ValueError("复核分组未登记的来源：" + "、".join(unknown))
    batches = []
    for slug, title, sources in GROUPS:
        members = sorted(x for source in sources for x in by_source.get(source, []))
        if not members:
            continue
        parts = math.ceil(len(members) / MAX_BATCH)
        size, extra = divmod(len(members), parts)
        cursor = 0
        for part in range(parts):
            chunk = members[cursor : cursor + size + (1 if part < extra else 0)]
            cursor += len(chunk)
            if not MIN_BATCH <= len(chunk) <= MAX_BATCH:
                raise ValueError(f"复核批次条数越界：{slug} {len(chunk)}")
            batches.append(
                {
                    "count": len(chunk),
                    "first": chunk[0],
                    "id": f"{len(batches) + 1:02d}-{slug}-{part + 1}",
                    "ids_sha256": _ids_sha(chunk),
                    "last": chunk[-1],
                    "sources": list(sources),
                    "title": f"{title} 第{part + 1}/{parts}批",
                }
            )
    return batches


def resolve_batches(plan: dict, ids: list[str]) -> tuple[dict[str, list[str]], dict]:
    """按批次规则从当前 text_id 重算成员；条数或 SHA 变了的批次记为 outdated。"""
    if plan.get("schema") != BATCHES_SCHEMA or plan.get("version") != SCHEMA_VERSION:
        raise ValueError("复核批次文件格式或版本不符")
    by_source: dict[str, list[str]] = {}
    for text_id in sorted(ids):
        by_source.setdefault(source_key(text_id), []).append(text_id)
    membership, outdated, seen = {}, [], set()
    for batch in plan["batches"]:
        pool = sorted(x for s in batch["sources"] for x in by_source.get(s, []))
        members = [x for x in pool if batch["first"] <= x <= batch["last"]]
        if len(members) != batch["count"] or _ids_sha(members) != batch["ids_sha256"]:
            outdated.append(batch["id"])
        membership[batch["id"]] = members
        seen.update(members)
    return membership, {
        "outdated_batches": outdated,
        "unbatched": sorted(set(ids) - seen),
    }


def load_records(directory: Path) -> dict[str, dict]:
    """读取全部复核记录；格式不对、重复或批次不符直接报错。"""
    records: dict[str, dict] = {}
    if not directory.is_dir():
        return records
    for path in sorted(directory.glob("*.json")):
        document = json.loads(path.read_text(encoding="utf-8"))
        if (
            document.get("schema") != RECORDS_SCHEMA
            or document.get("version") != SCHEMA_VERSION
            or document.get("batch") != path.stem
        ):
            raise ValueError(f"复核记录文件格式、版本或批次名不符：{path.name}")
        for row in document["records"]:
            key = (row.get("locale"), row.get("text_id"))
            if (
                row.get("locale") != REVIEW_LOCALE
                or row.get("status") != "approved"
                or not isinstance(row.get("text_id"), str)
                or not isinstance(row.get("reviewer"), str)
                or not row["reviewer"].strip()
                or not DATE.match(str(row.get("date", "")))
                or not SHA.match(str(row.get("sha256", "")))
                or row.get("action", "confirm") not in ACTIONS
                or (row.get("action") == "rewrite" and not _valid_rewrite(row))
            ):
                raise ValueError(
                    f"复核记录字段不完整：{path.name} {row.get('text_id')}"
                )
            if row["text_id"] in records:
                raise ValueError(f"复核记录重复：{key[1]}")
            records[row["text_id"]] = {**row, "batch": document["batch"]}
    return records


def _valid_rewrite(row: dict) -> bool:
    at = row.get("controls_at")
    return (
        SHA.match(str(row.get("base_sha256", ""))) is not None
        and row["base_sha256"] != row["sha256"]
        and isinstance(row.get("text"), str)
        and bool(row["text"])
        and isinstance(at, list)
        and all(isinstance(x, int) and not isinstance(x, bool) for x in at)
    )


def rewritten(entry: dict, text: str, controls_at: list[int]) -> dict:
    """按定稿文字与控制新位置生成改写后的条目；结构不合法直接报错。"""
    controls = entry.get("controls", [])
    if len(controls_at) != len(controls):
        raise ValueError("改写记录的控制个数与条目不符")
    if controls_at != sorted(controls_at) or any(
        not 0 <= at <= len(text) for at in controls_at
    ):
        raise ValueError("改写记录的控制位置越界或乱序")
    # 原版条目按 bindings 定序；界面自有文案没有 bindings，占位符集合与改前一致即可。
    if "bindings" in entry:
        expected = [(str(b["index"]), b["format"]) for b in entry["bindings"]]
        actual = PLACEHOLDER.findall(text)
    else:
        expected = sorted(PLACEHOLDER.findall(entry["text"]))
        actual = sorted(PLACEHOLDER.findall(text))
    if actual != expected:
        raise ValueError("改写记录的占位符与 bindings 不一致")
    for at in controls_at:
        if any(m.start() < at < m.end() for m in PLACEHOLDER.finditer(text)):
            raise ValueError("改写记录的控制位置落在占位符内部")
    return {
        **entry,
        "text": text,
        "controls": [{**c, "at": at} for c, at in zip(controls, controls_at)],
    }


def load_hant_rewrites(review_dir: Path) -> list[dict]:
    """读取繁体显示层改写记录；格式不对或重复直接报错。没有文件时返回空表。"""
    path = review_dir / HANT_REWRITES
    if not path.is_file():
        return []
    document = json.loads(path.read_text(encoding="utf-8"))
    if (
        document.get("schema") != HANT_SCHEMA
        or document.get("version") != SCHEMA_VERSION
    ):
        raise ValueError(f"繁体改写记录格式或版本不符：{path.name}")
    seen: set[str] = set()
    for row in document["rewrites"]:
        if (
            row.get("locale") != HANT_LOCALE
            or row.get("action") != "rewrite"
            or not isinstance(row.get("text_id"), str)
            or not isinstance(row.get("reviewer"), str)
            or not row["reviewer"].strip()
            or not isinstance(row.get("basis"), str)
            or not row["basis"].strip()
            or not DATE.match(str(row.get("date", "")))
            or not SHA.match(str(row.get("sha256", "")))
            or not _valid_rewrite(row)
        ):
            raise ValueError(f"繁体改写记录字段不完整：{row.get('text_id')}")
        if row["text_id"] in seen:
            raise ValueError(f"繁体改写记录重复：{row['text_id']}")
        seen.add(row["text_id"])
    return document["rewrites"]


def apply_hant_rewrites(entries: dict[str, dict], rows: list[dict]) -> list[str]:
    """把繁体改写记录合进 zh_Hant 条目（原地修改），返回改写的 text_id。

    与简体不同，繁体没有复核状态可退回，所以改前指纹不符不记 stale，直接报错。
    """
    done = []
    for row in rows:
        text_id = row["text_id"]
        entry = entries.get(text_id)
        if entry is None:
            raise ValueError(f"繁体改写记录指向不存在的文本：{text_id}")
        if fingerprint(entry) != row["base_sha256"]:
            raise ValueError(f"繁体改写记录的改前指纹不符：{text_id}")
        result = rewritten(entry, row["text"], row["controls_at"])
        if fingerprint(result) != row["sha256"]:
            raise ValueError(f"繁体改写记录的改后指纹不符：{text_id}")
        entry.update(
            text=result["text"],
            controls=result["controls"],
            rewrite_record={key: row[key] for key in ("basis", "date", "reviewer")},
        )
        done.append(text_id)
    return sorted(done)


def make_hant_rewrite(
    text_id: str, entry: dict, final: str, reviewer: str, date: str, basis: str
) -> dict:
    """由繁体定稿（⏎ 标换行控制位置）生成一条 zh_Hant 改写记录；不做简体规范化。"""
    controls = entry.get("controls", [])
    if any(c.get("kind") != "NEWLINE" for c in controls):
        raise ValueError(f"条目含换行以外的控制，需人工定位：{text_id}")
    plain, marks = "", []
    for char in final:
        if char == NEWLINE_MARK:
            marks.append(len(plain))
        else:
            plain += char
    if len(marks) != len(controls):
        raise ValueError(f"定稿的换行个数与条目不符：{text_id}")
    target = rewritten(entry, plain, marks)
    if fingerprint(target) == fingerprint(entry):
        raise ValueError(f"繁体定稿与现状相同，不需要改写：{text_id}")
    return {
        "action": "rewrite",
        "base_sha256": fingerprint(entry),
        "basis": basis,
        "controls_at": marks,
        "date": date,
        "locale": HANT_LOCALE,
        "reviewer": reviewer,
        "sha256": fingerprint(target),
        "text": plain,
        "text_id": text_id,
    }


def apply_review(
    entries: dict[str, dict],
    records: dict[str, dict],
    membership: dict[str, list[str]] | None = None,
) -> dict:
    """把 approved 记录合进可复核条目（原地修改）；返回复核统计。

    指纹不符的记录不生效（stale）；记录批次与当前批次规则不符只记统计。
    改写记录先核对改前指纹，再核对改后条目与记录的 sha256 一致。
    """
    batch_of = {
        text_id: batch
        for batch, members in (membership or {}).items()
        for text_id in members
    }
    stale, misfiled, rewrites = [], [], []
    for text_id, record in sorted(records.items()):
        entry = entries.get(text_id)
        if entry is None:
            if text_id.startswith("image-text:"):
                continue
            raise ValueError(f"复核记录指向不存在的文本：{text_id}")
        if membership is not None and batch_of.get(text_id) != record["batch"]:
            misfiled.append(text_id)
        action = record.get("action", "confirm")
        if action == "rewrite" and fingerprint(entry) == record["base_sha256"]:
            result = rewritten(entry, record["text"], record["controls_at"])
            if fingerprint(result) != record["sha256"]:
                raise ValueError(f"改写记录的改后指纹不符：{text_id}")
            entry.update(text=result["text"], controls=result["controls"])
            rewrites.append(text_id)
        elif action == "rewrite" or fingerprint(entry) != record["sha256"]:
            stale.append(text_id)
            continue
        entry["review"] = "approved"
        entry["review_record"] = {
            key: record[key] for key in ("batch", "date", "reviewer")
        }
        entry["review_record"]["action"] = action
        if record.get("basis"):
            entry["review_record"]["basis"] = record["basis"]
    approved = {x for x, e in entries.items() if e.get("review") == "approved"}
    by_batch = {
        batch: {
            "approved": len(approved.intersection(members)),
            "count": len(members),
            "stale": len(set(stale).intersection(members)),
        }
        for batch, members in sorted((membership or {}).items())
    }
    return {
        "approved": len(approved),
        "by_batch": by_batch,
        "machine": len(entries) - len(approved),
        "misfiled": misfiled,
        "rewritten": len(rewrites),
        "stale": stale,
        "total": len(entries),
    }


def merge_into_build(
    review_dir: Path, packages: dict[str, dict], extra: dict[str, dict]
) -> dict:
    """text 步骤调用：把复核记录合进简体包与界面/改写简体包，返回覆盖统计。

    packages 为 {语言: 包}，extra 为 {"ui/zh_hans.json": 包, ...}；均原地修改。
    """
    entries = dict(packages["zh_Hans"]["entries"])
    for relative, package in extra.items():
        folder, name = relative.split("/", 1)
        if name == "zh_hans.json":
            entries.update(
                {
                    k: v
                    for k, v in package["entries"].items()
                    if folder != "ui" or is_reviewable_ui(v)
                }
            )
    records = load_records(review_dir / "records")
    plan_path = review_dir / "batches.json"
    membership, plan_state = (
        None,
        {"outdated_batches": [], "unbatched": sorted(entries)},
    )
    if plan_path.is_file():
        batch_ids = list(entries) + [
            tid
            for tid in records
            if tid.startswith("image-text:") and tid not in entries
        ]
        membership, plan_state = resolve_batches(
            json.loads(plan_path.read_text(encoding="utf-8")), batch_ids
        )
    stats = apply_review(entries, records, membership)
    hant = load_hant_rewrites(review_dir)
    if hant:
        stats["zh_hant_rewritten"] = apply_hant_rewrites(
            packages[HANT_LOCALE]["entries"], hant
        )
    return {
        **stats,
        "batches": len(membership or {}),
        "locale": REVIEW_LOCALE,
        "outdated_batches": plan_state["outdated_batches"],
        "unbatched": len(plan_state["unbatched"]),
    }


def reviewable_entries(text_dir: Path) -> dict[str, dict]:
    """从 data/text 读出全部可复核的简体条目（原版文本、界面自有文案、剧情改写）。"""
    entries = dict(
        json.loads((text_dir / "zh_hans.json").read_text(encoding="utf-8"))["entries"]
    )
    for folder in ("ui", "story_modern"):
        path = text_dir / folder / "zh_hans.json"
        if path.is_file():
            package = json.loads(path.read_text(encoding="utf-8"))["entries"]
            entries.update(
                {
                    k: v
                    for k, v in package.items()
                    if folder != "ui" or is_reviewable_ui(v)
                }
            )
    return entries


NEWLINE_MARK = "⏎"


def make_record(
    text_id: str, entry: dict, final: str, reviewer: str, date: str
) -> dict:
    """由定稿生成一条记录：与当前文本相同记 confirm，否则记 rewrite。

    final 里用 ⏎ 标出换行控制的位置；定稿先经 #316 简体规范化（句号、异体字）。
    条目含换行以外的控制时不能由 ⏎ 推定位置，直接报错，需人工给出 controls_at。
    """
    from tools.text.hans_rules import normalize

    controls = entry.get("controls", [])
    if any(c.get("kind") != "NEWLINE" for c in controls):
        raise ValueError(f"条目含换行以外的控制，需人工定位：{text_id}")
    plain, marks = "", []
    for char in final:
        if char == NEWLINE_MARK:
            marks.append(len(plain))
        else:
            plain += char
    if len(marks) != len(controls):
        raise ValueError(f"定稿的换行个数与条目不符：{text_id}")
    probe = {
        "text": plain,
        "controls": [{"at": at, "kind": "NEWLINE"} for at in marks],
        "bindings": [],
    }
    probe = normalize(text_id, probe)[0]
    target = rewritten(entry, probe["text"], [c["at"] for c in probe["controls"]])
    row = {
        "date": date,
        "locale": REVIEW_LOCALE,
        "reviewer": reviewer,
        "status": "approved",
        "text_id": text_id,
    }
    if fingerprint(target) == fingerprint(entry):
        return {**row, "action": "confirm", "sha256": fingerprint(entry)}
    return {
        **row,
        "action": "rewrite",
        "base_sha256": fingerprint(entry),
        "controls_at": [c["at"] for c in target["controls"]],
        "sha256": fingerprint(target),
        "text": target["text"],
    }


def write_records(review_dir: Path, rows: dict[str, list[dict]]) -> None:
    """按批次并入 records/<批次>.json；同一 text_id 的旧记录被新记录取代。"""
    directory = review_dir / "records"
    directory.mkdir(parents=True, exist_ok=True)
    for batch, new in sorted(rows.items()):
        path = directory / f"{batch}.json"
        old = (
            json.loads(path.read_text(encoding="utf-8"))["records"]
            if path.is_file()
            else []
        )
        replaced = {row["text_id"] for row in new}
        merged = [r for r in old if r["text_id"] not in replaced] + new
        document = {
            "schema": RECORDS_SCHEMA,
            "version": SCHEMA_VERSION,
            "batch": batch,
            "records": sorted(merged, key=lambda r: r["text_id"]),
        }
        path.write_bytes(json_bytes(document))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    plan = sub.add_parser("plan", help="由内容构建产物生成批次划分")
    status = sub.add_parser("status", help="统计复核覆盖")
    record = sub.add_parser("record", help="由定稿清单生成 confirm/rewrite 记录")
    bulk = sub.add_parser("confirm", help="把尚无记录的条目按现状整体记为 confirm")
    for command in (plan, status, record, bulk):
        command.add_argument("--data", type=Path, required=True, help="data 目录")
    plan.add_argument("--out", type=Path, required=True)
    for command in (status, record, bulk):
        command.add_argument(
            "--review",
            type=Path,
            default=Path(__file__).resolve().parents[2] / "content/text/review",
        )
    record.add_argument(
        "--finals",
        type=Path,
        required=True,
        help="JSON 列表 [{text_id, final}]，final 用 ⏎ 标换行；不入库",
    )
    for command in (record, bulk):
        command.add_argument("--reviewer", required=True)
        command.add_argument("--date", required=True)
    bulk.add_argument(
        "--exclude",
        type=Path,
        help="不整体确认的 text_id 列表（JSON），例如预审标出、尚未定夺的条目",
    )
    bulk.add_argument("--basis", required=True, help="确认依据，写进每条记录")
    args = parser.parse_args()
    entries = reviewable_entries(args.data / "text")
    if args.command == "plan":
        document = {
            "description": "简体复核批次（DEC-TEXT-REVIEW）；成员按来源与首末 text_id 重算，"
            "由 tools/text/review.py plan 生成。已开审的批次不要重新切分。",
            "schema": BATCHES_SCHEMA,
            "version": SCHEMA_VERSION,
            "batches": plan_batches(sorted(entries)),
        }
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_bytes(json_bytes(document))
        print(
            json.dumps({"batches": len(document["batches"]), "entries": len(entries)})
        )
        return 0
    batches = json.loads((args.review / "batches.json").read_text(encoding="utf-8"))
    membership, plan_state = resolve_batches(batches, list(entries))
    if args.command in ("record", "confirm"):
        if not DATE.match(args.date):
            raise ValueError("日期格式应为 YYYY-MM-DD")
        # 记录必须按未合入记录的机器文本生成，否则改写过的条目会被当成现状确认。
        applied = sorted(x for x, e in entries.items() if e.get("review") == "approved")
        if applied:
            raise ValueError(
                f"数据已合入 {len(applied)} 条复核记录，请用不含记录的构建"
            )
        batch_of = {x: b for b, members in membership.items() for x in members}
    if args.command == "confirm":
        recorded = set(load_records(args.review / "records"))
        excluded = (
            set(json.loads(args.exclude.read_text(encoding="utf-8")))
            if args.exclude
            else set()
        )
        rows = {}
        for text_id in sorted(set(batch_of) - recorded - excluded):
            row = {
                "action": "confirm",
                "basis": args.basis,
                "date": args.date,
                "locale": REVIEW_LOCALE,
                "reviewer": args.reviewer,
                "sha256": fingerprint(entries[text_id]),
                "status": "approved",
                "text_id": text_id,
            }
            rows.setdefault(batch_of[text_id], []).append(row)
        write_records(args.review, rows)
        print(
            json.dumps(
                {
                    "confirmed": sum(map(len, rows.values())),
                    "already_recorded": len(recorded),
                    "excluded": len(excluded & set(batch_of) - recorded),
                },
                ensure_ascii=False,
            )
        )
        return 0
    if args.command == "record":
        rows: dict[str, list[dict]] = {}
        finals = json.loads(args.finals.read_text(encoding="utf-8"))
        for item in finals:
            text_id = item["text_id"]
            if text_id not in entries or text_id not in batch_of:
                raise ValueError(f"定稿指向不存在或未分批的文本：{text_id}")
            row = make_record(
                text_id, entries[text_id], item["final"], args.reviewer, args.date
            )
            rows.setdefault(batch_of[text_id], []).append(row)
        write_records(args.review, rows)
        counts = {
            action: sum(r["action"] == action for v in rows.values() for r in v)
            for action in ACTIONS
        }
        print(json.dumps({"batches": len(rows), **counts}, ensure_ascii=False))
        return 0
    stats = apply_review(entries, load_records(args.review / "records"), membership)
    print(json.dumps({**stats, **plan_state}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
