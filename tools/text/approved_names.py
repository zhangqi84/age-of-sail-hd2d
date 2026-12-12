"""#258：用户审定的简体专名替换；只改显示文字，不改原字节、ID 和来源 SHA。"""

import json
import re
from datetime import date
from pathlib import Path

# #244：按完整条目的假名特征跳过转换；纯汉字不猜语言。
JAPANESE_KANA = re.compile(
    r"[\u3041-\u3096\u309d-\u309f\u30a1-\u30fa\u30fd-\u30ff\uff66-\uff9d]"
)


class ApprovedNames:
    """最长匹配且只替换一次；保留词也参与匹配，防止误改其内部短名字。"""

    def __init__(self, terms: list[dict]):
        self.rules: dict[str, dict] = {}
        self.approved_count = 0
        self.changed_terms: list[str] = []
        # RC-087：繁体显示层按 text_id 精确改写（zh_Hant_original 原样保留）。
        self.hant: dict[str, dict] = {}
        for term in terms:
            if term.get("review") != "user_approved":
                continue
            try:
                date.fromisoformat(term.get("review_date", ""))
            except (TypeError, ValueError) as exc:
                raise ValueError("译名审定日期不合法") from exc
            current = term["current"]
            # 694 条“保持”优先于草案里残留的分隔符建议，不扩大用户审定范围。
            proposed = current if term.get("status") == "保持" else term["suggested"]
            if not current or not proposed:
                raise ValueError("审定译名不能为空")
            scope = term.get("per_text_id")
            if "per_text_id" in term and (
                not isinstance(scope, dict)
                or not scope
                or any(
                    not isinstance(key, str)
                    or not key
                    or not isinstance(value, str)
                    or not value
                    for key, value in scope.items()
                )
            ):
                raise ValueError("译名 per_text_id 必须是非空的精确 ID 对照表")
            if scope is not None:
                if term.get("status") == "保持":
                    raise ValueError("保持项不得带 per_text_id 作用域")
                if not set(scope).issubset(term.get("text_ids", [])):
                    raise ValueError("译名 per_text_id 的键必须属于该条目 text_ids")
            # 单字港名不能替换“世界”等普通词，只应用于表项自身。
            if len(current) == 1 and proposed != current and scope is None:
                scope = {key: proposed for key in term.get("text_ids", [])}
                if not scope:
                    raise ValueError("单字专名必须登记 text_ids")
            rule = {
                "term_id": term["category"] + ":" + term["original"],
                "proposed": proposed,
                "scope": scope,
                "review_date": term["review_date"],
            }
            previous = self.rules.get(current)
            if previous and any(previous[k] != rule[k] for k in ("proposed", "scope")):
                raise ValueError("同一简体译名的替换规则冲突：" + current)
            self.rules.setdefault(current, rule)
            hant = term.get("zh_Hant")
            if hant is not None:
                if not isinstance(hant, str) or not hant or not term.get("text_ids"):
                    raise ValueError("译名 zh_Hant 必须是非空字符串且登记 text_ids")
                for key in term["text_ids"]:
                    if key in self.hant:
                        raise ValueError("同一 text_id 的繁体改写冲突：" + key)
                    self.hant[key] = {
                        "term_id": rule["term_id"],
                        "original": term["original"],
                        "proposed": hant,
                        "review_date": rule["review_date"],
                    }
            self.approved_count += 1
            if (scope is None and current != proposed) or (
                scope is not None and any(value != current for value in scope.values())
            ):
                self.changed_terms.append(rule["term_id"])
        terms_pattern = "|".join(
            re.escape(value) for value in sorted(self.rules, key=lambda x: (-len(x), x))
        )
        self.pattern = re.compile(
            r"\{\d+:[^{}]+\}" + ("|" + terms_pattern if terms_pattern else "")
        )

    @classmethod
    def read(cls, path: Path) -> "ApprovedNames":
        document = json.loads(path.read_text(encoding="utf-8"))
        if (
            document.get("schema") != "text_glossary_draft"
            or document.get("version") != 1
        ):
            raise ValueError("审定译名表格式或版本不符")
        return cls(document["terms"])

    def apply(
        self, identifier: str, locale: str, entry: dict
    ) -> tuple[dict, list[dict]]:
        if locale == "zh_Hant":
            return self._apply_hant(identifier, entry)
        if locale != "zh_Hans" or JAPANESE_KANA.search(entry["text"]):
            return entry, []
        original, pieces, cursor, changes, spans = entry["text"], [], 0, [], []
        for match in self.pattern.finditer(original):
            current = match.group()
            rule = self.rules.get(current)
            if rule is None:
                continue  # 占位符保持完整，不在格式文本内部匹配。
            proposed = (
                rule["proposed"]
                if rule["scope"] is None
                else rule["scope"].get(identifier, current)
            )
            if proposed == current:
                continue
            pieces.extend((original[cursor : match.start()], proposed))
            cursor = match.end()
            spans.append((match.start(), match.end(), len(proposed) - len(current)))
            changes.append(
                {
                    "kind": "user-approved-name",
                    "term_id": rule["term_id"],
                    "text_id": identifier,
                    "locale": locale,
                    "original": current,
                    "proposed": proposed,
                    "at": match.start(),
                    "source_sha256": entry.get("source_sha256"),
                    "review_date": rule["review_date"],
                }
            )
        if not changes:
            return entry, []
        controls = []
        for control in entry.get("controls", []):
            at = control["at"]
            if any(start < at < end and delta for start, end, delta in spans):
                raise ValueError("控制位置跨越变长的审定专名：" + identifier)
            controls.append(
                {**control, "at": at + sum(d for _, end, d in spans if end <= at)}
            )
        text = "".join(pieces) + original[cursor:]
        return {**entry, "text": text, "controls": controls}, changes

    def _apply_hant(self, identifier: str, entry: dict) -> tuple[dict, list[dict]]:
        rule = self.hant.get(identifier)
        if rule is None:
            return entry, []
        original, proposed = rule["original"], rule["proposed"]
        at = entry["text"].find(original)
        if at < 0:
            raise ValueError("繁体审定专名不在原文中：" + identifier)
        if entry["text"].count(original) != 1:
            raise ValueError("繁体审定专名在原文中不唯一：" + identifier)
        if len(proposed) != len(original) and entry.get("controls"):
            raise ValueError("繁体审定专名改变长度且原文带控制：" + identifier)
        text = entry["text"][:at] + proposed + entry["text"][at + len(original) :]
        change = {
            "kind": "user-approved-name",
            "term_id": rule["term_id"],
            "text_id": identifier,
            "locale": "zh_Hant",
            "original": original,
            "proposed": proposed,
            "at": at,
            "source_sha256": entry.get("source_sha256"),
            "review_date": rule["review_date"],
        }
        return {**entry, "text": text}, [change]
