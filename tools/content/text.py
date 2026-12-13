"""#15：原文、已审校勘、简体机器初稿分层，控制序列绝不进入OpenCC。"""

import json
import re
from pathlib import Path
from collections import defaultdict
from opencc import OpenCC
from .evidence import Evidence, destination, json_bytes
from .sources import sha
from ..text.review import merge_into_build as merge_review
from ..text.approved_names import ApprovedNames, JAPANESE_KANA
from ..text import hans_rules


def control_value(token: dict) -> dict:
    raw = bytes.fromhex(token["raw_hex"])
    result = {
        "kind": "OTHER",
        "value": 0,
        "raw_hex": token["raw_hex"],
        "source_token": token["token_id"],
    }
    if raw == b"\n":
        result["kind"] = "NEWLINE"
    elif raw.startswith(b"\x1bC") and len(raw) == 3:
        # TODO(needs-research): control-contract只证明49BD/card-prefix属性，不能全局推广颜色。
        result.update(
            attribute=(raw[2] - 48) & 255, diagnostic="ESC C属性需由具体消费者解释"
        )
    elif raw.startswith(b"\x1b=") and len(raw) == 4:
        result.update(
            kind="POSITION", value=(raw[2] - 32) & 255, column=(raw[3] - 32) & 255
        )
    else:
        # TODO(needs-research): 不把属性/指针控制擅自解释为颜色或玩家确认。
        result["diagnostic"] = "保留原始控制，表现层按消费者处理"
    return result


def convert_controls(source: str, tokens: list[dict]) -> dict:
    """研究转录标记→参数/控制。百分号含原格式；$先由领域绑定参数。

    controls.at 是模板字符位置，TextService替换占位符时修正为结果位置。
    每个词法事件必须恰好进入bindings、controls或literal_tokens之一。
    原始字节、token_id始终保留，未知控制只发诊断，不猜业务含义。
    """
    text, cursor, bindings, controls, literals = "", 0, [], [], []
    for token in tokens:
        kind, display = token["kind"], token["display"]
        raw = token["raw_hex"]
        if kind in ("percent", "dollar"):
            candidates = ["⟦FMT:" + display + "⟧", display]
        elif kind == "escape":
            candidates = [
                "⟦ESC:" + raw[2:].upper() + "⟧",
                "<ESC:" + raw[2:].upper() + ">",
                "<ESC:" + raw[2:].lower() + ">",
                display,
            ]
        else:
            candidates = [
                "⟦BYTE:" + raw.upper() + "⟧",
                "<" + raw.lower() + ">",
                {"0a": "\\n", "0d": "\\r", "09": "\\t"}.get(raw, display),
                display,
            ]
        found = [
            (source.find(c, cursor), c)
            for c in candidates
            if c and source.find(c, cursor) >= 0
        ]
        if not found:
            raise ValueError("转录缺少控制标记：" + token["token_id"])
        at, marker = min(found, key=lambda x: x[0])
        text += source[cursor:at]
        cursor = at + len(marker)
        if kind == "percent" and display in ("%", "%%"):
            text += "%"
            literals.append(token["token_id"])
        elif kind in ("percent", "dollar"):
            fmt = (
                display[1:]
                if kind == "percent"
                else "u"
                if display.startswith("$d")
                else "s"
            )
            index = len(bindings)
            text += "{" + str(index) + ":" + fmt + "}"
            bindings.append(
                {
                    "index": index,
                    "format": fmt,
                    "source": display,
                    "source_token": token["token_id"],
                }
            )
        else:
            controls.append({"at": len(text), **control_value(token)})
    text += source[cursor:]
    if len(tokens) != len(bindings) + len(controls) + len(literals):
        raise ValueError("控制事件数量不守恒")
    return {
        "text": text,
        "controls": controls,
        "bindings": bindings,
        "literal_tokens": literals,
    }


def apply_corrections(
    identifier: str, text: str, issues: list[dict], source_sha: str
) -> tuple[str, list[dict]]:
    changes = []
    for issue in issues:
        # DEC-TEXT：仅29条局部原文错字；词义说明和保留原名均不改写。
        if (
            issue.get("text_id") != identifier
            or issue.get("kind") != "local-original-typo"
        ):
            continue
        if issue["source_raw_SHA"] != source_sha:
            raise ValueError("校勘原文SHA不匹配：" + identifier)
        old, new = issue["original"], issue["proposed"]
        if not old or old not in text:
            raise ValueError("校勘原文不匹配：" + identifier)
        text = text.replace(old, new)
        changes.append(
            {
                key: issue[key]
                for key in (
                    "text_id",
                    "original",
                    "proposed",
                    "annotation_id",
                    "source_raw_SHA",
                )
            }
        )
    return text, changes


def _codepoint(value: str) -> str:
    if not re.fullmatch(r"U\+[0-9A-F]{4,6}", value):
        raise ValueError("字形兼容映射码位格式错误：" + value)
    return chr(int(value[2:], 16))


def load_glyph_compat(path: Path) -> dict:
    """#243：读取字形兼容映射表，返回 {原字符: (替换文本, 映射行)} 与生效语言。"""
    import json

    spec = json.loads(path.read_text(encoding="utf-8"))
    table = {}
    for row in spec["mappings"]:
        source = _codepoint(row["from"])
        target = "".join(_codepoint(x) for x in row["to"])
        if source in table or not row.get("reason") or source in target:
            raise ValueError("字形兼容映射重复、缺理由或自映射：" + row["from"])
        table[source] = (target, row)
    codes = {}
    for row in spec.get("code_markers", []):
        if not re.fullmatch(r"[0-9A-F]{4}", row["code"]):
            raise ValueError("字码标记格式错误：" + row["code"])
        marker = "⟦CODE:" + row["code"] + "⟧"
        target = "".join(_codepoint(x) for x in row["to"])
        if marker in codes or not row.get("reason") or not target:
            raise ValueError("字码映射重复、缺理由或为空：" + row["code"])
        codes[marker] = (target, row)
    return {
        "kind": spec["kind"],
        "locales": tuple(spec["locales"]),
        "table": table,
        "codes": codes,
    }


def apply_code_markers(
    identifier: str, source: str, compat: dict
) -> tuple[str, list[dict]]:
    """#316：转录里未定字形的原字码（⟦CODE:xxxx⟧）按字码映射换成字。

    在控制转换之前作用于转录文本，三个显示层一起生效，简体由繁简转换得到
    （D8C6→裏→里）；原始字节、跨度 SHA 与研究记录不变。
    """
    changes = []
    for marker, (target, row) in compat.get("codes", {}).items():
        count = source.count(marker)
        if count:
            source = source.replace(marker, target)
            changes.append(
                {
                    "kind": "code_marker",
                    "text_id": identifier,
                    "code": row["code"],
                    "to": row["to"],
                    "count": count,
                    "reason": row["reason"],
                }
            )
    return source, changes


def apply_glyph_compat(
    identifier: str, locale: str, entry: dict, compat: dict
) -> tuple[dict, list[dict]]:
    """#243：把运行时字库未收录的 Big5 兼容符号换成等价字符（渲染修正）。

    替换可能改变长度（如 ℗→(P)），控制位置按替换前的字符位置同步平移；
    占位符与 source_sha256 不变。返回新条目与逐类替换记录。
    """
    table = compat["table"]
    if locale not in compat["locales"] or not any(c in table for c in entry["text"]):
        return entry, []
    text, shift, counts = "", [], {}
    for char in entry["text"]:
        shift.append(len(text))
        if char in table:
            text += table[char][0]
            counts[char] = counts.get(char, 0) + 1
        else:
            text += char
    shift.append(len(text))
    controls = [{**c, "at": shift[c["at"]]} for c in entry["controls"]]
    changes = [
        {
            "kind": compat["kind"],
            "text_id": identifier,
            "locale": locale,
            "from": table[char][1]["from"],
            "to": table[char][1]["to"],
            "count": count,
            "reason": table[char][1]["reason"],
        }
        for char, count in sorted(counts.items())
    ]
    return {**entry, "text": text, "controls": controls}, changes


def restore_ending_newlines(text: str, raw: bytes, tokens: list[dict]) -> str:
    """END转录省略0A；依据原始字节位置恢复，非按句意插入换行。"""
    by_offset = {t["entry_byte_offset"]: t for t in tokens}
    source_at, text_at, output = 0, 0, []
    while source_at < len(raw) and raw[source_at] != 0:
        token = by_offset.get(source_at)
        if token:
            if token["raw_hex"] == "0a":
                output.append("\\n")
                if text.startswith("\n", text_at):
                    text_at += 1
                elif text.startswith("\\n", text_at):
                    text_at += 2
            else:
                display = token["display"]
                marker = (
                    "⟦ESC:" + token["raw_hex"][2:].upper() + "⟧"
                    if token["kind"] == "escape"
                    else display
                )
                if not text.startswith(marker, text_at):
                    raise ValueError("END控制标记与源偏移不匹配")
                output.append(marker)
                text_at += len(marker)
            source_at += len(bytes.fromhex(token["raw_hex"]))
        else:
            output.append(text[text_at : text_at + 1])
            text_at += 1
            source_at += 2 if 0x81 <= raw[source_at] <= 0xD8 else 1
    if text_at != len(text):
        raise ValueError("END转录字符数不匹配，不能自动恢复换行")
    return "".join(output)


def simplify(text: str, converter: OpenCC, glossary: dict) -> str:
    if JAPANESE_KANA.search(text):
        return text
    # 专名按最长匹配原子处理；占位符绕过词表与OpenCC。
    terms = sorted(glossary, key=len, reverse=True)
    pattern = re.compile(
        r"\{\d+:[^{}]+\}"
        + ("|" + "|".join(re.escape(x) for x in terms) if terms else "")
    )
    parts, cursor = [], 0
    for match in pattern.finditer(text):
        parts.append(converter.convert(text[cursor : match.start()]))
        parts.append(glossary.get(match.group(), match.group()))
        cursor = match.end()
    return "".join(parts) + converter.convert(text[cursor:])


def _unique_pairs(pairs: list) -> dict:
    keys = [key for key, _ in pairs]
    repeated = sorted({key for key in keys if keys.count(key) > 1})
    if repeated:
        raise ValueError("重复键：" + "、".join(repeated))
    return dict(pairs)


def load_package(path: Path) -> dict:
    """读取仓库里的界面包、剧情改写包。JSON 重复键默认后者覆盖前者、不报错；
    git 自动合并两边新增的同名键时就会写出重复键（#676），这里一律报错。"""
    try:
        return json.loads(
            path.read_text(encoding="utf-8"), object_pairs_hook=_unique_pairs
        )
    except ValueError as exc:
        raise ValueError(f"{path.name}（{path.parent.name}）：{exc}") from exc


def validate_placeholders(entry: dict) -> None:
    actual = re.findall(r"\{(\d+):([^{}]+)\}", entry["text"])
    expected = [(str(b["index"]), b["format"]) for b in entry["bindings"]]
    if actual != expected:
        raise ValueError("占位符数量、顺序或格式与bindings不一致")


def translate_control_positions(
    entry: dict, converted: str, converter, glossary: dict
) -> list:
    # 必须按完整条目判定；首个假名前的汉字前缀也不能单独转换。
    if JAPANESE_KANA.search(entry["text"]):
        if converted != entry["text"]:
            raise ValueError("日文条目不允许繁简或词表转换")
        return [dict(control) for control in entry["controls"]]
    result = []
    for control in entry["controls"]:
        prefix = simplify(entry["text"][: control["at"]], converter, glossary)
        if not converted.startswith(prefix):
            raise ValueError("控制位置跨越繁简转换词组，前缀转换不一致")
        result.append({**control, "at": len(prefix)})
    return result


def supplemental_rows(
    source: bytes, supplement: dict, existing: list[dict]
) -> list[dict]:
    """#60批准补充：只填未覆盖跨度；始终核对原件，不能覆盖现有转录。"""
    if sha(source) != supplement["source_sha256"]:
        raise ValueError("补充转录原件SHA不一致")
    spans = [
        (r["offset"], r["offset"] + len(bytes.fromhex(r["raw_hex"])))
        for r in existing
        if r["source"] == supplement["source"] and r["raw_hex"]
    ]
    result = []
    for row in supplement["entries"]:
        raw, at = bytes.fromhex(row["raw_hex"]), row["offset"]
        if not raw or source[at : at + len(raw)] != raw:
            raise ValueError("补充转录字节不一致")
        if any(at < end and at + len(raw) > start for start, end in spans):
            raise ValueError("补充转录覆盖已有跨度")
        spans.append((at, at + len(raw)))
        result.append(
            {
                "text_id": f"dos-zh:{supplement['source']}:byte:{at:08X}",
                "source": supplement["source"],
                "offset": at,
                "raw_hex": raw.hex(),
                "span_sha256": sha(raw),
                "source_file_sha256": supplement["source_sha256"],
                "verified_transcription_text": row["transcription"],
                "corpus_layer": "approved-supplement",
            }
        )
    return result


def name_part_index(source: bytes, rows: list[dict]) -> list[dict]:
    """中文 MAIN 1D7CE..1D83B：6国×16对×26字节，两次R16各取13字节。"""
    if len(source) != 6 * 16 * 26:
        raise ValueError("NAME.TBL 中文布局长度不一致")
    names = [row for row in rows if row["source"] == "NAME.TBL"]
    by_offset = {row["offset"]: row for row in names}
    if len(names) != 192 or len(by_offset) != 192:
        raise ValueError("NAME.TBL 姓名片段不完整或重复")
    identifiers = []
    for offset in range(0, len(source), 13):
        row = by_offset.get(offset)
        expected = f"dos-zh:NAME.TBL:byte:{offset:08X}"
        if row is None or row["text_id"] != expected:
            raise ValueError("NAME.TBL 片段ID或位置不一致")
        span = source[offset : offset + 13]
        raw = bytes.fromhex(row["raw_hex"])
        # 转录跨度可能含终止0，也可能只含正文；两者都必须严格止于首个0。
        if b"\0" not in span or raw not in (
            span.split(b"\0", 1)[0],
            span.split(b"\0", 1)[0] + b"\0",
        ):
            raise ValueError("NAME.TBL 转录跨度或终止符不一致")
        identifiers.append(expected)
    return [
        {
            "nation": pair // 16,
            "candidate": pair % 16,
            "first": identifiers[pair * 2],
            "last": identifiers[pair * 2 + 1],
        }
        for pair in range(96)
    ]


def referenced_supplement(source: bytes, spec: dict, rows: list[dict]) -> list[dict]:
    """#100/6213772815: metadata-only source span, reuse published character mappings.

    Each two-byte character is matched to a SHA-locked existing transcription span;
    the new source and its terminating NUL are verified even without --verify.
    No original text or bytes are stored in the supplement metadata.
    """
    by_id = {row["text_id"]: row for row in rows}
    for alias in spec.get("aliases", []):
        row = by_id.get(alias["text_id"])
        if row is None or row["source"] != spec["source"]:
            raise ValueError("别名目标来源不存在或不一致")
        # 转录可含或不含尾NUL；原件两处均必须包含同一个终止符。
        expected = bytes.fromhex(row["raw_hex"]).removesuffix(b"\0") + b"\0"
        at, target = alias["offset"], row["offset"]
        raw = source[at : at + len(expected)]
        if (
            raw != expected
            or source[target : target + len(expected)] != expected
            or sha(raw) != alias["span_sha256"]
        ):
            raise ValueError("别名字节、终止符或跨度SHA不一致")
    entries = []
    for entry in spec["entries"]:
        at, length = entry["offset"], entry["length"]
        raw = source[at : at + length]
        if len(raw) != length or sha(raw) != entry["span_sha256"]:
            raise ValueError("补充来源跨度SHA不一致")
        if source[at + length : at + length + 1] != b"\0":
            raise ValueError("补充来源终止符不一致")
        pieces, matched = [], b""
        for ref in entry["characters"]:
            row = by_id[ref["text_id"]]
            previous = bytes.fromhex(row["raw_hex"])
            if sha(previous) != ref["span_sha256"]:
                raise ValueError("复用转录SHA不一致")
            offset = ref["byte_offset"]
            matched += previous[offset : offset + 2]
            pieces.append(row["verified_transcription_text"][ref["character_index"]])
        if matched != raw:
            raise ValueError("复用字码与新来源不一致")
        entries.append(
            {"offset": at, "raw_hex": raw.hex(), "transcription": "".join(pieces)}
        )
    return supplemental_rows(source, {**spec, "entries": entries}, rows)


def _decode_dos_raw(raw: bytes, ctrls: list[dict], charset: dict[str, str]) -> str:
    """仅依据原版字节流、控制码偏移表与纯单字编码表，洁净室实时解码 DOS 中文版原文。"""
    ctrl_map: dict[int, tuple[int, str]] = {}
    for token in ctrls:
        off = token["entry_byte_offset"]
        blen = len(bytes.fromhex(token["raw_hex"]))
        kind, disp, rhex = token["kind"], token["display"], token["raw_hex"]
        if kind in ("percent", "dollar"):
            sym = "⟦FMT:" + disp + "⟧"
        elif kind == "escape":
            sym = "⟦ESC:" + rhex[2:].upper() + "⟧"
        else:
            sym = {"0a": "\n", "0d": "\r", "09": "\t"}.get(
                rhex, "⟦BYTE:" + rhex.upper() + "⟧"
            )
        ctrl_map[off] = (blen, sym)
    out: list[str] = []
    i = 0
    n = len(raw)
    while i < n:
        if i in ctrl_map:
            blen, sym = ctrl_map[i]
            out.append(sym)
            i += blen
            continue
        b = raw[i]
        if b == 0 and i == n - 1:
            break
        if b >= 0x80 and i + 1 < n:
            code = f"{(b << 8) | raw[i + 1]:04x}"
            out.append(charset.get(code, f"⟦CODE:{code.upper()}⟧"))
            i += 2
        else:
            out.append(chr(b))
            i += 1
    return "".join(out)


def _load_clean_room_texts(
    evidence: Evidence, repo: Path
) -> tuple[list[dict], list[dict], list[dict]]:
    """无私有 research 目录时，由玩家本地 DOS 原件实时解码全部文本条目与控制标记。"""
    layout = json.loads(
        (repo / "tools/content/specs/text_layout.json").read_text(encoding="utf-8")
    )
    charset = json.loads(
        (repo / "tools/content/specs/dos_charset.json").read_text(encoding="utf-8")
    )
    source_cache: dict[str, bytes] = {}
    rows: list[dict] = []
    tokens: list[dict] = []
    for entry in layout["entries"]:
        src_name = entry["source"]
        if src_name not in source_cache:
            source_cache[src_name] = evidence.source(src_name)
        raw = source_cache[src_name][
            entry["offset"] : entry["offset"] + entry["length"]
        ]
        ctrls = entry.get("controls", [])
        decoded = _decode_dos_raw(raw, ctrls, charset)
        rows.append(
            {
                "text_id": entry["text_id"],
                "source": src_name,
                "offset": entry["offset"],
                "length": entry["length"],
                "raw_hex": raw.hex(),
                "span_sha256": sha(raw),
                "source_file_sha256": evidence.used[src_name],
                "corpus_layer": "byte-text",
                "verified_transcription_text": decoded,
            }
        )
        for token in ctrls:
            tokens.append({"text_id": entry["text_id"], **token})
    return rows, tokens, layout.get("editorial_typos", [])


def build_text(
    project: Path, original: Path, research: Path | None, verify: bool, repo: Path
) -> dict:
    evidence = Evidence(original, research, repo)
    if research is not None:
        rows = evidence.document("text-catalog/dos-v1/texts.json")
        tokens = evidence.document("text-catalog/dos-v1/dos-controls.json")
        evidence.document("text-catalog/dos-v1/control-contract.json")
        issues = evidence.document(
            "text-catalog/dos-v1/glyph-review/editorial_annotations.json"
        )
    else:
        rows, tokens, issues = _load_clean_room_texts(evidence, repo)
    supplement = json.loads(
        (repo / "content/text_supplements/pub_drinks.json").read_text(encoding="utf-8")
    )
    rows.extend(
        supplemental_rows(evidence.source(supplement["source"]), supplement, rows)
    )
    city_spec = json.loads(
        (repo / "content/text_supplements/city_prompts.json").read_text(
            encoding="utf-8"
        )
    )
    rows.extend(
        referenced_supplement(evidence.source(city_spec["source"]), city_spec, rows)
    )
    name_parts = name_part_index(evidence.source("NAME.TBL"), rows)
    by_id = defaultdict(list)
    for token in tokens:
        by_id[token["text_id"]].append(token)
    sources, errors, exceptions, corrections = {}, [], [], []
    packages = {
        locale: {
            "locale": locale,
            "based_on": base,
            "entries": {},
            "name_parts": name_parts,
        }
        for locale, base in (
            ("zh_Hant_original", "DOS-Chinese"),
            ("zh_Hant", "zh_Hant_original"),
            ("zh_Hans", "zh_Hant"),
        )
    }
    glossary = json.loads(
        (repo / "content/text/glossary.json").read_text(encoding="utf-8")
    )["terms"]
    converter = OpenCC("t2s")
    approved_names = ApprovedNames.read(repo / "docs/text/glossary.json")
    compat = load_glyph_compat(repo / "content/text/glyph_compat.json")
    compat_changes, name_changes, code_changes, hans_changes = [], [], [], []
    for row in rows:
        identifier, name = row["text_id"], row["source"]
        if name not in sources:
            sources[name] = evidence.source(name)
        raw = bytes.fromhex(row["raw_hex"]) if row["raw_hex"] is not None else None
        if (
            verify
            and raw is not None
            and (
                sha(raw) != row["span_sha256"]
                or sources[name][row["offset"] : row["offset"] + len(raw)] != raw
            )
        ):
            errors.append({"id": identifier, "reason": "原文跨度不一致"})
            continue
        source = row["verified_transcription_text"]
        ordered = sorted(by_id[identifier], key=lambda t: t["entry_byte_offset"])
        try:
            if (
                research is not None
                and name == "END.EXE"
                and raw is not None
                and any(t["raw_hex"] == "0a" for t in ordered)
            ):
                source = restore_ending_newlines(source, raw, ordered)
            source, code_rows = apply_code_markers(identifier, source, compat)
            original_entry = convert_controls(source, ordered)
            corrected, changes = apply_corrections(
                identifier,
                source,
                issues,
                row.get("span_sha256", row["source_file_sha256"]),
            )
            corrected_entry = convert_controls(corrected, ordered)
            try:
                simplified = simplify(corrected_entry["text"], converter, glossary)
                # 转换可能改变文字长度，逐段转换控制位置，绝不沿用繁体字符位置。
                controls = translate_control_positions(
                    corrected_entry, simplified, converter, glossary
                )
                simple_entry = {
                    **corrected_entry,
                    "text": simplified,
                    "controls": controls,
                }
                simple_entry["source_sha256"] = row.get(
                    "span_sha256", row["source_file_sha256"]
                )
                simple_entry, replacements = approved_names.apply(
                    identifier, "zh_Hans", simple_entry
                )
                name_changes.extend(replacements)
                # #316：句点与异体字规范化，只作用于简体显示层。
                simple_entry, normalized = hans_rules.normalize(
                    identifier, simple_entry
                )
                hans_changes.extend(normalized)
            except ValueError as exc:
                # #267：简体显示层失败仍使构建失败，但不能连带丢弃已验证的两繁体层。
                errors.append({"id": identifier, "reason": str(exc)})
                simple_entry = None
            # RC-087：繁体显示层的审定专名在简体转换之后改，简体仍走自己的审定规则。
            corrected_entry, replacements = approved_names.apply(
                identifier, "zh_Hant", corrected_entry
            )
            name_changes.extend(replacements)
            for locale, entry in zip(
                packages, (original_entry, corrected_entry, simple_entry)
            ):
                if entry is None:
                    continue
                # #243：Big5 兼容符号在三个显示层统一归一化，逐条登记。
                entry, compat_rows = apply_glyph_compat(
                    identifier, locale, entry, compat
                )
                compat_changes.extend(compat_rows)
                validate_placeholders(entry)
                entry["review"] = "machine" if locale == "zh_Hans" else "approved"
                entry["source_sha256"] = row.get(
                    "span_sha256", row["source_file_sha256"]
                )
                entry["source_layer"] = row["corpus_layer"]
                packages[locale]["entries"][identifier] = entry
            if changes:
                corrections.extend(changes)
            code_changes.extend(code_rows)
            for c in original_entry["controls"]:
                if c["kind"] == "OTHER":
                    exceptions.append(
                        {
                            "id": identifier,
                            "token": c["source_token"],
                            "reason": "consumer_control_preserved",
                        }
                    )
        except ValueError as exc:
            errors.append({"id": identifier, "reason": str(exc)})
    # #111：现代界面包为项目自有文案/原text_id别名，不能复制原始素材。
    # #220：剧情改写文本包（story: 前缀）同为项目自有文案，随数据一并输出。
    text_source = Path(__file__).resolve().parents[2] / "content" / "text"
    extra_packages = {
        folder + "/" + path.name: load_package(path)
        for folder in ("ui", "story_modern")
        if (text_source / folder).is_dir()
        for path in sorted((text_source / folder).glob("*.json"))
    }
    # 2026-10-19 用户决定：简体新增文案的「」统一为“”；繁体与原版正文不改。
    for relative, package in extra_packages.items():
        if relative.endswith("/zh_hans.json"):
            for key, entry in package["entries"].items():
                if "text" in entry:
                    entry, normalized = hans_rules.normalize_new_copy(key, entry)
                    package["entries"][key] = entry
                    hans_changes.extend(normalized)
    review_stats = merge_review(text_source / "review", packages, extra_packages)
    protected = tuple(p for p in (original, research) if p is not None)
    for locale, package in packages.items():
        destination(
            project, "data/text/" + locale.lower() + ".json", protected
        ).write_bytes(json_bytes(package))
    for relative, package in extra_packages.items():
        destination(project, "data/text/" + relative, protected).write_bytes(
            json_bytes(package)
        )
    result = {
        "verified": verify and not errors,
        "counts": {
            "source_entries": len(rows),
            "entries": {k: len(v["entries"]) for k, v in packages.items()},
            "source_tokens": len(tokens),
            "corrections": len(corrections),
            "glyph_compat": len(compat_changes),
            "code_markers": len(code_changes),
            "hans_normalization": hans_rules.summarize(hans_changes),
            "name_corrections": len(name_changes),
            "approved_name_terms": approved_names.approved_count,
            "changed_name_terms": len(approved_names.changed_terms),
            "review": review_stats,
        },
        "corrections": corrections,
        "glyph_compat": compat_changes,
        "code_markers": code_changes,
        "hans_normalization": hans_changes,
        "name_corrections": name_changes,
        "editorial_policy": "DEC-TEXT：保留原字节及校勘层；DEC-TEXT-REVIEW：仅简体显示层应用用户审定译名与句点、异体字规范化（#316），逐处登记，不改两繁体包；未定字形原字码按字码映射显示（#316 D8C6）",
        "exceptions": exceptions,
        "errors": errors,
        "sources": evidence.used,
    }
    destination(project, "data/text/index.json", protected).write_bytes(
        json_bytes(result)
    )
    return result
