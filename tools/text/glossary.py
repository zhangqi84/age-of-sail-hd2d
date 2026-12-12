"""DEC-TEXT-REVIEW 译名对照表草案：从构建产物抽取全部专名并统计出现次数。

生成 docs/text/glossary.json（机读）与 docs/text/glossary.md（人读）。
- 表项专名（source=table）按数据表绑定自动抽取：港口、国家与地区、人物、名人、酒馆女侍、
  随机姓名片段、发现物、物品、船型、商品与酒馆饮品；
- 正文专名（source=text）由主导手工登记在 glossary.json 里，脚本只刷新其出现次数；
- 人工字段（suggested、status、basis、english、note、prereview、candidates、per_text_id、zh_Hant、review、review_date）在重新生成时保留；
  prereview 为主导预审结论，candidates 为待用户选择的候选，per_text_id 为同一写法按 text_id 分别处理的译法。
本脚本只生成对照表，不替换文本；构建时由 approved_names 应用用户审定结果。
已审定行的 current 保留源键，display_by_text_id 另记构建后的显示值，重生成不丢失审定规则。
"""

import argparse
import json
import re
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.content.evidence import Evidence, json_bytes
from tools.text.review import is_reviewable_ui

REPO = Path(__file__).resolve().parents[2]
SCHEMA = "text_glossary_draft"
SCHEMA_VERSION = 1
CATEGORIES = ("港口名", "地名", "人名", "发现物", "物品", "船型", "商品")
STATUSES = ("建议改", "保持", "待定")
ALIGNMENT = "text-catalog/dos-v1/english-alignment.json"
HUMAN_FIELDS = (
    "suggested",
    "status",
    "basis",
    "english",
    "note",
    "prereview",
    "candidates",
    "per_text_id",
    "zh_Hant",
    "review",
    "review_date",
)
PREREVIEWS = ("主导预审：建议改", "主导预审：保持", "待用户选择")
# 国家名：core/flows/combat/combat_text.gd NATION_OFFSETS（MAIN.EXE 国家名数组）。
NATIONS = (0x3D58D, 0x3D594, 0x3D59B, 0x3D5A6, 0x3D5AB, 0x3D5B2, 0x3D5B7)
# 地区名：MESSAGE.DAT 交易地区列表（13 项）与海域大区列表（8 项），按原字节偏移登记。
REGIONS = (
    0x2C8B, 0x2C92, 0x2C97, 0x2C9E, 0x2CA3, 0x2CAA, 0x2CAF, 0x2CB8, 0x2CC1,
    0x2CC6, 0x2CCB, 0x2CD0, 0x2CD7, 0x32CE, 0x32D3, 0x32DA, 0x32DF, 0x32E4,
    0x32E9, 0x32EE, 0x32F5,
)  # fmt: skip


def _load(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def table_terms(data_dir: Path) -> list[tuple[str, str, str]]:
    """返回 (类别, 角色, text_id)，覆盖全部表项专名。"""
    init = _load(data_dir / "initial_state.json")
    tables = data_dir / "tables"
    rows = [("港口名", "港口", p["name_text_id"]) for p in init["port_locations"]]
    rows += [("地名", "国家", f"dos-zh:MAIN.EXE:byte:{x:08X}") for x in NATIONS]
    rows += [("地名", "地区", f"dos-zh:MESSAGE.DAT:byte:{x:08X}") for x in REGIONS]
    for person in init["persons"]:
        rows.append(("人名", "人物名", person["first_name_text_id"]))
        rows.append(("人名", "人物姓", person["last_name_text_id"]))
    rows += [("人名", "名人", x["name_text_id"]) for x in init["notables"]]
    rows += [("人名", "酒馆女侍", x["name_text_id"]) for x in init["pub_npcs"]]
    hans = _load(data_dir / "text/zh_hans.json")
    for part in hans["name_parts"]:
        rows.append(("人名", "随机姓名·名", part["first"]))
        rows.append(("人名", "随机姓名·姓", part["last"]))
    # COLONY.DAT 为“名称、说明”交替的记录，名称在偶数位；条数须与发现物表一致。
    colony = sorted(k for k in hans["entries"] if k.startswith("dos-zh:COLONY.DAT:"))
    discoveries = _load(tables / "discoveries.json")["entries"]
    if len(colony) != 2 * len(discoveries):
        raise ValueError("COLONY.DAT 条数与发现物表不一致")
    rows += [("发现物", "发现物", x) for x in colony[0::2]]
    rows += [
        ("物品", "物品", x["name_text_id"])
        for x in _load(tables / "items.json")["entries"]
    ]
    rows += [
        ("船型", "船型", x["template_name_text_id"])
        for x in _load(tables / "ship_types.json")["entries"]
    ]
    rows += [
        ("商品", "商品", x["name_text_id"])
        for x in _load(tables / "goods.json")["entries"]
    ]
    rows += [
        ("商品", "酒馆饮品", x["name_text_id"])
        for x in _load(tables / "facilities.json")["drinks"]
    ]
    return rows


def corpus(data_dir: Path) -> list[str]:
    """全部简体正文：原版简体包、界面自有文案与剧情改写。"""
    texts = [
        e["text"] for e in _load(data_dir / "text/zh_hans.json")["entries"].values()
    ]
    for folder in ("ui", "story_modern"):
        path = data_dir / "text" / folder / "zh_hans.json"
        if path.is_file():
            texts += [
                e["text"]
                for e in _load(path)["entries"].values()
                if folder != "ui" or is_reviewable_ui(e)
            ]
    return texts


def occurrences(term: str, texts: list[str]) -> dict:
    """在本次构建的简体主包/UI自有文字/剧情现代包中按源键计数。

    entries是含该写法的文本条数，total是各条非重叠子串次数之和；不同text_id重复文字
    分别计数，UI别名不计。已审定行仍用审定前current计数，不是替换次数或全部语义提及。
    """
    hits = [t.count(term) for t in texts]
    return {"entries": sum(1 for h in hits if h), "total": sum(hits)}


def english_names(alignment: list[dict]) -> dict[str, str]:
    """研究英文版对齐（english-alignment.json）：中文 text_id → 英文版同位专名。"""
    return {
        row["chinese_text_id"]: row["english_text"].strip()
        for row in alignment
        if row.get("english_text", "").strip()
    }


def register_scoped_ids(term: dict, entries: dict[str, dict]) -> None:
    """表项绑定与人工审定的正文作用域共同构成text_ids；未知正文ID仍拒绝。"""
    scope = term.get("per_text_id")
    if scope is None:
        return
    if not isinstance(scope, dict) or any(
        not isinstance(key, str) or not key for key in scope
    ):
        raise ValueError("译名 per_text_id 必须是精确 ID 对照表")
    unknown = set(scope) - set(entries)
    if unknown:
        raise ValueError("译名作用域包含不存在的文本ID：" + ", ".join(sorted(unknown)))
    for text_id, proposed in scope.items():
        text = re.sub(r"\{\d+:[^{}]+\}", "", entries[text_id].get("text", ""))
        # 构建产物可能已应用审定替换，接受源键或该 ID 的审定译名，拒绝误绑正文。
        names = [term["current"]]
        if term.get("review") == "user_approved" and isinstance(proposed, str):
            names.append(proposed)
        if not any(name and name in text for name in names):
            raise ValueError("译名作用域正文不含对应名字：" + text_id)
    term["text_ids"] = sorted(set(term.get("text_ids", [])) | set(scope))


def build(
    data_dir: Path, previous: dict | None = None, english: dict[str, str] | None = None
) -> dict:
    original = _load(data_dir / "text/zh_hant_original.json")["entries"]
    hans = _load(data_dir / "text/zh_hans.json")["entries"]
    available_entries = dict(hans)
    for folder in ("ui", "story_modern"):
        path = data_dir / "text" / folder / "zh_hans.json"
        if path.is_file():
            available_entries.update(_load(path)["entries"])
    texts = corpus(data_dir)
    kept = {
        (t["category"], t["original"]): t for t in (previous or {}).get("terms", [])
    }
    terms: dict[tuple[str, str], dict] = {}
    for category, role, text_id in table_terms(data_dir):
        source, current = (
            original[text_id]["text"].strip(),
            hans[text_id]["text"].strip(),
        )
        if not source:
            continue
        old = kept.get((category, source), {})
        # 新词条没有审定前记录，current只能取当前产物（可能已替换）的显示值；
        # 不据此反推原OpenCC结果，需后续人工审定。已有审定行则继续保留固定源键。
        display = current
        # #258：审定后的 current 是下一次构建的源匹配键，不能被本次显示结果覆盖。
        # 同名人物可按 per_text_id 显示不同名字，另记读回值，不将其误判成原文冲突。
        approved = old.get("review") == "user_approved"
        if approved:
            current = old["current"]
        term = terms.setdefault(
            (category, source),
            {
                "category": category,
                "current": current,
                "original": source,
                "roles": [],
                "source": "table",
                "text_ids": [],
            },
        )
        if current != term["current"]:
            raise ValueError(f"同一原版专名转换出不同简体：{text_id}")
        if approved:
            term.setdefault("display_by_text_id", {})[text_id] = display
        if role not in term["roles"]:
            term["roles"].append(role)
        if text_id not in term["text_ids"]:
            term["text_ids"].append(text_id)
    for key, old in kept.items():
        if old.get("source") == "text" and key not in terms:
            terms[key] = {
                k: old[k]
                for k in ("category", "current", "original", "roles", "source")
            } | {"text_ids": []}
    result = []
    for key, term in sorted(
        terms.items(),
        key=lambda kv: (
            CATEGORIES.index(kv[0][0]),
            kv[1]["source"] == "text",
            kv[1]["text_ids"][:1],
            kv[0][1],
        ),
    ):
        old = kept.get(key, {})
        term["occurrences"] = occurrences(term["current"], texts)
        for field in HUMAN_FIELDS:
            if old.get(field):
                term[field] = old[field]
        register_scoped_ids(term, available_entries)
        term["text_ids"].sort()
        aligned = sorted({english[x] for x in term["text_ids"] if x in (english or {})})
        if aligned and not term.get("english"):
            term["english"] = " / ".join(aligned)
        term.setdefault("status", "待定")
        term.setdefault("suggested", "")
        term.setdefault("basis", "")
        if term["status"] not in STATUSES:
            raise ValueError(f"对照表状态非法：{key}")
        if term.get("prereview", PREREVIEWS[0]) not in PREREVIEWS:
            raise ValueError(f"预审结论非法：{key}")
        result.append(term)
    counts = {c: sum(1 for t in result if t["category"] == c) for c in CATEGORIES}
    statuses = {s: sum(1 for t in result if t["status"] == s) for s in STATUSES}
    prereviews = {
        p: sum(1 for t in result if t.get("prereview") == p) for p in PREREVIEWS
    }
    manifest = data_dir / "manifest.json"
    document = {
        "categories": counts,
        "data_version": _load(manifest).get("data_version", "")
        if manifest.is_file()
        else "",
        "description": "简体译名对照表草案（DEC-TEXT-REVIEW）。original 为原版繁体译法，current 为当前"
        "简体（OpenCC 逐字转换），suggested 为建议的现代通行译法；待用户审定后另开任务替换。"
        "occurrences 为当前简体写法在全部简体正文中的出现条数与次数，单字专名含普通词命中。",
        "prereviews": prereviews,
        "schema": SCHEMA,
        "statuses": statuses,
        "terms": result,
        "version": SCHEMA_VERSION,
    }
    if (previous or {}).get("approval"):
        document["approval"] = previous["approval"]
        document["description"] = (
            "用户审定简体译名；current 固定为审定前源匹配键，suggested 为审定译名，"
            "display_by_text_id 为本次构建实际显示值。occurrences.entries 为含源键current的文本条数，"
            "total 为非重叠子串次数；统计本次简体主包、UI自有文字（不含别名）和剧情现代包，"
            "同文不同ID分别计数；不等于替换次数或全部语义提及。"
            "per_text_id 仅对列出的 ID 生效；不改原字节、source SHA 与两繁体层。"
            "zh_Hant 为用户审定的繁体显示名，只改该条 text_ids 的 zh_Hant 层，zh_Hant_original 保留原文。"
        )
    return document


def _cell(value: str) -> str:
    return value.replace("|", "\\|").replace("\n", " ")


def render_markdown(document: dict) -> str:
    lines = [
        "# 简体译名对照表草案",
        "",
        "依据 [DEC-TEXT-REVIEW](../product-decisions.md)：人名、地名、物品名等专名改用现代简体通行写法，"
        "繁体与繁体原版文本层保留原版译法；改名只改显示文字，不改 text_id、资源 ID 与规则数据。",
        "",
        "本表由 `tools/text/glossary.py` 从内容构建产物生成，机读版本见 [glossary.json](glossary.json)。"
        "**本表是草案**：本任务不替换任何文本，等用户逐条审定后另开任务执行。",
        "",
        "- **原版译法**：DOS 中文版的繁体写法；**当前简体**：OpenCC 逐字转换的结果。",
        "- **状态**：`建议改` 有明确的现代通行译法；`保持` 当前写法已通行或为游戏自创名；"
        "`待定` 拿不准，需要用户裁定。",
        "- **预审**：主导预审结论（`prereview`）；`待用户选择` 的候选写在依据栏，审定清单见 [glossary-review.md](glossary-review.md)。",
        "- **按 text_id 区分**：同一写法分属不同人物时，依据栏列出各 text_id 的译法，替换时逐条处理。",
        "- **出现**：当前简体写法在全部简体正文里出现的条数 / 次数（单字专名含普通词命中，仅供参考）。",
        f"- 数据版本：`{document['data_version']}`。",
        "",
        "## 统一写法约定（待用户审定）",
        "",
        "- 外国人名、地名的分隔符：原版用 `•`（U+2022），现代简体通行 `·`（U+00B7）。",
        "- 王号序数：原版写全角数字（如“亨利８世”），现代通行汉字（“亨利八世”）。",
        "- 同一人物、地点只用一种写法：原版异写（如“普莱斯特/普莱斯蒂•约翰”）统一为一种。",
        "- 同名不同人（如主角 João 与英格兰人 John 原版都作“约翰”）替换时按 text_id 区分，不做全局替换。",
        "- 标点不属对照表；原版句点 `․`（U+2024）等排版遗留见机检 `legacy_punctuation`，另行决定。",
        "",
        "## 统计",
        "",
        "| 类别 | 条数 | 建议改 | 保持 | 待定 | 预审建议改 | 预审保持 | 待用户选择 |",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for category in CATEGORIES:
        rows = [t for t in document["terms"] if t["category"] == category]
        lines.append(
            f"| {category} | {len(rows)} | "
            + " | ".join(
                str(sum(1 for t in rows if t["status"] == s)) for s in STATUSES
            )
            + " | "
            + " | ".join(
                str(sum(1 for t in rows if t.get("prereview") == p)) for p in PREREVIEWS
            )
            + " |"
        )
    total = document["terms"]
    lines.append(
        f"| 合计 | {len(total)} | "
        + " | ".join(str(sum(1 for t in total if t["status"] == s)) for s in STATUSES)
        + " | "
        + " | ".join(
            str(sum(1 for t in total if t.get("prereview") == p)) for p in PREREVIEWS
        )
        + " |"
    )
    for category in CATEGORIES:
        lines += [
            "",
            f"## {category}",
            "",
            "| 原版译法 | 当前简体 | 建议译法 | 状态 | 预审 | 用途 | 出现 | 依据 |",
            "|---|---|---|---|---|---|---:|---|",
        ]
        for term in (t for t in document["terms"] if t["category"] == category):
            basis = term["basis"]
            if term.get("english"):
                basis = f"{term['english']}；{basis}" if basis else term["english"]
            if term.get("per_text_id"):
                basis += "；按 text_id：" + "、".join(
                    f"{k.split(':')[-1]}→{v}" for k, v in term["per_text_id"].items()
                )
            if term.get("zh_Hant"):
                basis += "；繁体：" + term["zh_Hant"]
            if term.get("candidates"):
                basis += "；候选：" + " / ".join(term["candidates"])
            prereview = term.get("prereview", "").removeprefix("主导预审：")
            lines.append(
                f"| {_cell(term['original'])} | {_cell(term['current'])} | "
                f"{_cell(term['suggested'])} | {term['status']} | {prereview} | "
                f"{'、'.join(term['roles'])}{'（正文）' if term['source'] == 'text' else ''} | "
                f"{term['occurrences']['entries']}/{term['occurrences']['total']} | {_cell(basis)} |"
            )
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--data", type=Path, help="内容构建产物 data 目录")
    parser.add_argument(
        "--render-only",
        action="store_true",
        help="不读构建产物，只按现有 glossary.json 重新生成 glossary.md（人工改动 json 后使用）",
    )
    parser.add_argument("--docs", type=Path, default=REPO / "docs/text")
    parser.add_argument(
        "--research",
        type=Path,
        help="研究 exports 目录（只读，可选）：读取经 SHA 锁定的英文版对齐，补英文名",
    )
    args = parser.parse_args()
    target = args.docs / "glossary.json"
    previous = _load(target) if target.is_file() else None
    if args.render_only:
        if previous is None:
            parser.error("--render-only 需要现有的 glossary.json")
        (args.docs / "glossary.md").write_text(
            render_markdown(previous), encoding="utf-8"
        )
        return 0
    if args.data is None:
        parser.error("需要 --data，或改用 --render-only")
    english = None
    if args.research:
        evidence = Evidence(args.research, args.research, REPO)
        english = english_names(evidence.document(ALIGNMENT))
    document = build(args.data, previous, english)
    args.docs.mkdir(parents=True, exist_ok=True)
    target.write_bytes(json_bytes(document))
    (args.docs / "glossary.md").write_text(render_markdown(document), encoding="utf-8")
    print(
        json.dumps(
            {"categories": document["categories"], "statuses": document["statuses"]},
            ensure_ascii=False,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
