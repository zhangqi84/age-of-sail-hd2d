"""DEC-TEXT-REVIEW 第 2 级：按批次导出主导预审用的本地审阅文件。

每批一个 HTML：text_id、繁体原文（有校勘时另列校勘后）、当前简体、机检结果、复核状态；
同时导出同名 TSV（每列独立、制表符分隔），供脚本或模型预审直接读取，不必再从 HTML 转换。
导出含原版文本，只能写到 scratchpad 或 local/，不得入库；仓库只提交本脚本。

verify_flags() 核对预审标记的 text_id：标记的 id 形如“批次#序号”，序号对应批次成员
顺序；text_id 与序号不符（例如抄成相邻一行的 id）就报出，并给出按序号与按文本反查的 id。
"""

import argparse
import html
import json
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.text import checks
from tools.text.review import (
    is_reviewable_ui,
    load_records,
    resolve_batches,
)

REPO = Path(__file__).resolve().parents[2]
STYLE = """
body{font:14px/1.6 system-ui,"PingFang SC","Noto Sans CJK SC",sans-serif;margin:16px;
background:#fbfaf7;color:#222}
table{border-collapse:collapse;width:100%;table-layout:fixed}
th,td{border:1px solid #ccc;padding:4px 6px;vertical-align:top;word-break:break-all}
th{background:#eee;position:sticky;top:0}
td.id{font:12px ui-monospace,monospace;width:15%}
td.n{width:3%;text-align:right;color:#888}
.mk{color:#a60;font-size:11px}.err{color:#b00}.warning{color:#a60}.info{color:#888}
tr.flag td{background:#fff4f0}.diff{background:#fff7d6}
"""


def _display(entry: dict | None) -> str:
    """按控制位置插入可见标记：换行 ⏎，其他控制 ⟨控⟩。"""
    if entry is None:
        return ""
    text = entry.get("text", "")
    marks = sorted(entry.get("controls", []), key=lambda c: c["at"], reverse=True)
    pieces, end = [], len(text)
    for control in marks:
        at = control["at"]
        pieces.append(html.escape(text[at:end]))
        sign = "⏎" if control.get("kind") == "NEWLINE" else "⟨控⟩"
        pieces.append(f'<span class="mk">{sign}</span>')
        end = at
    pieces.append(html.escape(text[:end]))
    return "".join(reversed(pieces)).replace("\n", '<span class="mk">⏎</span>')


def plain(entry: dict | None) -> str:
    """纯文本版 _display：控制位置插 ⏎ / ⟨控⟩，文中换行也记 ⏎；用于 TSV 与核对。"""
    if entry is None:
        return ""
    text = entry.get("text", "")
    for control in sorted(entry.get("controls", []), key=lambda c: -c["at"]):
        sign = "⏎" if control.get("kind") == "NEWLINE" else "⟨控⟩"
        text = text[: control["at"]] + sign + text[control["at"] :]
    return text.replace("\n", "⏎").replace("\t", " ")


TSV_HEADER = ("n", "text_id", "state", "original", "corrected", "hans", "checks")


def render_tsv(members: list[str], rows: dict, issues: dict, records: dict) -> str:
    """每列独立的 TSV：序号、text_id、复核状态、繁体原文、校勘或改写后繁体、简体、机检。"""
    lines = ["\t".join(TSV_HEADER)]
    for number, text_id in enumerate(members, 1):
        row = rows[text_id]
        original, hant, hans = row["original"], row["hant"], row["hans"]
        corrected = ""
        if hant is not None and (
            original is None or hant["text"] != original["text"] or "rewrite_of" in row
        ):
            corrected = plain(hant)
        record = records.get(text_id)
        state = "approved" if record else hans.get("review", "machine")
        found = ",".join(f"{r['locale']}:{r['check']}" for r in issues.get(text_id, []))
        lines.append(
            "\t".join(
                (
                    str(number),
                    text_id,
                    state,
                    plain(original),
                    corrected,
                    plain(hans),
                    found,
                )
            )
        )
    return "\n".join(lines) + "\n"


def verify_flags(flags: list[dict], membership: dict, rows: dict) -> list[dict]:
    """核对预审标记的 text_id 与“批次#序号”一致；返回不一致的条目（只含 ID，不含原文）。

    by_number 是序号对应的 text_id；by_text 是批次内简体文本（含 ⏎ 标记）与标记 cur
    相同的 text_id。文本可能已被后续规则或改写改动，所以以序号为准，文本只作旁证。
    """
    result = []
    for flag in flags:
        batch, _, number = flag["id"].rpartition("#")
        members = membership.get(batch)
        if members is None or not number.isdigit():
            result.append(
                {
                    "id": flag["id"],
                    "text_id": flag["text_id"],
                    "reason": "批次或序号无效",
                }
            )
            continue
        index = int(number) - 1
        expected = members[index] if 0 <= index < len(members) else None
        if expected == flag["text_id"]:
            continue
        by_text = [x for x in members if plain(rows[x]["hans"]) == flag.get("cur", "")]
        result.append(
            {
                "id": flag["id"],
                "text_id": flag["text_id"],
                "by_number": expected,
                "by_text": by_text,
                "reason": "text_id 与序号不符" if expected else "序号越界",
            }
        )
    return result


def _issues_cell(rows: list[dict]) -> str:
    cells = []
    for row in rows:
        detail = row.get("detail", {})
        extra = ""
        if detail:
            extra = " " + html.escape(json.dumps(detail, ensure_ascii=False))
        if "codepoints" in detail:
            extra += " " + html.escape(
                "".join(chr(int(c[2:], 16)) for c in detail["codepoints"])
            )
        cells.append(
            f'<div class="{row["severity"]}">{row["locale"]} · {row["check"]}{extra}</div>'
        )
    return "".join(cells)


def _sources(data: dict) -> dict[str, dict]:
    """text_id → 繁体原文、校勘后繁体、当前简体及附加信息。"""
    packages = {k: v["entries"] for k, v in data["packages"].items()}
    rows = {}
    for text_id, entry in packages["zh_hans"].items():
        rows[text_id] = {
            "hans": entry,
            "hant": packages["zh_hant"].get(text_id),
            "original": packages["zh_hant_original"].get(text_id),
        }
    for folder in ("ui", "story_modern"):
        pair = data.get(folder, {})
        for key, entry in pair.get("zh_hans", {}).items():
            if folder == "ui" and not is_reviewable_ui(entry):
                continue
            row = {
                "hans": entry,
                "hant": pair.get("zh_hant", {}).get(key),
                "original": None,
            }
            if entry.get("rewrite_of"):
                row["rewrite_of"] = entry["rewrite_of"]
                row["original"] = packages["zh_hant_original"].get(entry["rewrite_of"])
            rows[key] = row
    return rows


def render_batch(
    batch: dict, members: list[str], rows: dict, issues: dict, records: dict
) -> str:
    body = []
    for number, text_id in enumerate(members, 1):
        row = rows[text_id]
        original, hant, hans = row["original"], row["hant"], row["hans"]
        corrected = ""
        if (
            hant is not None
            and original is not None
            and hant["text"] != original["text"]
        ):
            corrected = f'<div class="diff">校勘后：{_display(hant)}</div>'
        if "rewrite_of" in row:
            corrected = (
                f'<div class="mk">改写自 {html.escape(row["rewrite_of"])}</div>'
                + f'<div class="diff">繁体改写：{_display(hant)}</div>'
            )
        elif original is None and hant is not None:
            corrected = f"<div>{_display(hant)}</div>"
        found = issues.get(text_id, [])
        flagged = any(r["severity"] in ("error", "warning") for r in found)
        record = records.get(text_id)
        state = (
            f"approved（{html.escape(record['reviewer'])} {record['date']}）"
            if record
            else hans.get("review", "machine")
        )
        body.append(
            f'<tr class="{"flag" if flagged else ""}"><td class="n">{number}</td>'
            f'<td class="id">{html.escape(text_id)}<div class="mk">{state}</div></td>'
            f"<td>{_display(original)}{corrected}</td><td>{_display(hans)}</td>"
            f"<td>{_issues_cell(found)}</td><td></td></tr>"
        )
    title = html.escape(f"{batch['id']} {batch['title']}")
    return (
        f'<!doctype html><html lang="zh-Hans"><head><meta charset="utf-8">'
        f'<meta name="viewport" content="width=device-width,initial-scale=1">'
        f"<title>{title}</title><style>{STYLE}</style></head><body>"
        f"<h1>{title}</h1><p>{len(members)} 条；首 {html.escape(batch['first'])}，"
        f"末 {html.escape(batch['last'])}。⏎ 为换行控制，⟨控⟩ 为其他原版控制。</p>"
        '<table><thead><tr><th class="n">#</th><th>text_id / 状态</th><th>繁体原文</th>'
        "<th>当前简体</th><th>机检</th><th>预审意见</th></tr></thead><tbody>"
        + "".join(body)
        + "</tbody></table></body></html>\n"
    )


def export(
    data_dir: Path, out: Path, repo: Path = REPO, report: dict | None = None
) -> dict:
    data = checks.load_text(data_dir / "text")
    report = report or checks.run(data_dir, repo)
    plan = json.loads(
        (repo / "content/text/review/batches.json").read_text(encoding="utf-8")
    )
    rows = _sources(data)
    membership, state = resolve_batches(plan, list(rows))
    records = load_records(repo / "content/text/review/records")
    by_id: dict[str, list[dict]] = {}
    for issue in report["issues"]:
        by_id.setdefault(issue["text_id"], []).append(issue)
    out.mkdir(parents=True, exist_ok=True)
    index = []
    for batch in plan["batches"]:
        members = membership[batch["id"]]
        (out / f"{batch['id']}.html").write_text(
            render_batch(batch, members, rows, by_id, records), encoding="utf-8"
        )
        (out / f"{batch['id']}.tsv").write_text(
            render_tsv(members, rows, by_id, records), encoding="utf-8"
        )
        flagged = sum(
            1
            for x in members
            if any(r["severity"] in ("error", "warning") for r in by_id.get(x, []))
        )
        index.append(
            f'<tr><td><a href="{batch["id"]}.html">{html.escape(batch["id"])}</a></td>'
            f"<td>{html.escape(batch['title'])}</td><td>{len(members)}</td><td>{flagged}</td>"
            f"<td>{sum(1 for x in members if x in records)}</td></tr>"
        )
    summary = report["summary"]["by_check"]
    checks_rows = "".join(
        f"<tr><td>{k}</td><td>{v['severity']}</td><td>{v['entries']}</td></tr>"
        for k, v in summary.items()
    )
    (out / "index.html").write_text(
        '<!doctype html><html lang="zh-Hans"><head><meta charset="utf-8">'
        f"<title>简体复核批次</title><style>{STYLE}</style></head><body>"
        f"<h1>简体复核批次</h1><p>数据版本 {html.escape(report.get('data_version', ''))}；"
        f"过期批次 {len(state['outdated_batches'])}，未分批 {len(state['unbatched'])}。</p>"
        "<table><thead><tr><th>批次</th><th>范围</th><th>条数</th><th>机检标出</th>"
        "<th>已 approved</th></tr></thead><tbody>"
        + "".join(index)
        + "</tbody></table><h2>机检统计</h2><table><thead><tr><th>检查项</th><th>严重度</th>"
        "<th>条目数</th></tr></thead><tbody>"
        + checks_rows
        + "</tbody></table></body></html>\n",
        encoding="utf-8",
    )
    (out / "machine-check.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    return {"batches": len(plan["batches"]), "out": str(out)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--data", type=Path, required=True, help="内容构建产物 data 目录"
    )
    parser.add_argument("--out", type=Path, help="审阅文件输出目录（不得在仓库内）")
    parser.add_argument(
        "--verify-flags",
        type=Path,
        help="预审标记 JSON 列表（含 id=批次#序号、text_id、cur），只核对 text_id，不导出",
    )
    parser.add_argument("--repo", type=Path, default=REPO)
    args = parser.parse_args()
    if args.verify_flags:
        data = checks.load_text(args.data / "text")
        rows = _sources(data)
        plan = json.loads(
            (args.repo / "content/text/review/batches.json").read_text(encoding="utf-8")
        )
        membership, _ = resolve_batches(plan, list(rows))
        flags = json.loads(args.verify_flags.read_text(encoding="utf-8"))
        bad = verify_flags(flags, membership, rows)
        print(
            json.dumps(
                {"flags": len(flags), "mismatched": bad}, ensure_ascii=False, indent=1
            )
        )
        return 1 if bad else 0
    if args.out is None:
        parser.error("需要 --out 或 --verify-flags")
    if args.out.resolve().is_relative_to(
        args.repo.resolve()
    ) and not args.out.resolve().is_relative_to((args.repo / "local").resolve()):
        parser.exit(1, "审阅导出含原文，只能写到仓库外或 local/\n")
    print(json.dumps(export(args.data, args.out, args.repo), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
