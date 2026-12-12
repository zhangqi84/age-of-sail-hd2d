"""统计复核记录里仍待线 3（文本线）复核的条目（DEC-TEXT-REVIEW）。

其他线用 review_fix 补记录时，依据自动带“待线 3 复核”；线 3 复核后改署文本线。
每个 PR 的 lint 只打印条数、不失败；出 RC 包前用 --strict 作硬闸，必须为 0。

用法：python3 tools/text/pending_line3.py [--review 目录] [--strict]
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

MARK = "待线 3 复核"
DEFAULT_REVIEW = Path(__file__).resolve().parents[2] / "content/text/review"


def pending_line3(review_dir: Path) -> list[dict]:
    """返回依据里带“待线 3 复核”的记录：text_id、reviewer、date、批次文件名。"""
    rows = []
    for path in sorted((review_dir / "records").glob("*.json")):
        document = json.loads(path.read_text(encoding="utf-8"))
        for record in document["records"]:
            if MARK in record.get("basis", ""):
                rows.append(
                    {
                        "text_id": record["text_id"],
                        "reviewer": record.get("reviewer", ""),
                        "date": record.get("date", ""),
                        "file": path.name,
                    }
                )
    hant = review_dir / "zh_hant_rewrites.json"
    if hant.is_file():
        document = json.loads(hant.read_text(encoding="utf-8"))
        for record in document["rewrites"]:
            if MARK in record.get("basis", ""):
                rows.append(
                    {
                        "text_id": record["text_id"],
                        "reviewer": record.get("reviewer", ""),
                        "date": record.get("date", ""),
                        "file": hant.name,
                    }
                )
    return rows


def summary(rows: list[dict]) -> str:
    """一行摘要：总数与按署名分布。"""
    by_reviewer: dict[str, int] = {}
    for row in rows:
        by_reviewer[row["reviewer"]] = by_reviewer.get(row["reviewer"], 0) + 1
    detail = "、".join(f"{name} {count}" for name, count in sorted(by_reviewer.items()))
    return f"待线 3 复核 {len(rows)} 条" + (f"（{detail}）" if detail else "")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--review", type=Path, default=DEFAULT_REVIEW)
    parser.add_argument(
        "--strict", action="store_true", help="非 0 时失败（出 RC 包前的门槛）"
    )
    parser.add_argument("--list", action="store_true", help="逐条列出 text_id")
    args = parser.parse_args()
    rows = pending_line3(args.review)
    print(summary(rows))
    if args.list:
        for row in rows:
            print(
                f"  {row['text_id']}\t{row['reviewer']}\t{row['date']}\t{row['file']}"
            )
    if args.strict and rows:
        print("出包门槛：待线 3 复核必须为 0，请线 3 复核后改署文本线")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
