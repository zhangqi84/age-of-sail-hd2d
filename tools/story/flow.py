"""离线 CFG 引用候选传播；不解释游戏，不把引用变成运行时地址。

入口沿用槽位的未知值；绑定捕获的实体以绑定节点为身份。合流保留所有
可能引用，数值覆盖会杀死旧引用。此分析保守地报告不能证明的解引用，
不会因为某个前驱有绑定就把其他未知前驱当作已绑定。
"""

from collections import deque
from dataclasses import dataclass
from operator import add, and_, eq, ge, le, mul, ne, or_, sub

from .ops import operation


@dataclass(frozen=True, order=True)
class Reference:
    binding_id: str
    type: int
    offset: int


@dataclass(frozen=True, order=True)
class ArrayReference:
    binding_id: str
    selection_id: str
    field: str


@dataclass(frozen=True)
class Value:
    # None 为未知整数；空集表示没有整数分支。引用与整数可在合流后共存。
    numbers: frozenset[int] | None = None
    references: frozenset[Reference] = frozenset()
    unknown_reference: bool = False
    arrays: frozenset[ArrayReference] = frozenset()


UNKNOWN = Value(unknown_reference=True)
NUMBER = Value()
LIMIT = 64  # 分析预算，不是游戏实体数量或运行时规则。


def literal(value: int) -> Value:
    return Value(frozenset([value & 0xFFFF]))


def join(left: Value, right: Value) -> Value:
    numbers = (
        None
        if left.numbers is None or right.numbers is None
        else left.numbers | right.numbers
    )
    if numbers is not None and len(numbers) > LIMIT:
        numbers = None
    refs = left.references | right.references
    overflow = len(refs) > LIMIT
    return Value(
        numbers,
        frozenset() if overflow else refs,
        left.unknown_reference or right.unknown_reference or overflow,
        left.arrays | right.arrays,
    )


def get_value(operand: dict, state: dict[int, Value]) -> Value:
    kind = operand["kind"]
    if kind == "literal":
        return literal(operand["value"])
    if kind == "slot":
        return state.get(operand["slot"], UNKNOWN)
    # 解引用读到的数值不自动继承地址类型；商品名称引用单元另由生成器处理。
    return NUMBER


def numeric(operator: str, left: int, right: int) -> int:
    if operator == "divide":
        return 0xFFFF if right == 0 else left // right
    return {
        "add": add,
        "subtract": sub,
        "multiply": mul,
        "bit_or": or_,
        "bit_and": and_,
    }[operator](left, right) & 0xFFFF


def arithmetic(left: Value, right: Value, operator: str) -> tuple[Value, str | None]:
    reason = None
    references = set()
    unknown = (
        left.unknown_reference or right.unknown_reference or bool(right.references)
    )
    if left.arrays or right.arrays:
        reason, unknown = "命名数组选择后出现尚未降级的引用算术", True
    if left.references:
        if right.numbers is None or right.references or right.unknown_reference:
            reason, unknown = "引用位移不是已知整数", True
        elif operator not in ("add", "subtract"):
            reason, unknown = "引用参与非位移算术", True
        else:
            for ref in left.references:
                for delta in right.numbers:
                    references.add(
                        Reference(
                            ref.binding_id,
                            ref.type,
                            numeric(operator, ref.offset, delta),
                        )
                    )
    numbers = None
    if (
        operator == "bit_and"
        and left.numbers is None
        and not left.references
        and not left.unknown_reference
        and right.numbers is not None
        and len(right.numbers) == 1
        and not unknown
    ):
        mask = next(iter(right.numbers))
        if mask < LIMIT:
            # 掩码可有空洞；列出其所有子掩码而不是擅自补成连续范围。
            numbers = frozenset(x for x in range(mask + 1) if x & mask == x)
    if left.numbers is not None and right.numbers is not None:
        numbers = frozenset(
            numeric(operator, a, b) for a in left.numbers for b in right.numbers
        )
        if len(numbers) > LIMIT:
            numbers = None
    if len(references) > LIMIT:
        references, unknown, reason = set(), True, "引用候选超出分析预算"
    return Value(numbers, frozenset(references), unknown), reason


def branch_states(op: dict, state: dict[int, Value]) -> list[dict[int, Value] | None]:
    condition = op["condition"]
    a, b = condition["left"], condition["right"]
    left, right = get_value(a, state), get_value(b, state)
    if (
        left.numbers is None
        or right.numbers is None
        or left.references
        or right.references
        or left.arrays
        or right.arrays
        or left.unknown_reference
        or right.unknown_reference
    ):
        return [state, state]
    compare = {
        "equal": eq,
        "not_equal": ne,
        "greater_or_equal": ge,
        "less_or_equal": le,
    }[condition["operator"]]
    result = []
    for outcome in (True, False):
        pairs = [
            (x, y)
            for x in left.numbers
            for y in right.numbers
            if compare(x, y) == outcome
        ]
        if not pairs:
            result.append(None)
            continue
        refined = state.copy()
        for operand, values in ((a, {x for x, _ in pairs}), (b, {y for _, y in pairs})):
            if operand["kind"] == "slot":
                refined[operand["slot"]] = Value(frozenset(values))
        result.append(refined)
    return result


def transfer(
    node: dict, state: dict[int, Value], plans: dict | None = None
) -> tuple[dict, list[str]]:
    raw = bytes.fromhex(node["raw_hex"])
    op = operation(raw)
    result, errors = state.copy(), []
    if plans and node["node_id"] in plans:
        plan = plans[node["node_id"]]
        # 分析抽象在第一个节点已知最终字段；运行时两节点仍分为捕获和选取。
        # 计划已证明中间无入口/前驱/可观察动作，不能用于一般指针表达式。
        result[plan["target_slot"]] = Value(
            frozenset(),
            arrays=frozenset(
                [ArrayReference(plan["binding_id"], plan["nodes"][-1], plan["field"])]
            ),
        )
    elif raw[0] in (0xD0, 0xDC):
        result[raw[1]] = Value(
            frozenset(), frozenset([Reference(node["node_id"], raw[2], raw[4])])
        )
    elif op["op"] in ("assign", "assign_text") and op["target"]["kind"] == "slot":
        value = get_value(op["value"], state)
        if op.get("value_width_bits") == 8:
            value = (
                NUMBER
                if value.numbers is None
                else Value(frozenset(x & 255 for x in value.numbers))
            )
        result[op["target"]["slot"]] = value
    elif op["op"] == "arithmetic":
        slot = op["target"]["slot"]
        value, error = arithmetic(
            state.get(slot, UNKNOWN), get_value(op["value"], state), op["operator"]
        )
        result[slot] = value
        if error:
            errors.append(error)
    elif raw[0] == 0xEB:
        # 继承 interpreter-contract 的脚本随机：非零上界取余，不包含上界。
        upper = int.from_bytes(raw[2:], "big")
        result[raw[1]] = (
            Value(frozenset(range(upper)))
            if 0 < upper <= LIMIT
            else literal(0)
            if upper == 0
            else NUMBER
        )
    elif raw[0] in (0xC9, 0xEA, 0xED, 0xEE):
        result[raw[1]] = NUMBER
    elif raw[0] == 0xE2:
        result[raw[2]] = NUMBER
    elif raw[0] == 0xF8:
        result[63] = literal(0)
    return result, errors


def _accesses(op: dict) -> list[tuple[str, dict]]:
    pairs = []
    if op["op"] in ("assign", "assign_text"):
        pairs = [("write", op["target"]), ("read", op["value"])]
    elif op["op"] == "arithmetic":
        pairs = [("read_write", op["target"]), ("read", op["value"])]
    elif op["op"] == "if":
        pairs = [("read", op["condition"][side]) for side in ("left", "right")]
    return [
        (direction, operand)
        for direction, operand in pairs
        if operand["kind"] == "bound_field"
    ]


def _defined_slot(op: dict) -> int | None:
    if op["op"] in ("assign", "assign_text", "arithmetic"):
        return op["target"].get("slot") if op["target"]["kind"] == "slot" else None
    if op["op"] == "native":
        if "destination_slot" in op["args"]:
            return op["args"]["destination_slot"]
        if op["command"] == "e2":
            return op["args"]["amount_slot"]
        if op["command"] == "f8":
            return 63
    return None


def _critical_slots(nodes: dict[int, dict]) -> dict[int, set[int]]:
    """按程序点反向切片，仅保持引用位移与相关循环计数器的数值精度。

    同一槽前半段是引用、后半段是普通计数器；不能仅凭槽号永远保留数值。
    非关键整数在状态过多时扩为未知，所有引用候选仍保留。
    """
    ops = {pc: operation(bytes.fromhex(n["raw_hex"])) for pc, n in nodes.items()}
    refs = {pc: set() for pc in nodes}
    changed = True
    while changed:
        changed = False
        for pc, op in ops.items():
            after = refs[pc].copy()
            slot = _defined_slot(op)
            if slot is not None:
                after.discard(slot)
                if op["op"] == "native" and op["command"] in ("d0", "dc"):
                    after.add(slot)
                elif (
                    op["op"] == "assign"
                    and op["value"]["kind"] == "slot"
                    and op["value"]["slot"] in refs[pc]
                ):
                    after.add(slot)
                elif op["op"] == "arithmetic" and slot in refs[pc]:
                    after.add(slot)
            for successor in nodes[pc]["successors"]:
                combined = refs[successor] | after
                if combined != refs[successor]:
                    refs[successor] = combined
                    changed = True
    shifts = {
        pc
        for pc, op in ops.items()
        if op["op"] == "arithmetic" and op["target"]["slot"] in refs[pc]
    }
    # 源格式按 section_offset 排列；所有回边覆盖区间是循环的保守超集。
    loops = [
        (target, pc)
        for pc, n in nodes.items()
        for target in n["successors"]
        if target <= pc and any(target <= shift <= pc for shift in shifts)
    ]
    seeds = {pc: set() for pc in nodes}
    for pc, op in ops.items():
        if pc in shifts and op["value"]["kind"] == "slot":
            seeds[pc].add(op["value"]["slot"])
        if op["op"] == "if" and any(start <= pc <= end for start, end in loops):
            seeds[pc].update(
                op["condition"][side]["slot"]
                for side in ("left", "right")
                if op["condition"][side]["kind"] == "slot"
            )
    critical = {pc: values.copy() for pc, values in seeds.items()}
    changed = True
    while changed:
        changed = False
        for pc, op in reversed(list(ops.items())):
            needed = set().union(*(critical[s] for s in nodes[pc]["successors"]))
            slot = _defined_slot(op)
            if slot in needed:
                needed.remove(slot)
                if op["op"] in ("assign", "arithmetic"):
                    if op["op"] == "arithmetic":
                        needed.add(slot)
                    if op["value"]["kind"] == "slot":
                        needed.add(op["value"]["slot"])
            needed |= seeds[pc]
            if needed != critical[pc]:
                critical[pc] = needed
                changed = True
    return critical


def analyze_section(section: dict, plans: dict | None = None) -> dict:
    nodes = {n["section_offset"]: n for n in section["nodes"]}
    incoming = {}
    contexts = {}
    critical = _critical_slots(nodes)
    widened = set()
    pending = deque()

    def merge(pc: int, state: dict[int, Value]) -> None:
        if pc not in nodes:
            raise ValueError(f"分析后继不是有效指令：{pc}")
        # 同一随机数被加两次是 2*i，不是两个独立随机数之和。关键输入在
        # 第一次使用前拆成互斥路径；其后复制、条件和位移沿用同一个值。
        for slot in sorted(critical[pc]):
            value = state.get(slot, UNKNOWN)
            if value.numbers is not None and len(value.numbers) > 1:
                for number in sorted(value.numbers):
                    branch = state.copy()
                    branch[slot] = Value(
                        frozenset([number]),
                        value.references,
                        value.unknown_reference,
                        value.arrays,
                    )
                    merge(pc, branch)
                return
        # 路径上的计数器/引用必须成对保留；先逐槽求并集会把循环第 n 轮
        # 的计数器与第 m 轮的引用错配，制造不存在的越界访问。
        known = contexts.setdefault(pc, set())
        if len(known) >= 32:
            widened.add(pc)
        if pc in widened:
            state = {
                slot: Value(
                    None, value.references, value.unknown_reference, value.arrays
                )
                if slot not in critical[pc] and value.numbers
                else value
                for slot, value in state.items()
            }
        key = tuple(sorted(state.items()))
        if key in known:
            return
        known.add(key)
        pending.append((pc, state.copy()))
        if pc not in incoming:
            incoming[pc] = state.copy()
        else:
            old = incoming[pc]
            incoming[pc] = {
                slot: join(old.get(slot, UNKNOWN), state.get(slot, UNKNOWN))
                for slot in old.keys() | state.keys()
            }

    for entry in section["entries"]:
        merge(entry["target"] - section["source_offset"], {63: literal(0)})
    seen_errors = set()
    shifts = set()
    steps = 0
    while pending:
        pc, state = pending.popleft()
        node = nodes[pc]
        result, errors = transfer(node, state, plans)
        seen_errors.update((node["node_id"], error) for error in errors)
        op = operation(bytes.fromhex(node["raw_hex"]))
        if op["op"] == "arithmetic" and not (plans and node["node_id"] in plans):
            left = state.get(op["target"]["slot"], UNKNOWN)
            right = get_value(op["value"], state)
            if left.references and right.numbers is not None:
                for ref in left.references:
                    for delta in right.numbers:
                        shifts.add(
                            (
                                node["node_id"],
                                ref.binding_id,
                                ref.type,
                                ref.offset,
                                delta,
                                numeric(op["operator"], ref.offset, delta),
                            )
                        )
        branches = (
            branch_states(op, result)
            if op["op"] == "if"
            else [result] * len(node["successors"])
        )
        for target, branch in zip(node["successors"], branches, strict=True):
            if branch is not None:
                merge(target, branch)
        steps += 1
        if steps > 200000:
            raise ValueError("控制流分析未在预算内收敛；不能发布不完整映射")
    accesses = {}
    for pc, state in sorted(incoming.items()):
        node = nodes[pc]
        rows = []
        for direction, operand in _accesses(operation(bytes.fromhex(node["raw_hex"]))):
            value = state.get(operand["slot"], UNKNOWN)
            rows.append(
                {
                    "direction": direction,
                    "slot": operand["slot"],
                    "references": [
                        {
                            "binding_id": ref.binding_id,
                            "type": ref.type,
                            "offset": ref.offset,
                        }
                        for ref in sorted(value.references)
                    ],
                    "array_references": [
                        {
                            "binding_id": ref.binding_id,
                            "selection_id": ref.selection_id,
                            "field": ref.field,
                        }
                        for ref in sorted(value.arrays)
                    ],
                    "unresolved": value.unknown_reference
                    or value.numbers is None
                    or bool(value.numbers),
                }
            )
        if rows:
            accesses[node["node_id"]] = rows
    return {
        "accesses": accesses,
        "errors": [
            {"id": node, "reason": reason} for node, reason in sorted(seen_errors)
        ],
        "iterations": steps,
        "reference_shifts": [
            {
                "node_id": n,
                "binding_id": b,
                "type": t,
                "from_offset": a,
                "operand": value,
                "to_offset": z,
            }
            for n, b, t, a, value, z in sorted(shifts)
        ],
        "widened_nodes": [nodes[pc]["node_id"] for pc in sorted(widened)],
    }
