"""SNDT 目录、入口与指令的独立结构解析；研究节点仅在验证器中读取。

依据 MOD09:B:DISPATCH 与 MOD09:A:opcode，所有目录整数为大端。
这里只解码原件，不运行脚本。F4 为 DOS 普通结局终止边界。
"""

SPECIAL_SIZES = {
    0xC0: 2,
    0xC3: 1,
    0xC4: 1,
    0xC5: 2,
    0xC7: 1,
    0xC8: 3,
    0xC9: 4,
    0xCA: 2,
    0xCB: 6,
    0xCC: 3,
    0xCD: 2,
    0xD0: 5,
    0xD1: 2,
    0xD4: 3,
    0xDC: 5,
    0xE2: 3,
    0xE3: 3,
    0xE4: 2,
    0xE6: 2,
    0xE7: 2,
    0xE8: 2,
    0xE9: 2,
    0xEA: 2,
    0xEB: 4,
    0xEC: 2,
    0xED: 2,
    0xEE: 2,
    0xF0: 1,
    0xF1: 1,
    0xF2: 1,
    0xF4: 2,
    0xF8: 1,
    0xF9: 3,
    0xFA: 4,
    0xFB: 2,
    0xFC: 3,
    0xFE: 3,
    0xFF: 1,
}


def number(data: bytes, offset: int, width: int) -> int:
    if offset < 0 or offset + width > len(data):
        raise ValueError(f"截断的整数：{offset}/{width}")
    return int.from_bytes(data[offset : offset + width], "big")


def decode_instruction(data: bytes, pc: int, base: int) -> dict:
    opcode = number(data, pc, 1)
    group, dst, src, mode = (
        opcode >> 6,
        (opcode >> 4) & 3,
        (opcode >> 2) & 3,
        opcode & 3,
    )
    kind = ("assignment", "arithmetic", "condition", "special")[group]
    size = 3
    if group == 0:
        if (
            mode == 2
            or (dst == 3 and (src != 1 or mode != 0))
            or (dst < 2 and src == 2)
            or (dst == 2 and (src == 0 or mode != 0))
        ):
            raise ValueError(f"非法赋值码：{opcode:02x}")
        size = 4 if dst != 2 and mode == 0 and src == 3 else 3
    elif group == 2:
        if dst == 3 or (dst == 2 and (src < 2 or mode > 1)):
            raise ValueError(f"非法条件码：{opcode:02x}")
        size = 4 if dst == 2 and src == 3 else 5
    elif group == 3:
        if opcode not in SPECIAL_SIZES:
            raise ValueError(f"未知原生命令：{opcode:02x}")
        size = SPECIAL_SIZES[opcode]
    number(data, pc, size)
    successors = [pc + size]
    if group == 2:
        successors.append(number(data, pc + size - 2, 2))
    if opcode == 0xFE:
        kind, successors = "jump", [number(data, pc + 1, 2)]
    if opcode == 0xF2:
        kind, successors = "stop_event", []
    if opcode == 0xF4:
        successors = []
    result = {
        "section_offset": pc,
        "source_offset": base + pc,
        "opcode": f"{opcode:02x}",
        "kind": kind,
        "size": size,
        "raw_hex": data[pc : pc + size].hex(),
        "successors": successors,
        "status": "physical_cursor_logical_pc_divergence"
        if opcode == 0xF4
        else "decoded",
    }
    if opcode in (0xC8, 0xC9, 0xD4, 0xFA):
        result["text_index"] = number(
            data, pc + (2 if opcode in (0xC9, 0xFA) else 1), 2
        )
    return result


def reachable(nodes: list[dict], starts: list[int]) -> set[int]:
    by_pc = {node["section_offset"]: node for node in nodes}
    seen, pending = set(), list(starts)
    while pending:
        pc = pending.pop()
        if pc in seen:
            continue
        if pc not in by_pc:
            raise ValueError(f"后继不是有效节点：{pc}")
        seen.add(pc)
        pending.extend(by_pc[pc]["successors"])
    return seen


def directory(data: bytes, start: int, width: int, base: int, end: int) -> list[int]:
    offsets = []
    cursor = start
    while True:
        value = number(data, cursor, width)
        cursor += width
        if value == (1 << (width * 8)) - 1:
            break
        absolute = base + value
        if (
            absolute >= end
            or absolute <= cursor
            or (offsets and absolute <= offsets[-1])
        ):
            raise ValueError("目录越界或顺序错误")
        offsets.append(absolute)
        if offsets and cursor >= offsets[0]:
            raise ValueError("目录缺少哨兵")
    if not offsets or cursor != offsets[0]:
        raise ValueError("目录尾与正文起点不一致")
    return offsets


def decode_section(data: bytes, base: int) -> dict:
    entries, cursor = [], 0
    while True:
        raw = number(data, cursor, 4)
        typ, selector, target = raw >> 24, (raw >> 16) & 255, raw & 65535
        if typ == 255:
            cursor += 4
            break
        entries.append(
            {
                "type": typ,
                "selector": selector,
                "target": base + target,
                "source_offset": base + cursor,
                "ordinal": len(entries),
            }
        )
        cursor += 4
    nodes, occupied = {}, {}
    pending = [e["target"] - base for e in entries]
    while pending:
        pc = pending.pop()
        if pc in nodes:
            continue
        if not cursor <= pc < len(data):
            raise ValueError(f"入口/后继越过节正文：{base}+{pc}")
        node = decode_instruction(data, pc, base)
        for byte in range(pc, pc + node["size"]):
            if byte in occupied:
                raise ValueError("重叠指令")
            occupied[byte] = pc
        nodes[pc] = node
        pending.extend(node["successors"])
    # 入口之外的保留字节不猜成指令；保留跨度和原因供人工核对。
    gaps = []
    for byte in range(cursor, len(data)):
        if byte in occupied:
            continue
        if gaps and gaps[-1][1] == base + byte:
            gaps[-1][1] += 1
        else:
            gaps.append([base + byte, base + byte + 1])
    return {
        "source_offset": base,
        "entries": entries,
        "nodes": [nodes[pc] for pc in sorted(nodes)],
        "unvisited_spans": gaps,
    }


def decode_script(data: bytes, name: str) -> dict:
    if data[:4] != b"SNDT":
        raise ValueError("缺少 SNDT 签名")
    chapters = directory(data, 16, 4, 0, len(data))
    sections = []
    for chapter, start in enumerate(chapters):
        end = chapters[chapter + 1] if chapter + 1 < len(chapters) else len(data)
        offsets = directory(data, start, 2, start, end)
        for section, offset in enumerate(offsets):
            stop = offsets[section + 1] if section + 1 < len(offsets) else end
            decoded = decode_section(data[offset:stop], offset)
            decoded.update(chapter=chapter, section=section)
            sections.append(decoded)
    return {"source": name, "chapters": len(chapters), "sections": sections}
