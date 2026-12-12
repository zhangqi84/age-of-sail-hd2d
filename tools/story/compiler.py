"""构建自己的事件图；原始偏移只留在 metadata，不生成地址解释器。"""

import copy
import json

from .audit import access_operands, audit_inventory
from .fields import entity_ref, field_view, reference_address_table, shifted_view
from .ops import operation


ENTITY_KINDS = (
    "nation",
    "hero",
    "player",
    "person",
    "notable",
    "pub_npc",
    "party",
    "fleet_ship",
    "fleet",
    "ship_inventory",
    "ship",
    "ship_type",
    "port",
    "port",
    "trade_region",
    "used_ship_stock",
    "discovery",
    "item",
    "colony",
    "goods",
)


def variable(slot: int) -> dict:
    return {"kind": "variable", "name": f"v{slot}"}


def view_key(view: dict) -> list[str]:
    return sorted(part["field"] for part in view["parts"])


def unique(rows: list[dict]) -> list[dict]:
    values = {json.dumps(row, sort_keys=True): row for row in rows}
    return [values[key] for key in sorted(values)]


def compile_human(script: dict, entity_registry: dict[str, int]) -> dict:
    """人工事件复用集中 key 解析，不引入原版数量或编号区间。"""

    def resolve(value):
        if isinstance(value, dict):
            if "key" in value and value.get("kind") in ENTITY_KINDS:
                if set(value) != {"kind", "key"}:
                    raise ValueError("实体 key 引用包含不明属性")
                return entity_ref(value["kind"], value["key"], entity_registry)
            return {
                key: copy.deepcopy(child) if key == "metadata" else resolve(child)
                for key, child in value.items()
            }
        if isinstance(value, list):
            return [resolve(child) for child in value]
        return value

    result = resolve(script)
    from .schema import validate_script

    validate_script(result)
    return result


def trigger(entry: dict) -> dict:
    """上下文参数保持其领域含义；不把 type/selector 当作运行时协议。"""
    code, qualifier = entry["type"], entry["selector"]
    if code in (0xA0, 0xA1, 0xA2):
        name, parameter = {
            0xA0: ("sea_day", "voyage_day_low_byte"),
            0xA1: ("battle_before", "opponent_context"),
            0xA2: ("battle_after", "opponent_context"),
        }[code]
        return {
            "kind": name,
            "params": {} if qualifier == 255 else {parameter: qualifier},
        }
    if code == 0xA3 or code < 130:
        params = {} if code == 0xA3 else {"port": entity_ref("port", code, {})}
        if qualifier != 255:
            # 同一个活动参数可由建筑/商会接受/王宫刷新调用；不能仅按数值
            # 伪造唯一业务名称。正式 K06/K11 分派器发出同一领域上下文。
            params["activity"] = f"town_activity_{qualifier}"
        return {"kind": "town_context", "params": params}
    raise ValueError(f"未登记的入口触发族：{code}")


def _binding(raw: bytes) -> dict:
    kind = ENTITY_KINDS[raw[2]]
    owner = entity_ref(
        kind, {"capture_variable": f"v{raw[3]}"} if raw[0] == 0xD0 else raw[3], {}
    )
    return {
        "target": variable(raw[1]),
        "entity": owner,
        "view": field_view(raw[2], raw[4]),
    }


def _operand(value: dict) -> dict:
    if value["kind"] == "slot":
        return variable(value["slot"])
    if value["kind"] == "flag":
        return {"kind": "flag", "name": f"flag_{value['flag']}"}
    if value["kind"] == "bound_field":
        raise ValueError("解引用没有经过命名字段审计")
    return copy.deepcopy(value)


def _access(row: dict) -> dict:
    if row["unresolved"]:
        raise ValueError("解引用仍有未知来源")
    cases = []
    for ref in row["references"]:
        view = ref["view"]
        projection = ref.get("projection")
        if projection is None:
            if not all(
                p.get("value_kind") in ("text", "text_reference") for p in view["parts"]
            ):
                raise ValueError("数值字段缺少位宽投影")
            projection = {"kind": "field_text", "parts": view["parts"]}
        cases.append({"when_fields": view_key(view), "projection": projection})
    for ref in row["array_references"]:
        cases.append(
            {
                "when_fields": [ref["field"] + "[selected_index]"],
                "projection": ref["projection"],
            }
        )
    if not cases:
        raise ValueError("直接解引用没有有名字段候选")
    return {
        "kind": "reference_value",
        "variable": f"v{row['slot']}",
        "cases": unique(cases),
        "on_unmatched": "diagnostic_error",
    }


def _node(source: dict, audit: dict, shifts: list[dict]) -> dict:
    raw = bytes.fromhex(source["raw_hex"])
    op = operation(raw)
    plan = audit["array_lowerings"].get(source["node_id"])
    if plan:
        op = {
            "op": "capture_array_index"
            if len(plan["nodes"]) == 2 and plan["stage"] == 0
            else "select_array_element",
            "target": variable(plan["target_slot"]),
            "index": variable(plan["index_slot"]),
            "array": plan["field"],
            "initial_index": plan["initial_index"],
            "index_modulus": plan["index_modulus"],
            "guard": plan["guard"],
            "diagnostic": plan["diagnostic"],
        }
        if len(plan["nodes"]) == 2:
            op["capture_key"] = "array_" + plan["nodes"][0].rsplit(":", 1)[1].lower()
            op["paired"] = True
        return op
    rows = iter(audit["accesses"].get(source["node_id"], []))
    accesses = {}
    for direction, operand, _width in access_operands(op):
        accesses[(direction, operand["slot"])] = _access(next(rows))

    def convert(value, direction="read"):
        return (
            accesses[(direction, value["slot"])]
            if value["kind"] == "bound_field"
            else _operand(value)
        )

    if op["op"] in ("assign", "assign_text", "arithmetic"):
        op["target"] = convert(
            op["target"], "read_write" if op["op"] == "arithmetic" else "write"
        )
        op["value"] = convert(op["value"])
        if shifts:
            cases = []
            for shift in shifts:
                before = shifted_view(shift["type"], shift["from_offset"])
                after = shifted_view(shift["type"], shift["to_offset"])
                cases.append(
                    {
                        "when_fields": view_key(before),
                        "operand": shift["operand"],
                        "select_view": after,
                    }
                )
            op["reference_cases"] = unique(cases)
            op["reference_policy"] = "retain_captured_owner_or_diagnostic_error"
    elif op["op"] == "if":
        for side in ("left", "right"):
            op["condition"][side] = convert(op["condition"][side])
    elif op["op"] == "native":
        if raw[0] in (0xD0, 0xDC):
            op["args"] = _binding(raw)
        else:
            args = {}
            for key, value in op["args"].items():
                if key == "text_index":
                    if not source.get("text_ref"):
                        raise ValueError("缺少 text_id")
                    args["text_id"] = source["text_ref"]["text_id"]
                elif key.endswith("_slot"):
                    args[key.removesuffix("_slot")] = variable(value)
                elif key in ("hero", "ship_type", "person"):
                    args[key] = entity_ref(key, value, {})
                else:
                    args[key] = value
            op["args"] = args
    return op


def compile_inventory(inventory: dict) -> tuple[dict[str, dict], dict]:
    """失败聚合到 report，任何错误都不发布半成品事件文件。"""
    audit = audit_inventory(inventory)
    errors = (
        list(inventory.get("errors", [])) + audit["errors"] + audit["projection_errors"]
    )
    shifts = {}
    for row in audit["reference_shifts"]:
        shifts.setdefault(row["node_id"], []).append(row)
    scripts = {}
    for source_script in inventory["scripts"]:
        name = source_script["source"].removesuffix(".DAT").lower()
        script = {
            "format_version": 1,
            "script": name,
            "entries": [],
            "nodes": {},
            "reference_addresses": reference_address_table(),
        }
        for section in source_script["sections"]:
            ids = {n["section_offset"]: n["node_id"] for n in section["nodes"]}
            for entry in section["entries"]:
                try:
                    script["entries"].append(
                        {
                            "id": entry["entry_id"],
                            "trigger": trigger(entry),
                            "scope": entry["scope"],
                            "chapter": section["chapter"],
                            "section": section["section"],
                            "start": ids[entry["target"] - section["source_offset"]],
                            "metadata": {
                                "type": entry["type"],
                                "selector": entry["selector"],
                                "source_id": entry["entry_id"],
                            },
                        }
                    )
                except (ValueError, KeyError) as exc:
                    errors.append({"id": entry["entry_id"], "reason": str(exc)})
            for source in section["nodes"]:
                identifier = source["node_id"]
                try:
                    node = _node(source, audit, shifts.get(identifier, []))
                    node["successors"] = [ids[pc] for pc in source["successors"]]
                    node["metadata"] = {
                        "source_id": identifier,
                        "source_offset": source["source_offset"],
                        "raw_hex": source["raw_hex"],
                        "opcode": source["opcode"],
                    }
                    if source["opcode"] == "f4":
                        node["metadata"]["physical_cursor_logical_pc_divergence"] = True
                    script["nodes"][identifier] = node
                except (ValueError, KeyError) as exc:
                    errors.append({"id": identifier, "reason": str(exc)})
        scripts[name] = script
    audit["errors"] = sorted(errors, key=lambda row: (row["id"], row["reason"]))
    return ({} if errors else scripts), audit
