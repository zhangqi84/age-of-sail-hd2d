"""研究期望值只在这里对照独立解码产物，绝不用于生成控制流。"""

import csv
import io

from tools.content.evidence import Evidence
from .decode import number


PREFIX = "story-code-contract/dos-v1/families/"


def text_ids(data: bytes, name: str) -> list[str]:
    first = number(data, 0, 4)
    if first < 4 or first % 4 or first >= len(data):
        raise ValueError("MES 目录长度错误")
    offsets = [number(data, cursor, 4) for cursor in range(0, first, 4)]
    if any(offset < first or offset >= len(data) for offset in offsets):
        raise ValueError("MES 条目越界")
    if offsets != sorted(set(offsets)):
        raise ValueError("MES 条目倒序或重复")
    return [f"dos-zh:{name}:byte:{offset:08X}" for offset in offsets]


def compare_records(
    actual: list[dict], expected: list[dict], identity: str, fields: list[str]
) -> list[dict]:
    tables = []
    for rows in (actual, expected):
        table = {row[identity]: row for row in rows}
        if len(table) != len(rows):
            raise ValueError("重复的核验 ID")
        tables.append(table)
    left, right = tables
    errors = []
    for key in sorted(left.keys() | right.keys()):
        if key not in left or key not in right:
            errors.append({"id": key, "reason": "独立解析与研究的记录集合不一致"})
            continue
        differences = [
            field for field in fields if left[key].get(field) != right[key].get(field)
        ]
        if differences:
            errors.append(
                {"id": key, "reason": "核验字段不一致", "fields": differences}
            )
    return errors


def verify_research(
    evidence: Evidence, nodes: list[dict], entries: list[dict], bindings: list[dict]
) -> list[dict]:
    expected_nodes = evidence.document(PREFIX + "dispatch/nodes.json")
    errors = compare_records(
        nodes,
        expected_nodes,
        "node_id",
        ["opcode", "size", "raw_hex", "successors", "text_ref"],
    )
    errors.extend(
        compare_records(
            entries,
            evidence.document(PREFIX + "dispatch/entries.json"),
            "entry_id",
            ["type", "selector", "target"],
        )
    )
    relative = PREFIX + "binding/binding-summary.csv"
    key = "exports/" + relative
    raw = evidence._read(
        evidence.research / relative, evidence.research_hashes[key], key
    )
    expected_bindings = list(csv.DictReader(io.StringIO(raw.decode("utf-8-sig"))))
    for row in expected_bindings:
        row["slot"], row["type"] = int(row["slot"]), int(row["type"])
    errors.extend(
        compare_records(
            bindings, expected_bindings, "binding_id", ["bank", "slot", "type"]
        )
    )
    return errors
