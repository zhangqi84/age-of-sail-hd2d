"""离线访问候选审计；与最终有名字段表达式生成、跨字节位宽验证分离。"""

from .array_lowering import array_plans
from .fields import field_view
from .flow import analyze_section
from .ops import operation
from .projection import immediate_read_mask, read_projection, write_projection


def access_operands(op: dict) -> list[tuple[str, dict, int]]:
    """按传播器相同顺序列出直接解引用；宽度来自指令读/写合同。"""
    pairs = []
    if op["op"] in ("assign", "assign_text"):
        pairs = [
            ("write", op["target"], op.get("width_bits", 0)),
            ("read", op["value"], op.get("value_width_bits", 0)),
        ]
    elif op["op"] == "arithmetic":
        pairs = [
            ("read_write", op["target"], op["width_bits"]),
            ("read", op["value"], 8),
        ]
    elif op["op"] == "if":
        condition = op["condition"]
        pairs = [
            (
                "read",
                condition[side],
                condition.get(side + "_width_bits", condition["width_bits"]),
            )
            for side in ("left", "right")
        ]
    return [
        (direction, operand, width)
        for direction, operand, width in pairs
        if operand["kind"] == "bound_field"
    ]


def audit_inventory(inventory: dict) -> dict:
    nodes = {node["node_id"]: node for node in inventory["nodes"]}
    accesses, errors, links, sections = {}, [], [], []
    projection_errors, proofs, lowerings, shifts = [], {}, {}, []
    unresolved_count, unmapped_count = 0, 0
    for script in inventory["scripts"]:
        for ordinal, section in enumerate(script["sections"]):
            try:
                plans = array_plans(section, {n["node_id"] for n in section["nodes"]})
                analysis = analyze_section(section, plans=plans)
                lowerings.update(plans)
                shifts.extend(analysis["reference_shifts"])
            except ValueError as exc:
                errors.append(
                    {"id": f"{script['source']}:section:{ordinal}", "reason": str(exc)}
                )
                continue
            sections.append(
                {
                    "source": script["source"],
                    "section_ordinal": ordinal,
                    "iterations": analysis["iterations"],
                    "widened_nodes": analysis["widened_nodes"],
                }
            )
            errors.extend(analysis["errors"])
            for node_id, rows in analysis["accesses"].items():
                op = operation(bytes.fromhex(nodes[node_id]["raw_hex"]))
                for row, (direction, operand, width) in zip(
                    rows, access_operands(op), strict=True
                ):
                    row["width_bits"] = width
                    if row["unresolved"]:
                        errors.append(
                            {
                                "id": node_id,
                                "slot": row["slot"],
                                "reason": "解引用仍包含未知来源或整数路径",
                            }
                        )
                        unresolved_count += 1
                    link_refs = []
                    for ref in row["array_references"]:
                        plan = plans[ref["selection_id"]]
                        # 无偏移运行时投影；下标由选择节点捕获，之后修改输入槽不重选。
                        view = {
                            "parts": [
                                {
                                    "field": ref["field"] + "[selected_index]",
                                    "width_bits": plan["width_bits"],
                                    "signed": False,
                                }
                            ]
                        }
                        try:
                            ref["projection"] = (
                                read_projection(view, width)
                                if direction == "read"
                                else write_projection(view, width)
                            )
                        except ValueError as exc:
                            projection_errors.append(
                                {
                                    "id": node_id,
                                    "reason": str(exc),
                                    "binding_id": ref["binding_id"],
                                }
                            )
                    for ref in row["references"]:
                        try:
                            ref["view"] = field_view(ref["type"], ref["offset"])
                        except ValueError as exc:
                            errors.append(
                                {
                                    "id": node_id,
                                    "reference": ref.copy(),
                                    "reason": str(exc),
                                }
                            )
                            unmapped_count += 1
                        if (
                            "view" in ref
                            and width in (8, 16)
                            and not any(
                                part.get("value_kind") in ("text", "text_reference")
                                for part in ref["view"]["parts"]
                            )
                        ):
                            try:
                                if direction == "read":
                                    proof = immediate_read_mask(section, node_id)
                                    ref["projection"] = read_projection(
                                        ref["view"],
                                        width,
                                        proof["mask"] if proof else None,
                                    )
                                    if proof and proof["mask"] < (1 << width) - 1:
                                        proofs[node_id] = proof
                                else:
                                    ref["projection"] = write_projection(
                                        ref["view"], width
                                    )
                            except ValueError as exc:
                                projection_errors.append(
                                    {
                                        "id": node_id,
                                        "reason": str(exc),
                                        "binding_id": ref["binding_id"],
                                    }
                                )
                        # 包含跨字节 WORD 访问，不只匹配恰好从 0x2C 开始。
                        if ref["type"] == 3 and ref["offset"] <= 0x2C < ref[
                            "offset"
                        ] + max(1, width // 8):
                            link_refs.append(ref["binding_id"])
                    if link_refs:
                        links.append(
                            {
                                "node_id": node_id,
                                "direction": direction,
                                "width_bits": width,
                                "field": "Person.raw_fleet_index",
                                "entries": sorted(inventory["owners"].get(node_id, [])),
                                "bindings": sorted(set(link_refs)),
                                "value_or_source": op.get("value", operand)
                                if direction != "read"
                                else operand,
                            }
                        )
                accesses[node_id] = rows
    return {
        "counts": {
            "sections": len(sections),
            "access_nodes": len(accesses),
            "unresolved_accesses": unresolved_count,
            "unmapped_candidates": unmapped_count,
            "person_fleet_link_accesses": len(links),
        },
        "sections": sections,
        "accesses": dict(sorted(accesses.items())),
        "person_fleet_link_accesses": sorted(
            links, key=lambda row: (row["node_id"], row["direction"])
        ),
        "errors": sorted(errors, key=lambda error: (error["id"], error["reason"])),
        "projection_errors": sorted(
            projection_errors, key=lambda error: (error["id"], error["reason"])
        ),
        "read_mask_proofs": dict(sorted(proofs.items())),
        "array_lowerings": dict(sorted(lowerings.items())),
        "reference_shifts": shifts,
        "limits": [
            "只统计字节码直接解引用；native 服务内部读写由领域副作用合同另行登记",
            "高位丢弃只接受紧邻、无分叉的同槽常量 AND；最终生成器必须保留证明关联且不在中间引入可观察动作",
            "引用算术的有名字段降级仍须最终生成器验证；此报告不能直接作为运行时事件加载",
            "保守路径候选不是动态游戏运行证明；未解析来源不会自动归入任一字段",
        ],
    }
