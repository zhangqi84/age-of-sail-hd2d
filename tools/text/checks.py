"""DEC-TEXT-REVIEW 第 1 级：简体文案全量机检。

检查项（check 字段）：
- font_missing：字符不在 HD 界面字库（content/fonts/font_config.json 的 hd 段，发布包所用）里；
  换行与制表符（行情表排版用）不算；
- glyph_marker：转录中仍是未定字形的原字码标记（⟦CODE:xxxx⟧）；
- placeholder_mismatch / control_mismatch / control_position / control_order：
  占位符与控制符的个数、格式、顺序和相对位置与繁体原文（zh_Hant_original）不一致；
- binding_missing / binding_unbound：数据表、初始状态、剧情事件、界面别名、剧情改写和
  core/game 代码引用的 text_id 或 ui: 键缺失，或界面键尚未绑定原文；
- length_grew / exceeds_field / length_new_copy：简体比繁体原文宽（整条或某行），定长字段
  超容量，新写文案比被改写原文或原版最宽菜单文案宽；
- structure_mismatch：三个中文包、界面包和改写包的条目集合、绑定、控制、别名结构不一致；
- residual_traditional / non_chinese_converted：简体残留繁体字，日文等非中文图像文字被繁简转换；
- residual_variant：简体仍有 #316 规范化词表里的异体字或旧词（如“甚么”“砲”、助词“著”）、
  名字间的分隔点 •，或新增文案里的「」；
- legacy_punctuation / trailing_padding：原版排版遗留（U+2024 句点、行尾补齐空格），供改写参考。

输出只含 text_id、语言、检查项、严重度和数字/码位明细，不含原文，可以入库。
"""

import argparse
import json
import re
import sys
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from opencc import OpenCC

from tools.content.evidence import json_bytes
from tools.text.font_cmap import codepoints, hd_fonts
from tools.text.hans_rules import residual as residual_variants

REPO = Path(__file__).resolve().parents[2]
SCHEMA = "text_machine_check"
SCHEMA_VERSION = 1
LOCALES = ("zh_hans", "zh_hant", "zh_hant_original")
FONT_LOCALE = {
    "zh_hans": "zh_Hans",
    "zh_hant": "zh_Hant",
    "zh_hant_original": "zh_Hant",
}
PLACEHOLDER = re.compile(r"\{(\d+):([^{}]+)\}")
TEXT_REF = re.compile(r"^dos-zh:[^:]+:byte:[0-9A-F]{8}$")
CODE_REF = re.compile(r'"(dos-zh:[A-Za-z0-9_.]+:byte:[0-9A-F]{8})"')
KANA = re.compile(r"[぀-ヿ]")
# 转录里未能确定字形的原字码（如 ⟦CODE:D8C6⟧），流水线原样保留，不能直接显示。
GLYPH_MARKER = re.compile(r"⟦CODE:[0-9A-F]{4}⟧")
SEVERITY = {
    "font_missing": "error",
    "glyph_marker": "error",
    "placeholder_mismatch": "error",
    "control_mismatch": "error",
    "control_position": "error",
    "control_order": "error",
    "binding_missing": "error",
    "structure_mismatch": "error",
    "exceeds_field": "error",
    "binding_unbound": "warning",
    "length_grew": "warning",
    "length_new_copy": "warning",
    "residual_traditional": "warning",
    "residual_variant": "warning",
    "non_chinese_converted": "warning",
    "legacy_punctuation": "info",
    "trailing_padding": "info",
}
# NAME.TBL 每个姓名片段占 13 字节（含终止 0），见 tools/content/text.py name_part_index。
FIELD_WIDTH = {"NAME.TBL": 12}


def _load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def load_text(text_dir: Path) -> dict:
    """读取 data/text：三个中文包，以及界面包、剧情改写包（简繁）。"""
    packages = {loc: _load(text_dir / f"{loc}.json") for loc in LOCALES}
    extra = {}
    for folder in ("ui", "story_modern"):
        extra[folder] = {
            loc: _load(text_dir / folder / f"{loc}.json")["entries"]
            for loc in ("zh_hans", "zh_hant")
            if (text_dir / folder / f"{loc}.json").is_file()
        }
    return {"packages": packages, **extra}


def width(text: str) -> int:
    """显示宽度：全角/宽字符记 2，其余记 1；占位符按格式里的最小宽度计。

    东亚宽度为 A（歧义）的符号（`․`、`…`、`“”` 等）在原版里都是 Big5 双字节，
    也记 2；否则 `․` 换成 `。` 会被误报为变宽（#316）。
    """
    total = 0
    for part in re.split(r"(\{\d+:[^{}]+\})", text):
        match = PLACEHOLDER.fullmatch(part)
        if match:
            digits = re.match(r"-?0?(\d+)", match.group(2))
            total += int(digits.group(1)) if digits else 0
            continue
        total += sum(
            2 if unicodedata.east_asian_width(ch) in "WFA" else 1
            for ch in part
            if ch != "\n"
        )
    return total


def lines(entry: dict) -> list[str]:
    """按 NEWLINE 控制和文中换行切行。"""
    text, cuts = entry["text"], []
    for control in entry.get("controls", []):
        if control.get("kind") == "NEWLINE":
            cuts.append(control["at"])
    result, start = [], 0
    for cut in sorted(cuts):
        result.append(text[start:cut])
        start = cut
    result.append(text[start:])
    return [piece for chunk in result for piece in chunk.split("\n")]


class Report:
    def __init__(self) -> None:
        self.issues: list[dict] = []
        self.codepoints: dict[str, set[str]] = defaultdict(set)

    def add(self, text_id: str, locale: str, check: str, **detail) -> None:
        row = {
            "check": check,
            "locale": locale,
            "severity": SEVERITY[check],
            "text_id": text_id,
        }
        if detail:
            row["detail"] = detail
        self.issues.append(row)


def _binding_view(entry: dict) -> list:
    return [(b["index"], b["format"], b["source"]) for b in entry.get("bindings", [])]


def _control_view(entry: dict) -> list:
    return [(c.get("kind"), c.get("raw_hex")) for c in entry.get("controls", [])]


def _placeholders_before(entry: dict) -> list[int]:
    text = entry["text"]
    return [
        len(PLACEHOLDER.findall(text[: control["at"]]))
        for control in entry.get("controls", [])
    ]


def check_structure(data: dict, report: Report) -> None:
    packages = {k: v["entries"] for k, v in data["packages"].items()}
    every = set().union(*packages.values())
    for loc, entries in packages.items():
        for text_id in sorted(every - set(entries)):
            report.add(text_id, loc, "structure_mismatch", field="missing_entry")
    names = [
        json.dumps(v.get("name_parts"), sort_keys=True)
        for v in data["packages"].values()
    ]
    if len(set(names)) != 1:
        report.add("name_parts", "zh_hans", "structure_mismatch", field="name_parts")
    hans, hant = packages["zh_hans"], packages["zh_hant"]
    for text_id in sorted(set(hans) & set(hant)):
        a, b = hans[text_id], hant[text_id]
        for field, view in (
            (
                "bindings",
                lambda e: [
                    (x["index"], x["format"], x["source"], x.get("source_token"))
                    for x in e.get("bindings", [])
                ],
            ),
            (
                "controls",
                lambda e: [
                    (c.get("kind"), c.get("raw_hex"), c.get("source_token"))
                    for c in e.get("controls", [])
                ],
            ),
            ("literal_tokens", lambda e: e.get("literal_tokens", [])),
            ("source_sha256", lambda e: e.get("source_sha256")),
        ):
            if view(a) != view(b):
                report.add(text_id, "zh_hans", "structure_mismatch", field=field)
    for folder in ("ui", "story_modern"):
        pair = data.get(folder, {})
        if set(pair) != {"zh_hans", "zh_hant"}:
            report.add(folder, "zh_hans", "structure_mismatch", field="missing_package")
            continue
        a, b = pair["zh_hans"], pair["zh_hant"]
        for key in sorted(set(a) ^ set(b)):
            report.add(
                key,
                "zh_hans" if key not in a else "zh_hant",
                "structure_mismatch",
                field="missing_entry",
            )
        for key in sorted(set(a) & set(b)):
            x, y = a[key], b[key]
            for field in ("text_id", "variants", "rewrite_of"):
                if x.get(field) != y.get(field):
                    report.add(key, "zh_hans", "structure_mismatch", field=field)
            if (
                "text" in x
                and "text" in y
                and sorted(PLACEHOLDER.findall(x["text"]))
                != sorted(PLACEHOLDER.findall(y["text"]))
            ):
                report.add(key, "zh_hans", "placeholder_mismatch", against="zh_hant")
            if len(x.get("controls", [])) != len(y.get("controls", [])):
                report.add(key, "zh_hans", "structure_mismatch", field="controls")


def check_controls(data: dict, report: Report) -> None:
    original = data["packages"]["zh_hant_original"]["entries"]
    for loc in ("zh_hans", "zh_hant"):
        for text_id, entry in sorted(data["packages"][loc]["entries"].items()):
            source = original.get(text_id)
            if source is None:
                continue
            actual = [(i, f) for i, f in PLACEHOLDER.findall(entry["text"])]
            expected = [(str(i), f) for i, f, _ in _binding_view(entry)]
            if _binding_view(entry) != _binding_view(source):
                report.add(text_id, loc, "placeholder_mismatch", against="bindings")
            elif actual != expected:
                report.add(text_id, loc, "placeholder_mismatch", against="text_order")
            if _control_view(entry) != _control_view(source):
                report.add(text_id, loc, "control_mismatch")
                continue
            ats = [c["at"] for c in entry.get("controls", [])]
            if any(not 0 <= at <= len(entry["text"]) for at in ats) or ats != sorted(
                ats
            ):
                report.add(text_id, loc, "control_position")
            elif _placeholders_before(entry) != _placeholders_before(source):
                report.add(text_id, loc, "control_order")
    # 剧情改写只核对占位符集合与被改写原文一致；顺序可随句式调整。
    rewrites = data.get("story_modern", {}).get("zh_hans", {})
    hans = data["packages"]["zh_hans"]["entries"]
    for key, entry in sorted(rewrites.items()):
        target = hans.get(entry.get("rewrite_of", ""))
        if target is None:
            continue
        if sorted(set(PLACEHOLDER.findall(entry["text"]))) != sorted(
            set(PLACEHOLDER.findall(target["text"]))
        ):
            report.add(key, "zh_hans", "placeholder_mismatch", against="rewrite_of")


def _walk(node, found: set) -> None:
    if isinstance(node, dict):
        for value in node.values():
            _walk(value, found)
    elif isinstance(node, list):
        for value in node:
            _walk(value, found)
    elif isinstance(node, str) and TEXT_REF.match(node):
        found.add(node)


def references(data_dir: Path, repo: Path, data: dict) -> dict[str, set[str]]:
    """收集所有对原文 text_id 的引用：引用者（相对路径或包名）→ text_id 集合。"""
    result: dict[str, set[str]] = defaultdict(set)
    files = [
        data_dir / "initial_state.json",
        *sorted((data_dir / "tables").glob("*.json")),
    ]
    files += sorted((data_dir / "events").glob("*.json"))
    for path in files:
        if path.is_file():
            _walk(_load(path), result[path.relative_to(data_dir).as_posix()])
    for folder in ("ui", "story_modern"):
        for loc, entries in data.get(folder, {}).items():
            for entry in entries.values():
                _walk(
                    {k: entry.get(k) for k in ("text_id", "variants", "rewrite_of")},
                    result[f"text/{folder}/{loc}.json"],
                )
    for root in ("core", "game"):
        for path in sorted((repo / root).rglob("*.gd")):
            found = set(CODE_REF.findall(path.read_text(encoding="utf-8")))
            if found:
                result[path.relative_to(repo).as_posix()].update(found)
    return result


def check_bindings(data_dir: Path, repo: Path, data: dict, report: Report) -> dict:
    refs = references(data_dir, repo, data)
    for user, ids in sorted(refs.items()):
        for text_id in sorted(ids):
            for loc in LOCALES:
                if text_id not in data["packages"][loc]["entries"]:
                    report.add(text_id, loc, "binding_missing", referenced_by=user)
    from tools.ci.ui_coverage import report as ui_report

    for loc in ("zh_hans", "zh_hant"):
        if (repo / f"content/text/ui/{loc}.json").is_file():
            for key, users in sorted(ui_report(repo, loc)["missing"].items()):
                report.add(key, loc, "binding_missing", referenced_by=users[0])
    for key, entry in sorted(data.get("ui", {}).get("zh_hans", {}).items()):
        if entry.get("binding_status") in ("unbound", "blocked"):
            report.add(
                key, "zh_hans", "binding_unbound", status=entry["binding_status"]
            )
    return {
        "referencing_files": len(refs),
        "referenced_text_ids": len(set().union(*refs.values())) if refs else 0,
    }


def check_length(data: dict, report: Report) -> dict:
    """原版正文由文本框自动折行，没有统一行宽；所以按三类风险检查：

    1. 与繁体原文比：任一行或整条的显示宽度变宽（繁体 Big5 一字两字节，宽度即原跨度字节数），
       定长表项、菜单和名字栏可能放不下；
    2. 定长字段：NAME.TBL 姓名片段最多 12 字节；
    3. 新写文案：剧情改写比被改写原文宽、界面菜单键比原版最宽菜单文案宽。
    """
    original = data["packages"]["zh_hant_original"]["entries"]
    menu_limit = max(
        (
            width(e["text"])
            for k, e in original.items()
            if k.startswith("dos-zh:MENU.DAT:")
        ),
        default=0,
    )
    for loc in ("zh_hans", "zh_hant"):
        for text_id, entry in sorted(data["packages"][loc]["entries"].items()):
            source = original.get(text_id)
            if source is None:
                continue
            ours, theirs = lines(entry), lines(source)
            grew = [
                i for i, (a, b) in enumerate(zip(ours, theirs)) if width(a) > width(b)
            ]
            if grew or width(entry["text"]) > width(source["text"]):
                report.add(
                    text_id,
                    loc,
                    "length_grew",
                    lines=grew,
                    width=width(entry["text"]),
                    source_width=width(source["text"]),
                )
            capacity = FIELD_WIDTH.get(
                text_id.split(":")[1] if text_id.count(":") >= 3 else ""
            )
            if capacity is not None and width(entry["text"]) > capacity:
                report.add(
                    text_id,
                    loc,
                    "exceeds_field",
                    width=width(entry["text"]),
                    capacity=capacity,
                )
    for loc, entries in data.get("story_modern", {}).items():
        for key, entry in sorted(entries.items()):
            source = original.get(entry.get("rewrite_of", ""))
            if source is not None and width(entry["text"]) > width(source["text"]):
                report.add(
                    key,
                    loc,
                    "length_new_copy",
                    width=width(entry["text"]),
                    limit=width(source["text"]),
                    against="rewrite_of",
                )
    for loc, entries in data.get("ui", {}).items():
        for key, entry in sorted(entries.items()):
            if key.startswith("ui:menu.") and "text" in entry:
                if max(map(width, lines(entry))) > menu_limit:
                    report.add(
                        key,
                        loc,
                        "length_new_copy",
                        width=max(map(width, lines(entry))),
                        limit=menu_limit,
                        against="menu",
                    )
    return {"menu": menu_limit}


def check_conversion(data: dict, report: Report) -> None:
    converter, cache = OpenCC("t2s"), {}

    def residual(text: str) -> list[str]:
        found = []
        for ch in set(PLACEHOLDER.sub("", text)):
            if "一" <= ch <= "鿿" or "㐀" <= ch <= "䶿":
                if ch not in cache:
                    cache[ch] = converter.convert(ch) != ch
                if cache[ch]:
                    found.append(f"U+{ord(ch):04X}")
        return sorted(found)

    hans = data["packages"]["zh_hans"]["entries"]
    hant = data["packages"]["zh_hant"]["entries"]
    sources = [(k, v, "zh_hans") for k, v in sorted(hans.items())]
    for folder in ("ui", "story_modern"):
        sources += [
            (k, v, "zh_hans")
            for k, v in sorted(data.get(folder, {}).get("zh_hans", {}).items())
            if "text" in v
        ]
    for text_id, entry, loc in sources:
        found = residual(entry["text"])
        if found:
            report.add(text_id, loc, "residual_traditional", codepoints=found)
        variants = residual_variants(
            entry["text"], new_copy=text_id.startswith(("ui:", "story:"))
        )
        if variants:
            report.add(text_id, loc, "residual_variant", rules=variants)
        if (
            KANA.search(entry["text"])
            and text_id in hant
            and hant[text_id]["text"] != entry["text"]
        ):
            report.add(text_id, loc, "non_chinese_converted")
        if "․" in entry["text"]:
            report.add(text_id, loc, "legacy_punctuation", codepoints=["U+2024"])
        if any(line != line.rstrip(" 　") for line in lines(entry)):
            report.add(text_id, loc, "trailing_padding")


def check_font(data: dict, fonts: dict[str, set[int]], report: Report) -> None:
    def scan(text_id: str, entry: dict, loc: str) -> None:
        covered = fonts[FONT_LOCALE[loc]]
        markers = GLYPH_MARKER.findall(entry["text"])
        if markers:
            report.add(text_id, loc, "glyph_marker", count=len(markers))
        missing = sorted(
            {
                f"U+{ord(ch):04X}"
                for ch in GLYPH_MARKER.sub("", PLACEHOLDER.sub("", entry["text"]))
                if ch not in "\n\t" and ord(ch) not in covered
            }
        )
        if missing:
            report.add(text_id, loc, "font_missing", codepoints=missing)
            report.codepoints[FONT_LOCALE[loc]].update(missing)

    for loc in LOCALES:
        for text_id, entry in sorted(data["packages"][loc]["entries"].items()):
            scan(text_id, entry, loc)
    for folder in ("ui", "story_modern"):
        for loc, entries in data.get(folder, {}).items():
            for key, entry in sorted(entries.items()):
                if "text" in entry:
                    scan(key, entry, loc)


def run(
    data_dir: Path, repo: Path = REPO, fonts: dict[str, set[int]] | None = None
) -> dict:
    data = load_text(data_dir / "text")
    if fonts is None:
        fonts = {
            loc: codepoints(path.read_bytes()) for loc, path in hd_fonts(repo).items()
        }
    report = Report()
    check_structure(data, report)
    check_controls(data, report)
    bindings = check_bindings(data_dir, repo, data, report)
    limits = check_length(data, report)
    check_conversion(data, report)
    check_font(data, fonts, report)
    issues = sorted(
        report.issues, key=lambda r: (r["check"], r["locale"], r["text_id"])
    )
    by_check = {}
    for check in SEVERITY:
        rows = [r for r in issues if r["check"] == check]
        by_check[check] = {
            "entries": len({(r["locale"], r["text_id"]) for r in rows}),
            "issues": len(rows),
            "severity": SEVERITY[check],
        }
    manifest = data_dir / "manifest.json"
    counts = {loc: len(p["entries"]) for loc, p in data["packages"].items()}
    for folder in ("ui", "story_modern"):
        counts.update(
            {f"{folder}/{loc}": len(v) for loc, v in data.get(folder, {}).items()}
        )
    return {
        "bindings": bindings,
        "data_version": _load(manifest).get("data_version", "")
        if manifest.is_file()
        else "",
        "font_missing_codepoints": {
            k: sorted(v) for k, v in sorted(report.codepoints.items())
        },
        "issues": issues,
        "line_width_limits": limits,
        "schema": SCHEMA,
        "summary": {
            "by_check": by_check,
            "by_severity": dict(sorted(Counter(r["severity"] for r in issues).items())),
            "entries": counts,
        },
        "version": SCHEMA_VERSION,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--data", type=Path, required=True, help="内容构建产物 data 目录"
    )
    parser.add_argument("--repo", type=Path, default=REPO)
    parser.add_argument("--out", type=Path, help="问题清单 JSON 输出路径")
    parser.add_argument("--fail-on-error", action="store_true")
    args = parser.parse_args()
    result = run(args.data, args.repo)
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_bytes(json_bytes(result))
    print(json.dumps(result["summary"], ensure_ascii=False, indent=2))
    errors = result["summary"]["by_severity"].get("error", 0)
    return 1 if args.fail_on_error and errors else 0


if __name__ == "__main__":
    raise SystemExit(main())
