"""#316：简体显示层的系统性规范化（DEC-TEXT-REVIEW）。

只改 zh_Hans 显示文字，不改原字节、text_id、来源 SHA 和两个繁体包：
- 原版句点 `․`（U+2024）换成 `。`；夹在两个数字之间的是小数点（如“１․５公尺”），
  换成全角句点 `．`，不当句号；
- 繁简转换遗留的异体字与旧词：按“词表加例外表”替换，不做单字全局替换，
  例外词（如“土著”“著名”）原样保留并计数；
- 名字间的分隔点 `•`（U+2022）换成 `·`（U+00B7）：只换两侧都是汉字或占位符的
  （“若昂•法雷尔”“{0:s}•{1:s}”），其他位置原样保留并计为例外（2026-10-19 用户采纳）。

新增文案（界面包、剧情改写包，即 24-new-copy 批）另有 normalize_new_copy()：
书名号式引号「」换成“”（2026-10-19 用户决定）；繁体与原版正文不改。

替换可能改变长度（记忆体→内存），控制位置随之平移；占位符整体跳过。
含日文假名的条目（原日文版残留）不处理，与繁简转换一致。
"""

import re

from .approved_names import JAPANESE_KANA

KIND = "hans_normalization"
PERIOD, PERIOD_TO, DECIMAL_TO = "․", "。", "．"
DIGITS = "0-9０-９"
NAME_SEP, NAME_SEP_TO = "•", "·"
HAN = "\u3400-\u4dbf\u4e00-\u9fff"
NEW_COPY_QUOTES = {"「": "“", "」": "”"}

# 规则来源：#316【范围补充】（评论 6264388094）。words 为要替换的词（左→右），
# exceptions 为不替换的词；同一位置优先匹配更长的词，所以例外词能挡住单字规则。
VARIANT_RULES: tuple[dict, ...] = (
    {
        "id": "zhe-particle",
        "words": {"著": "着"},
        "exceptions": (
            "土著",
            "著名",
            "显著",
            "著作",
            "昭著",
            "卓著",
            "著称",
            "著述",
            "名著",
            "原著",
            "巨著",
            "论著",
            "专著",
        ),
    },
    {"id": "shenme", "words": {"甚么": "什么"}, "exceptions": ()},
    {"id": "pao", "words": {"砲": "炮"}, "exceptions": ()},
    {
        # 只换沉没义的词；人名、地名里的“沈”不在词表里，自然不动。
        "id": "chen-sink",
        "words": {
            "击沈": "击沉",
            "沈没": "沉没",
            "沈入": "沉入",
            "沈船": "沉船",
            "沈下": "沉下",
            "下沈": "下沉",
            "沈底": "沉底",
        },
        "exceptions": (),
    },
    {"id": "ruanjian", "words": {"软体": "软件"}, "exceptions": ()},
    {"id": "neicun", "words": {"记忆体": "内存"}, "exceptions": ()},
    {"id": "yuanfen", "words": {"缘份": "缘分"}, "exceptions": ()},
)


def _compile() -> tuple[re.Pattern, dict[str, tuple[str, str | None]]]:
    """返回总匹配式与 {词: (规则 ID, 替换或 None=例外)}。"""
    table: dict[str, tuple[str, str | None]] = {}
    for rule in VARIANT_RULES:
        for word, target in rule["words"].items():
            if word in table or word == target:
                raise ValueError("简体规范化词表重复或自映射：" + word)
            table[word] = (rule["id"], target)
        for word in rule["exceptions"]:
            if word in table:
                raise ValueError("简体规范化例外词重复：" + word)
            table[word] = (rule["id"], None)
    words = "|".join(re.escape(w) for w in sorted(table, key=lambda w: (-len(w), w)))
    pattern = re.compile(
        r"\{\d+:[^{}]+\}|" + re.escape(PERIOD) + "|" + re.escape(NAME_SEP) + "|" + words
    )
    return pattern, table


PATTERN, TABLE = _compile()


def _scan(text: str):
    """逐个产出 (起点, 终点, 原词, 规则 ID, 替换或 None)；占位符不产出。"""
    for match in PATTERN.finditer(text):
        word = match.group()
        if word.startswith("{"):
            continue
        if word == PERIOD:
            before = text[match.start() - 1 : match.start()]
            after = text[match.end() : match.end() + 1]
            decimal = re.fullmatch(f"[{DIGITS}]", before) and re.fullmatch(
                f"[{DIGITS}]", after
            )
            if decimal:
                yield match.start(), match.end(), word, "decimal-point", DECIMAL_TO
            else:
                yield match.start(), match.end(), word, "period", PERIOD_TO
            continue
        if word == NAME_SEP:
            before = text[match.start() - 1 : match.start()]
            after = text[match.end() : match.end() + 1]
            # 占位符一侧只看紧邻的花括号，“{0:s}•{1:s}”也算名字之间。
            named = re.fullmatch(f"[{HAN}}}]", before) and re.fullmatch(
                f"[{HAN}{{]", after
            )
            target = NAME_SEP_TO if named else None
            yield match.start(), match.end(), word, "name-separator", target
            continue
        rule, target = TABLE[word]
        yield match.start(), match.end(), word, rule, target


def _scan_new_copy(text: str):
    for match in re.finditer("[" + "".join(NEW_COPY_QUOTES) + "]", text):
        word = match.group()
        yield match.start(), match.end(), word, "new-copy-quotes", NEW_COPY_QUOTES[word]


def normalize(identifier: str, entry: dict) -> tuple[dict, list[dict]]:
    """规范化一条原版简体条目；返回新条目与逐规则计数（含例外命中）。"""
    return _apply(identifier, entry, _scan)


def normalize_new_copy(identifier: str, entry: dict) -> tuple[dict, list[dict]]:
    """规范化一条简体新增文案（界面包、剧情改写包）：「」→“”。"""
    return _apply(identifier, entry, _scan_new_copy)


def _apply(identifier: str, entry: dict, scan) -> tuple[dict, list[dict]]:
    original = entry["text"]
    if JAPANESE_KANA.search(original):
        return entry, []
    pieces, cursor, spans, counts = [], 0, [], {}
    for start, end, word, rule, target in scan(original):
        key = (rule, word, target)
        counts[key] = counts.get(key, 0) + 1
        if target is None:
            continue
        pieces.extend((original[cursor:start], target))
        cursor = end
        spans.append((start, end, len(target) - len(word)))
    if not counts:
        return entry, []
    changes = [
        {
            "kind": KIND,
            "text_id": identifier,
            "rule": rule,
            "from": word,
            "to": target,
            "exception": target is None,
            "count": count,
        }
        for (rule, word, target), count in sorted(
            counts.items(), key=lambda x: (x[0][0], x[0][1], x[0][2] or "")
        )
    ]
    if not spans:
        return entry, changes
    controls = []
    for control in entry.get("controls", []):
        at = control["at"]
        if any(start < at < end and delta for start, end, delta in spans):
            raise ValueError("控制位置跨越变长的简体规范化词：" + identifier)
        controls.append(
            {**control, "at": at + sum(d for _, end, d in spans if end <= at)}
        )
    text = "".join(pieces) + original[cursor:]
    return {**entry, "text": text, "controls": controls}, changes


def residual(text: str, new_copy: bool = False) -> list[str]:
    """机检 residual_variant：返回仍会被规范化的规则 ID（句点另由 legacy_punctuation 报）。

    new_copy 为真时按新增文案再查「」。
    """
    if JAPANESE_KANA.search(text):
        return []
    found = {
        rule
        for _, _, _, rule, target in _scan(text)
        if target is not None and rule not in ("period", "decimal-point")
    }
    if new_copy:
        found.update(rule for *_, rule, _ in _scan_new_copy(text))
    return sorted(found)


def summarize(changes: list[dict]) -> dict:
    """按规则汇总：替换命中的条目数与处数、例外命中的处数。"""
    result: dict[str, dict] = {}
    for row in changes:
        item = result.setdefault(
            row["rule"], {"text_ids": set(), "replaced": 0, "exceptions": 0}
        )
        if row["exception"]:
            item["exceptions"] += row["count"]
        else:
            item["replaced"] += row["count"]
            item["text_ids"].add(row["text_id"])
    return {
        rule: {
            "text_ids": len(item["text_ids"]),
            "replaced": item["replaced"],
            "exceptions": item["exceptions"],
        }
        for rule, item in sorted(result.items())
    }
