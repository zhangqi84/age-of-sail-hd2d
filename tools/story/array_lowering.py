"""离线识别连续同值位移，把有证据的数组地址计算改成命名数组选取。

只接受紧跟绑定、无其他前驱或入口的完整元素步长。WORD 数组的两个
BYTE 加法之间没有可观察指令，输出仍保留两个节点：捕获下标、选择元素。
不推断跨事件输入的取值域；产物必须检查整数类型和实际数组边界。
"""

from tools.schema.model_contract import MODELS

from .fields import BINDING_MODELS


def array_plans(section: dict, requested: set[str]) -> dict[str, dict]:
    nodes = {n["section_offset"]: n for n in section["nodes"]}
    roots = {e["target"] - section["source_offset"] for e in section["entries"]}
    predecessors = {pc: set() for pc in nodes}
    for pc, node in nodes.items():
        for target in node["successors"]:
            predecessors[target].add(pc)
    result = {}
    for pc, node in nodes.items():
        raw = bytes.fromhex(node["raw_hex"])
        if raw[0] not in (0xD0, 0xDC) or len(node["successors"]) != 1:
            continue
        candidates = []
        for model in BINDING_MODELS.get(raw[2], ()):
            for name, field in MODELS[model]["fields"].items():
                width, base = field.get("width", 1), field.get("offset", -1)
                if (
                    field["type"] == "integer"
                    and "count" in field
                    and "mask" not in field
                    and width in (1, 2)
                    and base <= raw[4] < base + width * field["count"]
                    and (raw[4] - base) % width == 0
                ):
                    candidates.append((f"{model}.{name}", field))
        if len(candidates) != 1:
            continue
        path, field = candidates[0]
        width = field.get("width", 1)
        chain, cursor, previous, index_slot = [], node["successors"][0], pc, None
        for _ in range(width):
            following = nodes[cursor]
            code = bytes.fromhex(following["raw_hex"])
            if (
                code[0] != 0x40
                or code[1] != raw[1]
                or code[2] == raw[1]
                or index_slot is not None
                and code[2] != index_slot
                or predecessors[cursor] != {previous}
                or cursor in roots
                or len(following["successors"]) != 1
            ):
                break
            index_slot = code[2]
            chain.append(following)
            previous, cursor = cursor, following["successors"][0]
        if len(chain) != width or chain[0]["node_id"] not in requested:
            continue
        plan = {
            "binding_id": node["node_id"],
            "type": raw[2],
            "target_slot": raw[1],
            "index_slot": index_slot,
            "field": path,
            "initial_index": (raw[4] - field["offset"]) // width,
            "index_modulus": 65536 // width,
            "width_bits": width * 8,
            "nodes": [n["node_id"] for n in chain],
            "guard": "integer_index_and_actual_array_bounds",
            "diagnostic": "跨入口保留输入须为整数且落在命名数组内；不把未知值解释成地址",
        }
        for index, item in enumerate(chain):
            result[item["node_id"]] = {**plan, "stage": index}
    return result
