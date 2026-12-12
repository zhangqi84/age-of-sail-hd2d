"""构建阶段把数值读写降为有名字段的位投影，不生成 DOS 内存镜像。"""

from .ops import operation


def immediate_read_mask(section: dict, node_id: str) -> dict | None:
    """只证明无间隔、无分叉的纯整数 AND；不穿过服务调用或等待。"""
    nodes = {n["section_offset"]: n for n in section["nodes"]}
    node = next(n for n in nodes.values() if n["node_id"] == node_id)
    op = operation(bytes.fromhex(node["raw_hex"]))
    if (
        op["op"] != "assign"
        or op["target"]["kind"] != "slot"
        or op["value"]["kind"] != "bound_field"
        or len(node["successors"]) != 1
    ):
        return None
    following = nodes[node["successors"][0]]
    consumer = operation(bytes.fromhex(following["raw_hex"]))
    if (
        consumer["op"] != "arithmetic"
        or consumer["operator"] != "bit_and"
        or consumer["target"] != op["target"]
        or consumer["value"]["kind"] != "literal"
    ):
        return None
    return {"mask": consumer["value"]["value"], "consumer_id": following["node_id"]}


def _parts(view: dict, requested: int, write: bool) -> list[dict]:
    result, covered = [], 0
    expanded = []
    for part in view["parts"]:
        if "bit_array_count" in part:
            for index in range(part["bit_array_count"]):
                item = {
                    **part,
                    "field": f"{part['field']}[{index}]",
                    "mask": part["mask"] << index,
                }
                item.pop("bit_array_count")
                expanded.append(item)
        else:
            expanded.append(part)
    for part in expanded:
        kind = part.get("value_kind", "integer")
        if (
            kind not in ("integer", "boolean", "enum")
            or kind == "enum"
            and "codes" not in part
        ):
            raise ValueError(f"字段编码尚未显式登记：{part['field']}")
        storage_mask = (1 << part["width_bits"]) - 1
        field_mask = part.get("mask", storage_mask)
        used = requested & field_mask
        if not used:
            continue
        if used & covered:
            raise ValueError("有名投影位域重叠，不能隐式选择其中之一")
        covered |= used
        row = {
            "field": part["field"],
            "mask": used,
            "shift": part.get("shift", 0),
            "encoding": kind,
        }
        for key in ("codes", "semantics", "diagnostic"):
            if key in part:
                row[key] = part[key]
        if write:
            # 掩码位置是原数值的位次，先移回模型值再保留未写入部分。
            row["preserve_mask"] = (field_mask & ~used) >> row["shift"]
        result.append(row)
    if requested & ~covered:
        raise ValueError(f"读写涉及未命名位：0x{requested & ~covered:04X}")
    return result


def read_projection(view: dict, width: int, effective_mask: int | None = None) -> dict:
    """有效掩码必须来自独立的 CFG 证明，不由字段实际宽度反推。"""
    if width not in (8, 16):
        raise ValueError("数值读取位宽只能是 BYTE 或 WORD")
    mask = (1 << width) - 1 if effective_mask is None else effective_mask
    if type(mask) is not int or not 0 <= mask < 1 << width:
        raise ValueError("有效位掩码超出原读取宽度")
    return {
        "kind": "field_bits",
        "parts": _parts(view, mask, False),
        "mask": mask,
        "width_bits": width,
        "signed": False,
    }


def write_projection(view: dict, width: int) -> dict:
    """BYTE 写 WORD 字段保留高位；位域写只更新参与的有名属性。"""
    if width not in (8, 16):
        raise ValueError("数值写入位宽只能是 BYTE 或 WORD")
    mask = (1 << width) - 1
    return {
        "kind": "field_update",
        "parts": _parts(view, mask, True),
        "width_bits": width,
    }
