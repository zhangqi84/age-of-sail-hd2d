"""从模型映射和经 SHA 核验的研究合同生成逐字节/逐位覆盖；不运行原版。

调用方传入 MODELS、research exports 根目录及仓库根目录。
未知且未建模的位明确报告为 unaccounted，绝不以未命中推断废位。
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from typing import Any


def _read(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8-sig"))


def _sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _checked_sources(exports: Path, repo: Path, paths: list[str]) -> dict[str, str]:
    entries = {}
    for line in (repo / "docs/inputs/research-exports.sha256").read_text().splitlines():
        digest, name = line.split(maxsplit=1)
        entries[name.lstrip("*").replace("\\", "/")] = digest.lower()
    result = {}
    for relative in paths:
        key = "exports/" + relative
        actual = _sha(exports / relative)
        if entries.get(key) != actual:
            raise ValueError(f"研究输入未通过仓库 SHA 清单: {key}")
        result[relative] = actual
    return result


def build_coverage(models: dict, research: Path, repo: Path) -> list[dict]:
    """research 为 exports 根目录，返回与旧 coverage 兼容的父字段列表。"""
    research, repo = Path(research), Path(repo)
    source_names = [
        "state-catalog/dos-v1/fields.json",
        "state-catalog/dos-v2/child-fields.json",
        "state-catalog/dos-v3/field-dispositions.json",
        "state-catalog/dos-v5/fields/units.json",
        "state-catalog/dos-v6/residual-dispositions.json",
    ]
    locks = _checked_sources(research, repo, source_names)
    fields = _read(research / source_names[0])
    children = _read(research / source_names[1])
    contracts = [_read(research / name) for name in source_names[2:]]
    gap_path = repo / "docs/research-gap-closure-2026-10-15.md"
    gap_lines = gap_path.read_text(encoding="utf-8").splitlines()
    gap_ref = {
        "path": "docs/research-gap-closure-2026-10-15.md",
        "sha256": _sha(gap_path),
    }
    # 仅采用补充排查逐项明确证明的位；不存在国家关系高位的弃用规则。
    exclusions = {
        ("persons", 0x30): (0xE0, "人物技能字节", "proved_unused_bits"),
        ("items", 0x13): (0xE0, "物品 items", "proved_unused_bits"),
        ("discoveries", 6): (0x08, "发现物 discoveries", "proved_unused_bits"),
        ("port-NPCs", 0x12): (0x86, "港口人物 port-NPCs", "template_only_inert_bits"),
    }
    for family, offsets in {
        "notables": [0x10],
        "port-locations": [0x14],
        "player-party-inventory": range(0x53, 0x5E),
        "region-aux": [6, 7],
    }.items():
        for offset in offsets:
            exclusions[family, offset] = (
                255,
                "五类尾部",
                "proved_transport_only_padding",
            )
    result = []
    for parent in fields:
        family = parent["record_family"]
        start, size = parent["offset_decimal"], parent["size"]
        fid = parent["field_id"]
        coverage: dict[int, dict[int, set[str]]] = {
            byte: {bit: set() for bit in range(8)}
            for byte in range(start, start + size)
        }

        def put(byte: int, mask: int, target: str) -> None:
            if byte in coverage:
                for bit in range(8):
                    if mask & (1 << bit):
                        coverage[byte][bit].add(target)

        def visit(name: str, base: int = 0, prefix: str = "") -> None:
            for key, spec in models[name]["fields"].items():
                offset = spec.get("offset")
                if offset is None:
                    continue
                target = prefix + name + "." + key
                absolute = base + offset
                if "model" in spec:
                    for index in range(spec.get("count", 1)):
                        visit(
                            spec["model"],
                            absolute + index * spec["stride"],
                            target + f"[{index}].",
                        )
                    continue
                width = spec.get("width", 1)
                count = spec.get("count", 1)
                if spec.get("bitmap"):
                    count, width = (count + 7) // 8, 1
                if spec.get("type") == "string" and "enum" not in spec:
                    # 名称导入覆盖该原始字段；终止符/尾部独立说明，不能借此宣称逐字节无损。
                    if absolute == start:
                        width, count = size, 1
                if spec.get("variable_length"):
                    count = 1
                for index in range(count):
                    mask = spec.get("mask", (1 << (8 * width)) - 1)
                    if spec.get("bit_array"):
                        mask <<= index
                        step = 0
                    else:
                        step = index * spec.get("stride", width)
                    if spec.get("variable_length") and key == "skills":
                        mask = 0x1F
                    for byte in range(width):
                        put(absolute + step + byte, (mask >> (8 * byte)) & 255, target)

        for name, model in models.items():
            if model["family"] == family:
                visit(name)
        units = []
        for relative, rows in zip(source_names[2:], contracts):
            for row in rows:
                if row.get("field_id") == fid:
                    units.append({"path": relative, "record": row})
        child_rows = [row for row in children if row.get("parent_field_id") == fid]
        byte_rows = []
        targets = set()
        for byte, bits in coverage.items():
            groups: dict[tuple, int] = {}
            for bit, names in bits.items():
                targets.update(names)
                status = "modeled" if names else "unaccounted_preserve_required"
                reason = (
                    "模型字段覆盖该位；语义与范围见原字段及子合同。"
                    if names
                    else (
                        f"{fid} +0x{byte - start:X} bit{bit} 无模型映射，现有合同未证明可丢弃，须保留或明确补证。"
                    )
                )
                proof = None
                exclusion = exclusions.get((family, byte))
                if not names and exclusion and exclusion[0] & (1 << bit):
                    _, marker, status = exclusion
                    matches = [
                        (i + 1, line)
                        for i, line in enumerate(gap_lines)
                        if line.startswith("| " + marker)
                    ]
                    if len(matches) != 1:
                        raise ValueError(f"补充证据行不唯一: {marker}")
                    line_no, reason = matches[0]
                    proof = {**gap_ref, "line": line_no}
                token = (
                    status,
                    tuple(sorted(names)),
                    reason,
                    json.dumps(proof, sort_keys=True),
                )
                groups[token] = groups.get(token, 0) | (1 << bit)
            byte_rows.append(
                {
                    "offset": byte,
                    "bits": [
                        {
                            "mask": mask,
                            "status": token[0],
                            "targets": list(token[1]),
                            "reason": token[2],
                            "proof": json.loads(token[3]),
                        }
                        for token, mask in groups.items()
                    ],
                }
            )
        omitted = [
            b for row in byte_rows for b in row["bits"] if b["status"] != "modeled"
        ]
        result.append(
            {
                "field_id": fid,
                "family": family,
                "offset": start,
                "size": size,
                "targets": sorted(targets),
                "disposition": "逐位映射；未映射项逐项列证，未证弃用项必须保留",
                "source": {"path": source_names[0], "sha256": locks[source_names[0]]},
                "original_contract": {
                    k: parent[k]
                    for k in (
                        "name_zh",
                        "status",
                        "notes",
                        "sentinel_contract",
                        "unit_contract",
                        "source_file_sha256",
                    )
                    if k in parent
                },
                "children": child_rows,
                "evidence_contracts": units,
                "bytes": byte_rows,
                "unaccounted_masks": sum(
                    b["status"] == "unaccounted_preserve_required" for b in omitted
                ),
                "limitations": "名称映射表示解码来源，原始终止符与无读写尾部不等同于现代字符串；结构覆盖不表示语义完成。",
            }
        )
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--research", type=Path, required=True, help="研究 exports 根目录"
    )
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    from .model_contract import MODELS

    rows = build_coverage(MODELS, args.research, args.repo)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(rows, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
