"""剧情入口可达性审计（M6-A T1，#230）。

输入是编译后的剧情数据目录（含 events/index.json 与 snr*.json），不读原版文件。
口径与执行器一致：
- 入口选择照 core/rules/story/entry_selector.gd：同 bank、同章节、同触发种类，
  按目录顺序首个匹配；不带港口的城镇入口只匹配公共 <130、个人 <100 的港口。
- 触发来源照 core/flows/story/story_service.gd、story_hook_flow.gd、task_dispatch.gd、
  task_entry_flow.gd 与 core/app/port_flow.gd：建筑 0..11 进门，王宫谒见 21，
  海上日只跑个人 bank，战前个人→公共、战后公共→个人。
- 推进照 core/rules/story/exit_requests.gd：F0 节+1，F1 章+1、节归零并清旗标 0..31，
  公共 F1 章节都归零；F4 终止 VM，不提交延后的 F0/F1。

分析是静态的、保守的：只有能证明矛盾的分支才判为走不到；变量比较、人物与船队
状态一律当作可能成立，只作为条件列出。输出只含 ID、条件和标志号，不含原版文本。
"""

from __future__ import annotations

import argparse
import hashlib
import json
from collections import deque
from dataclasses import dataclass, field
from pathlib import Path
import re
import sys

VERSION = 1
# core/rules/story/entry_selector.gd：通配港口的原调用域，不是实体数量上限。
WILDCARD_PORT_LIMIT = {"public": 130, "personal": 100}
# core/app/port_flow.gd 与 city 地图：每港 12 个门 0..11；21 为王宫谒见（task_entry_flow.gd）。
TOWN_ACTIVITIES = [*range(12), 21]
# core/rules/story/task_rules.gd：候选类型 u8(V[row]) ≤ 4，模式 = 类型 + 1。
TASK_MODES = range(1, 6)
# exit_requests.gd / story_vars.gd：F1 只清前四字节（32 个）旗标。
CHAPTER_FLAG_COUNT = 32
TEXT_COMMANDS = {"c8", "c9", "d4", "fa"}
NEGATE = {
    "equal": "not_equal",
    "not_equal": "equal",
    "greater_or_equal": "less",
    "less_or_equal": "greater",
}
SYMBOL = {
    "equal": "==",
    "not_equal": "!=",
    "greater_or_equal": ">=",
    "less_or_equal": "<=",
    "less": "<",
    "greater": ">",
}
ARITHMETIC = {
    "add": lambda a, b: a + b,
    "subtract": lambda a, b: a - b,
    "multiply": lambda a, b: a * b,
    "divide": lambda a, b: a // b if b else 0xFFFF,
    "bit_or": lambda a, b: a | b,
    "bit_and": lambda a, b: a & b,
}
VALUE_LIMIT = 64  # 可能值集合的分析预算，不是游戏规则。
MIXED = "多来源"
PRESERVED = "入口前值"


# ---------------------------------------------------------------- 单入口数据流


@dataclass(frozen=True)
class State:
    """必然成立的事实：pre 为入口时旗标前提，known 为入口内已写旗标（None=值不定）。"""

    pre: frozenset = frozenset()
    known: tuple = ()
    values: tuple = ()
    sources: tuple = ()
    conds: frozenset = frozenset()

    def get(self, name: str) -> dict:
        return dict(getattr(self, name))

    def get_values(self) -> dict[str, frozenset]:
        return {k: frozenset(v) for k, v in self.values}


def _meet_maps(left: dict, right: dict, unknown) -> dict:
    result = {}
    for key in left.keys() | right.keys():
        a, b = left.get(key, unknown), right.get(key, unknown)
        result[key] = a if a == b and key in left and key in right else unknown
    return result


def _join_values(left: dict, right: dict) -> dict:
    """变量取值是“可能值集合”：合流取并集；任一侧未知（含沿用入口前值）即未知。"""
    result = {}
    for key in left.keys() & right.keys():
        union = left[key] | right[key]
        if len(union) <= VALUE_LIMIT:
            result[key] = union
    return result


def meet(a: State, b: State) -> State:
    return State(
        a.pre & b.pre,
        tuple(sorted(_meet_maps(a.get("known"), b.get("known"), None).items())),
        tuple(
            sorted(
                (k, tuple(sorted(v)))
                for k, v in _join_values(a.get_values(), b.get_values()).items()
            )
        ),
        tuple(sorted(_meet_maps(a.get("sources"), b.get("sources"), MIXED).items())),
        a.conds & b.conds,
    )


def _with(state: State, **changes) -> State:
    data = {
        "pre": state.pre,
        "known": state.get("known"),
        "values": state.get_values(),
        "sources": state.get("sources"),
        "conds": state.conds,
    }
    data.update(changes)
    return State(
        data["pre"],
        tuple(sorted(data["known"].items())),
        tuple(sorted((k, tuple(sorted(v))) for k, v in data["values"].items())),
        tuple(sorted(data["sources"].items())),
        data["conds"],
    )


def flag_number(name: str) -> int | None:
    match = re.fullmatch(r"flag_(\d+)", name)
    return int(match[1]) if match else None


def _view_fields(view: dict) -> str:
    return "+".join(part["field"] for part in view.get("parts", []))


def _reference_fields(expression: dict) -> str:
    names = []
    for case in expression.get("cases", []):
        for part in case.get("projection", {}).get("parts", []):
            if part["field"] not in names:
                names.append(part["field"])
    return "|".join(names)


def describe(expression: dict, state: State) -> str:
    kind = expression.get("kind")
    if kind == "literal":
        return str(expression["value"])
    if kind == "variable":
        name = expression["name"]
        source = state.get("sources").get(name, PRESERVED)
        return f"{name}[{source}]"
    if kind == "reference_value":
        variable = expression["variable"]
        return f"{variable}.{_reference_fields(expression)}"
    if kind == "state":
        return f"state.{expression['name']}"
    if kind == "flag":
        return expression["name"]
    return str(kind)


def _value_of(expression: dict, state: State) -> frozenset | None:
    if expression.get("kind") == "literal":
        return frozenset([expression["value"] & 0xFFFF])
    if expression.get("kind") == "variable":
        return state.get_values().get(expression["name"])
    return None


def _single(values: frozenset | None) -> int | None:
    return next(iter(values)) if values is not None and len(values) == 1 else None


def _compare(operator: str, a: int, b: int) -> bool:
    return {
        "equal": a == b,
        "not_equal": a != b,
        "greater_or_equal": a >= b,
        "less_or_equal": a <= b,
    }[operator]


def _source_of(expression: dict, state: State) -> str:
    kind = expression.get("kind")
    if kind == "literal":
        return f"={expression['value']}"
    if kind == "variable":
        return state.get("sources").get(expression["name"], expression["name"])
    if kind == "reference_value":
        return f"{expression['variable']}.{_reference_fields(expression)}"
    if kind == "state":
        return f"state.{expression['name']}"
    return str(kind)


def _write_var(state: State, name: str, value: frozenset | None, source: str) -> State:
    values, sources = state.get_values(), state.get("sources")
    if value is None or len(value) > VALUE_LIMIT:
        values.pop(name, None)
    else:
        values[name] = frozenset(v & 0xFFFF for v in value)
    sources[name] = source
    return _with(state, values=values, sources=sources)


def _native_writes(node: dict) -> list[tuple[str, str]]:
    command, args = node["command"], node.get("args", {})
    label = {
        "c9": "choice",
        "eb": "random",
        "ed": "seed",
        "ea": "money_div_10000",
        "ee": "free_cargo",
    }
    writes = []
    for key in ("destination", "target"):
        target = args.get(key)
        if isinstance(target, dict) and target.get("kind") == "variable":
            if command in ("d0", "dc"):
                entity = args.get("entity", {})
                owner = entity.get("kind", "?")
                if "_id" in entity:
                    owner = f"{owner}#{entity['_id']}"
                writes.append(
                    (target["name"], f"ref:{owner}.{_view_fields(args['view'])}")
                )
            else:
                writes.append((target["name"], label.get(command, command)))
    if command == "e3" and args.get("amount", {}).get("kind") == "variable":
        writes.append((args["amount"]["name"], "unloaded_amount"))
    return writes


def transfer(node: dict, state: State) -> State:
    """节点本身的效果（不含条件分支的边事实）。"""
    op = node["op"]
    if op in ("assign", "assign_text"):
        target = node["target"]
        if target["kind"] == "flag":
            number = flag_number(target["name"])
            known = state.get("known")
            bits = _value_of(node["value"], state)
            bits = None if bits is None else {v & 1 for v in bits}
            known[number] = next(iter(bits)) if bits and len(bits) == 1 else None
            return _with(state, known=known)
        if target["kind"] == "variable":
            value = _value_of(node["value"], state) if op == "assign" else None
            if value is not None:
                mask = 0xFF if node.get("value_width_bits", 16) == 8 else 0xFFFF
                value = frozenset(v & mask for v in value)
            return _write_var(
                state, target["name"], value, _source_of(node["value"], state)
            )
        return state
    if op == "arithmetic":
        target = node["target"]
        if target["kind"] != "variable":
            return state
        left = state.get_values().get(target["name"])
        right = _value_of(node["value"], state)
        value = None
        if left is not None and right is not None and len(left) * len(right) <= 4096:
            function = ARITHMETIC[node["operator"]]
            value = frozenset(function(a, b) & 0xFFFF for a in left for b in right)
        source = state.get("sources").get(target["name"], target["name"])
        if not source.endswith("*"):
            source += "*"
        return _write_var(state, target["name"], value, source)
    if op in ("capture_array_index", "select_array_element"):
        return _write_var(state, node["target"]["name"], None, f"array:{node['array']}")
    if op == "native":
        if node["command"] == "e9":
            flag = node["args"]["flag"]
            known = state.get("known")
            for index in range(flag & ~7, flag + 1):
                known[index] = None
            state = _with(state, known=known)
        for name, source in _native_writes(node):
            value = None
            if node["command"] == "eb":
                # story_native_flow.gd：EB 上界为零写零，否则取 0..上界-1。
                bound = node["args"].get("upper_bound", 0)
                value = frozenset(range(bound)) if bound else frozenset([0])
            state = _write_var(state, name, value, source)
        return state
    return state


def branch(node: dict, state: State, taken: bool) -> State | None:
    """条件边：返回带边事实的状态；能证明矛盾时返回 None。"""
    condition = node["condition"]
    left, right, operator = condition["left"], condition["right"], condition["operator"]
    if left.get("kind") == "flag" and right.get("kind") == "literal":
        number = flag_number(left["name"])
        wanted = right["value"] & 1
        if operator == "not_equal":
            wanted ^= 1
        if not taken:
            wanted ^= 1
        known = state.get("known")
        if number in known:
            current = known[number]
            if current is not None and current != wanted:
                return None
            if current is None:
                known[number] = wanted
                return _with(state, known=known)
            return state
        if (number, wanted ^ 1) in state.pre:
            return None
        return _with(state, pre=state.pre | {(number, wanted)})
    a, b = _value_of(left, state), _value_of(right, state)
    if a is not None and b is not None:
        if condition.get("left_width_bits") == 8:
            a = frozenset(v & 0xFF for v in a)
        if condition.get("right_width_bits") == 8:
            b = frozenset(v & 0xFF for v in b)
        possible = any(_compare(operator, x, y) == taken for x in a for y in b)
        if not possible:
            return None
        if len(a) == 1 and len(b) == 1:
            return state
    shown = operator if taken else NEGATE[operator]
    text = f"{describe(left, state)} {SYMBOL[shown]} {describe(right, state)}"
    return _with(state, conds=state.conds | {text})


@dataclass
class EntryFacts:
    states: dict
    edges: set
    nodes: dict = field(default_factory=dict)


def analyze_entry(nodes: dict, start: str, limit: int = 200000) -> EntryFacts:
    """入口内必然事实的不动点（交汇取交集）。"""
    states: dict[str, State] = {start: State()}
    edges: set[tuple[str, str]] = set()
    work = deque([start])
    steps = 0
    while work:
        steps += 1
        if steps > limit:
            raise ValueError(f"入口数据流不收敛：{start}")
        key = work.popleft()
        node = nodes[key]
        after = transfer(node, states[key])
        successors = node["successors"]
        outs = []
        if node["op"] == "if":
            for index, target in enumerate(successors):
                outs.append((target, branch(node, after, index == 0)))
        elif node["op"] == "end" or (
            node["op"] == "native" and node["command"] in ("f2", "f4")
        ):
            outs = []
        else:
            outs = [(target, after) for target in successors[:1]]
        for target, out in outs:
            if out is None:
                continue
            edges.add((key, target))
            merged = out if target not in states else meet(states[target], out)
            if target not in states or merged != states[target]:
                states[target] = merged
                work.append(target)
    return EntryFacts(states, edges, nodes)


def _exits(facts: EntryFacts) -> set[str]:
    result = set()
    for key in facts.states:
        node = facts.nodes[key]
        if node["op"] == "end" or (node["op"] == "native" and node["command"] == "f2"):
            result.add(key)
        elif node["op"] != "if" and not node["successors"]:
            if not (node["op"] == "native" and node["command"] == "f4"):
                result.add(key)
    return result


def _reach(facts: EntryFacts, sources: set[str], blocked: set[str]) -> set[str]:
    graph: dict[str, list[str]] = {}
    for a, b in facts.edges:
        graph.setdefault(a, []).append(b)
    seen = set(s for s in sources if s not in blocked)
    work = deque(seen)
    while work:
        key = work.popleft()
        for target in graph.get(key, []):
            if target not in seen and target not in blocked:
                seen.add(target)
                work.append(target)
    return seen


def _commits(facts: EntryFacts, start: str, key: str, blocked: set[str]) -> bool:
    if key not in _reach(facts, {start}, blocked - {key}):
        return False
    return bool(_reach(facts, {key}, blocked - {key}) & _exits(facts))


def _guard(state: State) -> dict:
    return {
        "flags": [{"flag": f, "value": v} for f, v in sorted(state.pre)],
        "conditions": sorted(state.conds),
    }


def summarize_entry(script: dict, entry: dict) -> dict:
    nodes = script["nodes"]
    facts = analyze_entry(nodes, entry["start"])
    visited = facts.states
    f1 = {k for k in visited if _command(nodes[k]) == "f1"}
    f4 = {k for k in visited if _command(nodes[k]) == "f4"}
    reads, writes, controls, actions = set(), [], [], []
    has_text = False
    battles, joins = [], []
    for key in sorted(visited):
        node = nodes[key]
        op = node["op"]
        if op == "if":
            left = node["condition"]["left"]
            if left.get("kind") == "flag":
                reads.add(flag_number(left["name"]))
            continue
        if op in ("jump", "end"):
            continue
        state = visited[key]
        actions.append({"node": key, "flags": sorted(state.pre)})
        if op in ("assign", "assign_text") and node["target"]["kind"] == "flag":
            value = _single(_value_of(node["value"], state))
            writes.append(
                {
                    "flag": flag_number(node["target"]["name"]),
                    "node": key,
                    "value": None if value is None else value & 1,
                    "via": "assign",
                    "requires": sorted(state.pre),
                }
            )
        command = _command(node)
        if command in TEXT_COMMANDS:
            has_text = True
        if command == "e9":
            flag = node["args"]["flag"]
            writes.append(
                {
                    "flag": flag,
                    "node": key,
                    "value": None,
                    "via": "e9",
                    "requires": sorted(state.pre),
                }
            )
            for index in range(flag & ~7, flag):
                writes.append(
                    {
                        "flag": index,
                        "node": key,
                        "value": 0,
                        "via": "e9_clear",
                        "requires": sorted(state.pre),
                    }
                )
        if command == "e8":
            battles.append(node["args"].get("scenario"))
        if command == "fb":
            joins.append(node["args"].get("person", {}).get("_id"))
        if command in ("f0", "f1", "f4"):
            blocked = f4 | (f1 if command == "f0" else set())
            row = {
                "node": key,
                "op": command,
                "commits": command == "f4"
                or _commits(facts, entry["start"], key, blocked),
                "guard": _guard(state),
            }
            if command == "f4":
                row["kind"] = node["args"].get("hero", {}).get("_id")
            controls.append(row)
    return {
        "actions": actions,
        "battles": sorted(set(battles)),
        "controls": controls,
        "has_text": has_text,
        "joins": sorted(set(j for j in joins if j is not None)),
        "node_count": len(visited),
        "reads": sorted(r for r in reads if r is not None),
        "var_writes": _var_writes(nodes, visited, _exits(facts)),
        "writes": writes,
    }


def _command(node: dict) -> str | None:
    return node.get("command") if node["op"] == "native" else None


def _var_writes(nodes: dict, visited: dict, exits: set[str]) -> list[dict]:
    """公共阶段用：入口出口处 v6/v30 的可能值（task_entry_flow.gd 读 u8(V6)、u8(V30)）。"""
    written = set()
    for key in visited:
        node = nodes[key]
        if (
            node["op"] in ("assign", "arithmetic")
            and node["target"]["kind"] == "variable"
        ):
            written.add(node["target"]["name"])
        elif node["op"] == "native":
            written.update(name for name, _ in _native_writes(node))
    rows = []
    for name in ("v6", "v30"):
        if name not in written:
            continue
        values: set[int] = set()
        complete = True
        for key in sorted(exits):
            found = visited[key].get_values().get(name)
            if found is None:
                # 该出口沿用入口前值或值不定；只取能确定的出口值，并标记不完整。
                complete = False
                continue
            values |= found
        rows.append(
            {
                "var": name,
                "values": sorted(values) if values else None,
                "complete": complete,
            }
        )
    return rows


# ---------------------------------------------------------------- 触发与首匹配


def trigger_of(entry: dict) -> dict:
    trigger = entry["trigger"]
    params = trigger.get("params", {})
    row = {"kind": trigger["kind"]}
    if "port" in params:
        row["port"] = params["port"]["_id"]
    if "activity" in params:
        row["activity"] = int(params["activity"].rsplit("_", 1)[1])
    if "voyage_day_low_byte" in params:
        row["voyage_day"] = params["voyage_day_low_byte"]
    if "opponent_context" in params:
        row["opponent"] = params["opponent_context"]
    return row


def _matches(trigger: dict, actual: dict, scope: str) -> bool:
    if trigger["kind"] != actual["kind"]:
        return False
    if trigger["kind"] == "town_context" and "port" not in trigger:
        if actual["port"] >= WILDCARD_PORT_LIMIT[scope]:
            return False
    return all(actual.get(k) == v for k, v in trigger.items() if k != "kind")


def _space(kind: str, triggers: list[dict], scope: str) -> list[dict]:
    """代表性触发空间：入口里出现过的值，再加一个未出现的值代表其余。"""

    def values(key: str, domain: range, extra: list[int]) -> list[int]:
        seen = sorted({t[key] for t in triggers if key in t})
        result = list(seen)
        for candidate in extra:
            if candidate not in seen:
                result.append(candidate)
        rest = next((v for v in domain if v not in seen and v not in extra), None)
        if rest is not None:
            result.append(rest)
        return result

    if kind == "town_context":
        ports = values("port", range(WILDCARD_PORT_LIMIT["public"]), [])
        high = next(
            (
                p
                for p in range(
                    WILDCARD_PORT_LIMIT["personal"], WILDCARD_PORT_LIMIT["public"]
                )
                if p not in ports
            ),
            None,
        )
        if high is not None and scope == "public":
            ports.append(high)
        return [
            {"kind": kind, "port": p, "activity": a}
            for p in ports
            for a in TOWN_ACTIVITIES
        ]
    if kind == "sea_day":
        return [
            {"kind": kind, "voyage_day": d}
            for d in values("voyage_day", range(256), [])
        ]
    return [{"kind": kind, "opponent": o} for o in values("opponent", range(256), [])]


def first_match(entries: list[dict], scope: str) -> dict[str, dict]:
    """同 bank、同章节的首匹配；返回每个入口能赢的触发数与遮蔽它的入口。"""
    result = {}
    by_kind: dict[str, list[dict]] = {}
    for entry in entries:
        by_kind.setdefault(entry["trigger"]["kind"], []).append(entry)
    for kind, group in by_kind.items():
        triggers = [trigger_of(e) for e in group]
        wins = {e["id"]: 0 for e in group}
        shadows: dict[str, set] = {e["id"]: set() for e in group}
        for actual in _space(kind, triggers, scope):
            winner = None
            for entry, trigger in zip(group, triggers):
                if _matches(trigger, actual, scope):
                    if winner is None:
                        winner = entry["id"]
                        wins[winner] += 1
                    else:
                        shadows[entry["id"]].add(winner)
        for entry in group:
            result[entry["id"]] = {
                "wins": wins[entry["id"]],
                "shadowed_by": sorted(shadows[entry["id"]]),
            }
    return result


# ---------------------------------------------------------------- 跨入口阶段


def _phase(entry: dict) -> tuple[int, int]:
    return (entry["chapter"], entry["section"])


def _next(phase: tuple[int, int], op: str, scope: str) -> tuple[int, int]:
    chapter, section = phase
    if op == "f0":
        return (chapter, (section + 1) & 0xFF)
    return (0, 0) if scope == "public" else ((chapter + 1) & 0xFF, 0)


def _window(
    writer: tuple[int, int], reader: tuple[int, int], flag: int, scope: str
) -> bool:
    """旗标写入能否保留到读取阶段。

    个人阶段只经 F0/F1 单调增长，换章必经 F1，F1 清旗标 0..31。公共阶段还会被商会接受、
    王宫直接改写（不清旗标），这里保守地视为一直保留。
    """
    if scope == "public":
        return True
    if writer > reader:
        return False
    return flag >= CHAPTER_FLAG_COUNT or writer[0] == reader[0]


# 研究合同里由原生流程（不在剧情脚本里）写的旗标。implemented=False 表示当前执行器没有接。
NATIVE_FLAG_WRITERS = {
    "public": {
        17: {
            "source": "酒馆请客与码头入口的王宫邀请检测（英文 MAIN 0x2BBBB，economy-facilities/"
            "dos-v1/upstream/game-details/buildings.md；中文 MAIN 2B048..2B071 与 2DB31..2DBB2）："
            "公共章字节为 0、flag16 或 17 为 1 且 flag18 为 0 时置 flag17，码头另要求港口与主角同国",
            "implemented": True,
            "executor": "core/flows/story/royal_invitation_flow.gd（PubTreatFlow 与 "
            "FacilityMenuFlow 码头入口经 StoryService 调用，#236）",
        }
    }
}
# task_entry_flow.gd palace()：同国且 flag17 为 1 才把公共阶段设为 u8(V30)。
PALACE_FLAG = 17


class ScriptAudit:
    def __init__(
        self,
        script: dict,
        hero_id: int,
        ending: dict | None = None,
        contract: bool = False,
    ):
        """contract=True 时额外计入执行器未接的原生旗标写入（研究合同口径）。"""
        self.script = script
        self.contract = contract
        self.hero_id = hero_id
        self.scope = "public" if hero_id < 0 else "personal"
        self.entries = script["entries"]
        self.facts = {e["id"]: summarize_entry(script, e) for e in self.entries}
        self.phases: dict[tuple[int, int], list[dict]] = {}
        for entry in self.entries:
            self.phases.setdefault(_phase(entry), []).append(entry)
        self.selection = {}
        for group in self.phases.values():
            self.selection.update(first_match(group, self.scope))
        self.ending = ending
        self.reach: dict[tuple[int, int], list[str]] = {}
        self.unknown_sets: list[tuple] = []
        self.edges: dict[tuple, list[dict]] = {}
        self._solve()

    def selectable(self, entry: dict) -> bool:
        return self.selection[entry["id"]]["wins"] > 0

    def _writers(self) -> dict[int, list[tuple]]:
        rows: dict[int, list[tuple]] = {}
        for phase in self.reach:
            for entry in self.phases.get(phase, []):
                if not self.selectable(entry):
                    continue
                for write in self.facts[entry["id"]]["writes"]:
                    if write["value"] != 0:
                        rows.setdefault(write["flag"], []).append(
                            (phase, entry["id"], write["node"])
                        )
        for flag, native in NATIVE_FLAG_WRITERS.get(self.scope, {}).items():
            if native["implemented"] or self.contract:
                rows.setdefault(flag, []).append(((0, 0), "native", native["source"]))
        return rows

    def satisfiable(self, phase: tuple, requires: list, writers: dict) -> list[int]:
        """返回不能满足的“旗标=1”前提；值 0 视为可满足（初值与 F1 清零）。"""
        missing = []
        for flag, value in requires:
            if value != 1:
                continue
            if not any(
                _window(w[0], phase, flag, self.scope) for w in writers.get(flag, [])
            ):
                missing.append(flag)
        return missing

    def _set_values(self, row: dict) -> list[tuple[int, str]]:
        """入口出口处 v6/v30 的可能值；静态定不下来时取全部声明的 c.0 阶段（保守上界）。"""
        if row["values"] is not None and row["complete"]:
            return [(v, str(v)) for v in row["values"]]
        if (row["var"], row["values"]) not in self.unknown_sets:
            self.unknown_sets.append((row["var"], row["values"]))
        declared = sorted({c for c, s in self.phases if s == 0 and c > 0})
        return [(v, f"{v}?") for v in sorted(set(row["values"] or []) | set(declared))]

    def _seed_phases(self) -> dict[tuple, list[str]]:
        seeds = {(0, 0): ["initial"]}
        if self.scope == "public":
            for mode in TASK_MODES:
                seeds.setdefault((0, mode), []).append("task_accept")
        return seeds

    def _solve(self) -> None:
        self.reach = self._seed_phases()
        changed = True
        while changed:
            changed = False
            writers = self._writers()
            for phase in sorted(self.reach):
                for entry in self.phases.get(phase, []):
                    if not self.selectable(entry):
                        continue
                    facts = self.facts[entry["id"]]
                    targets = []
                    for control in facts["controls"]:
                        if control["op"] == "f4" or not control["commits"]:
                            continue
                        requires = [
                            (f["flag"], f["value"]) for f in control["guard"]["flags"]
                        ]
                        if self.satisfiable(phase, requires, writers):
                            continue
                        targets.append(
                            (_next(phase, control["op"], self.scope), control)
                        )
                    if self.scope == "public":
                        for row in facts["var_writes"]:
                            accept = phase[0] == 0 and phase[1] in TASK_MODES
                            if row["var"] == "v6" and not accept:
                                continue
                            via = "task_accept" if row["var"] == "v6" else "palace"
                            if via == "palace" and self.satisfiable(
                                phase, [(PALACE_FLAG, 1)], writers
                            ):
                                continue
                            for value, label in self._set_values(row):
                                cause = {"node": f"{via}:{row['var']}={label}"}
                                targets.append(((value & 0xFF, 0), cause))
                    for target, cause in targets:
                        edge = self.edges.setdefault((phase, target), [])
                        label = {"entry": entry["id"], "node": cause["node"]}
                        if label not in edge:
                            edge.append(label)
                        if target not in self.reach:
                            self.reach[target] = []
                            changed = True
                        reason = f"{entry['id']}@{cause['node']}"
                        if reason not in self.reach[target]:
                            self.reach[target].append(reason)

    def blocked_into(self, phase: tuple) -> list[dict]:
        """能指向该阶段、但当前不可行的推进（用于说明不可达原因）。"""
        writers = self._writers()
        rows = []
        for entry in self.entries:
            source = _phase(entry)
            facts = self.facts[entry["id"]]
            for control in facts["controls"]:
                if control["op"] == "f4" or not control["commits"]:
                    continue
                if _next(source, control["op"], self.scope) != phase:
                    continue
                requires = [(f["flag"], f["value"]) for f in control["guard"]["flags"]]
                rows.append(
                    {
                        "entry": entry["id"],
                        "node": control["node"],
                        "from": list(source),
                        "missing": self.satisfiable(source, requires, writers),
                    }
                )
            if self.scope == "public":
                for row in facts["var_writes"]:
                    if row["var"] != "v30":
                        continue
                    values = {v & 0xFF for v, _ in self._set_values(row)}
                    if phase[1] == 0 and phase[0] in values:
                        rows.append(
                            {
                                "entry": entry["id"],
                                "node": "palace:v30",
                                "from": list(source),
                                "missing": self.satisfiable(
                                    source, [(PALACE_FLAG, 1)], writers
                                ),
                            }
                        )
        return rows

    # ------------------------------------------------------------ 主线

    def _reachable_from(self, start: tuple, removed: tuple | None = None) -> set:
        seen = {start} if start != removed else set()
        work = deque(seen)
        while work:
            phase = work.popleft()
            for a, b in self.edges:
                if a == phase and b not in seen and b != removed:
                    seen.add(b)
                    work.append(b)
        return seen

    def route(self) -> dict:
        if self.scope == "public" or self.ending is None:
            return {}
        end = tuple(self.ending["phase"])
        start = (0, 0)
        forward = self._reachable_from(start)
        if end not in forward:
            return {"ending_reachable": False, "mandatory_phases": [], "chain": []}
        toward = {p for p in forward if end in self._reachable_from(p)}
        mandatory = sorted(
            p
            for p in toward
            if p in (start, end) or end not in self._reachable_from(start, p)
        )
        roles: dict[str, dict] = {}
        writers = self._writers()

        def mark(entry_id: str, role: str, reason: str) -> None:
            current = roles.get(entry_id)
            rank = {"main": 3, "pending": 2, "branch": 1}
            if current is None or rank[role] > rank[current["role"]]:
                roles[entry_id] = {"role": role, "reason": reason}

        prerequisites: list[tuple] = []
        for phase in sorted(toward):
            targets = [b for (a, b) in self.edges if a == phase and b in toward]
            advancers = []
            for target in targets:
                for label in self.edges[(phase, target)]:
                    if label["entry"] not in advancers:
                        advancers.append(label["entry"])
            on_main = phase in mandatory
            goes = {
                e: sorted(
                    b
                    for b in targets
                    if any(x["entry"] == e for x in self.edges[(phase, b)])
                )
                for e in advancers
            }
            split = len(targets) > 1
            for entry_id in advancers:
                where = "、".join(f"{c}.{s}" for c, s in goes[entry_id])
                if not on_main:
                    mark(
                        entry_id,
                        "branch",
                        f"所在阶段不在每条到结局的路径上（推进到 {where}）",
                    )
                elif len(advancers) == 1:
                    mark(entry_id, "main", "本阶段唯一能推进的入口")
                elif split:
                    ways = "、".join(f"{c}.{s}" for c, s in sorted(targets))
                    mark(
                        entry_id,
                        "pending",
                        f"本阶段分路推进到 {ways}，本入口推进到 {where}，走哪路取决于玩家",
                    )
                else:
                    mark(
                        entry_id,
                        "pending",
                        f"本阶段有 {len(advancers)} 个入口都能推进，先触发哪个取决于玩家",
                    )
                for control in self.facts[entry_id]["controls"]:
                    if control["op"] in ("f0", "f1") and control["commits"]:
                        prerequisites.append((phase, entry_id, control))
        ending_entry = self.ending.get("entry")
        if ending_entry:
            mark(ending_entry, "main", "包含本主角的 F4 结局节点")
            for control in self.facts[ending_entry]["controls"]:
                if control["op"] == "f4":
                    prerequisites.append((end, ending_entry, control))
        seen = set()
        while prerequisites:
            phase, entry_id, control = prerequisites.pop()
            key = (entry_id, control["node"])
            if key in seen:
                continue
            seen.add(key)
            for flag in control["guard"]["flags"]:
                if flag["value"] != 1:
                    continue
                sources = sorted(
                    {
                        w[1]
                        for w in writers.get(flag["flag"], [])
                        if _window(w[0], phase, flag["flag"], self.scope)
                        and w[1] not in (entry_id, "native")
                    }
                )
                own = any(
                    w[1] == entry_id and _window(w[0], phase, flag["flag"], self.scope)
                    for w in writers.get(flag["flag"], [])
                )
                parent = roles.get(entry_id, {}).get("role")
                if parent not in ("main", "pending"):
                    continue
                if len(sources) == 1 and not own:
                    role = "main" if parent == "main" else "pending"
                    mark(
                        sources[0],
                        role,
                        f"唯一写 flag_{flag['flag']}=1 的入口，{entry_id} 推进前需要",
                    )
                    for write in self.facts[sources[0]]["writes"]:
                        if write["flag"] == flag["flag"] and write["value"] != 0:
                            wphase = _phase(self._entry(sources[0]))
                            prerequisites.append(
                                (
                                    wphase,
                                    sources[0],
                                    {
                                        "node": write["node"],
                                        "guard": {
                                            "flags": [
                                                {"flag": f, "value": v}
                                                for f, v in write["requires"]
                                            ]
                                        },
                                    },
                                )
                            )
                else:
                    for source in sources:
                        mark(
                            source,
                            "pending",
                            f"写 flag_{flag['flag']}=1 的入口有 {len(sources)} 个"
                            + ("（推进入口自身也能写）" if own else "")
                            + f"，{entry_id} 推进前需要其一",
                        )
        chain = sorted(
            (e for e in roles if roles[e]["role"] in ("main", "pending")),
            key=lambda e: (_phase(self._entry(e)), self.entries.index(self._entry(e))),
        )
        return {
            "ending_reachable": True,
            "mandatory_phases": [list(p) for p in mandatory],
            "route_phases": [list(p) for p in sorted(toward)],
            "roles": roles,
            "chain": chain,
        }

    def _entry(self, entry_id: str) -> dict:
        return next(e for e in self.entries if e["id"] == entry_id)

    def inert(self, entry: dict) -> list[int] | None:
        """可触发但所有动作都需要无法写成 1 的旗标时，返回这些旗标。"""
        writers = self._writers()
        phase = _phase(entry)
        actions = self.facts[entry["id"]]["actions"]
        if not actions:
            return []
        blocked = set()
        for action in actions:
            missing = self.satisfiable(phase, action["flags"], writers)
            if not missing:
                return None
            blocked.update(missing)
        return sorted(blocked)


# ---------------------------------------------------------------- 报告


def _sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load(data: Path) -> tuple[dict, list[tuple[dict, dict, str]]]:
    index_path = data / "events" / "index.json"
    if not index_path.is_file():
        raise FileNotFoundError(f"缺少剧情索引：{index_path}")
    index = json.loads(index_path.read_text(encoding="utf-8"))
    scripts = []
    for item in index["scripts"]:
        path = data / item["path"]
        scripts.append(
            (item, json.loads(path.read_text(encoding="utf-8")), item["path"])
        )
    return index, scripts


def find_endings(scripts: list) -> dict[int, dict]:
    endings = {}
    for item, script, _ in scripts:
        for entry in script["entries"]:
            facts = summarize_entry(script, entry)
            for control in facts["controls"]:
                if control["op"] == "f4":
                    endings[item["hero_id"]] = {
                        "entry": entry["id"],
                        "node": control["node"],
                        "phase": [entry["chapter"], entry["section"]],
                        "kind": control.get("kind"),
                    }
    return endings


def _reason(audit: ScriptAudit, entry: dict, contract: ScriptAudit) -> dict | None:
    phase = _phase(entry)
    selection = audit.selection[entry["id"]]
    if selection["wins"] == 0:
        return {
            "code": "shadowed",
            "detail": "同阶段先序入口在全部可产生的触发上先匹配（首匹配不重试）",
            "by": selection["shadowed_by"],
        }
    if phase in audit.reach:
        return None
    blocked = audit.blocked_into(phase)
    if phase in contract.reach:
        flags = sorted(
            f
            for f, n in NATIVE_FLAG_WRITERS.get(audit.scope, {}).items()
            if not n["implemented"]
        )
        return {
            "code": "executor_gap",
            "detail": f"执行器口径下阶段 {phase[0]}.{phase[1]} 不可达；计入研究合同中由原生流程置位的 "
            + "、".join(f"flag_{f}" for f in flags)
            + " 后可达（执行器未接该原生写入）",
            "by": sorted({row["entry"] for row in blocked}),
            "flags": flags,
        }
    if blocked:
        parts = []
        for row in blocked:
            source = f"{row['from'][0]}.{row['from'][1]}"
            if tuple(row["from"]) not in audit.reach:
                parts.append(f"{short(row['entry'])}（所在阶段 {source} 不可达）")
            else:
                flags = "、".join(f"flag_{f}=1" for f in row["missing"])
                parts.append(f"{short(row['entry'])}（需要 {flags}，窗口内无写入）")
        return {
            "code": "phase_unreachable",
            "detail": f"阶段 {phase[0]}.{phase[1]} 的推进来源都不可行："
            + "；".join(parts),
            "by": sorted({row["entry"] for row in blocked}),
        }
    return {
        "code": "phase_unreachable",
        "detail": f"没有任何入口能推进到阶段 {phase[0]}.{phase[1]}",
        "by": [],
    }


def _dependencies(audit: ScriptAudit) -> list[dict]:
    """旗标依赖：同一保留窗口（个人 0..31 为同章，32 起与公共为全程）内谁写、谁读。"""
    groups: dict[tuple, dict] = {}
    for entry in audit.entries:
        if _phase(entry) not in audit.reach or not audit.selectable(entry):
            continue
        facts = audit.facts[entry["id"]]
        chapter = entry["chapter"]

        def key(flag: int) -> tuple:
            local = audit.scope == "personal" and flag < CHAPTER_FLAG_COUNT
            return (chapter if local else -1, flag)

        for write in facts["writes"]:
            if write["value"] != 0:
                row = groups.setdefault(
                    key(write["flag"]), {"writers": set(), "readers": set()}
                )
                row["writers"].add(entry["id"])
        for flag in facts["reads"]:
            row = groups.setdefault(key(flag), {"writers": set(), "readers": set()})
            row["readers"].add(entry["id"])
    result = []
    for (chapter, flag), row in sorted(groups.items()):
        item = {
            "flag": flag,
            "readers": sorted(row["readers"]),
            "writers": sorted(row["writers"]),
        }
        if chapter >= 0:
            item["chapter"] = chapter
        for flag_id, native in NATIVE_FLAG_WRITERS.get(audit.scope, {}).items():
            if flag_id == flag:
                item["native_writer"] = {"implemented": native["implemented"]}
        result.append(item)
    return result


def build_report(data: Path) -> dict:
    index, scripts = load(data)
    endings = find_endings(scripts)
    entries, routes, counts = [], {}, {"entries": 0, "reachable": 0, "unreachable": 0}
    phase_rows, dependencies = {}, {}
    for item, script, relative in scripts:
        hero = item["hero_id"]
        audit = ScriptAudit(script, hero, endings.get(hero))
        contract = ScriptAudit(script, hero, endings.get(hero), contract=True)
        route = audit.route()
        roles = route.get("roles", {})
        for entry in script["entries"]:
            facts = audit.facts[entry["id"]]
            reason = _reason(audit, entry, contract)
            row = {
                "id": entry["id"],
                "script": item["id"],
                "hero_id": hero,
                "scope": entry["scope"],
                "chapter": entry["chapter"],
                "section": entry["section"],
                "trigger": trigger_of(entry),
                "reachable": reason is None,
                "structural": not facts["has_text"],
                "flags_read": facts["reads"],
                "flags_written": sorted(
                    {
                        (w["flag"], "?" if w["value"] is None else w["value"])
                        for w in facts["writes"]
                    },
                    key=lambda x: (x[0], str(x[1])),
                ),
                "advances": [
                    {
                        "op": c["op"],
                        "node": c["node"],
                        "commits": c["commits"],
                        "requires": c["guard"]["flags"],
                        "conditions": c["guard"]["conditions"],
                        **({"kind": c["kind"]} if "kind" in c else {}),
                    }
                    for c in facts["controls"]
                ],
                "battles": facts["battles"],
                "joins": facts["joins"],
            }
            row["flags_written"] = [
                {"flag": f, "value": v} for f, v in row["flags_written"]
            ]
            if reason:
                row["unreachable"] = reason
            else:
                blocked = audit.inert(entry)
                if blocked:
                    row["inert_flags"] = blocked
            if hero >= 0:
                row["role"] = (
                    roles.get(entry["id"], {}).get("role", "optional")
                    if reason is None
                    else "unreachable"
                )
                if entry["id"] in roles:
                    row["role_reason"] = roles[entry["id"]]["reason"]
            else:
                row["role"] = "public_task" if reason is None else "unreachable"
            counts["entries"] += 1
            counts["reachable" if reason is None else "unreachable"] += 1
            entries.append(row)
        dependencies[item["id"]] = _dependencies(audit)
        phase_rows[item["id"]] = {
            "reachable": [
                {"phase": list(p), "via": sorted(v)}
                for p, v in sorted(audit.reach.items())
            ],
            "declared": [list(p) for p in sorted(audit.phases)],
            "transitions": [
                {"from": list(a), "to": list(b), "via": labels}
                for (a, b), labels in sorted(audit.edges.items())
            ],
        }
        if hero >= 0:
            routes[str(hero)] = {
                "script": item["id"],
                "ending": endings.get(hero),
                **{k: v for k, v in route.items() if k != "roles"},
            }
    role_counts: dict[str, int] = {}
    for row in entries:
        role_counts[row["role"]] = role_counts.get(row["role"], 0) + 1
    counts["roles"] = dict(sorted(role_counts.items()))
    counts["index_entries"] = index["counts"]["entries"]
    inputs = {"events/index.json": _sha(data / "events" / "index.json")}
    for _, _, relative in scripts:
        inputs[relative] = _sha(data / relative)
    return {
        "counts": counts,
        "dependencies": dependencies,
        "entries": entries,
        "format": "story-reachability",
        "format_version": VERSION,
        "generator": "tools/story/reachability.py",
        "inputs": inputs,
        "phases": phase_rows,
        "routes": routes,
    }


def dump(report: dict) -> str:
    return json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


# ---------------------------------------------------------------- 文档


HEROES = {0: "若昂", 1: "卡特琳娜", 2: "奥托", 3: "恩斯特", 4: "皮耶特", 5: "阿兰"}
ROLE_NAMES = {
    "main": "主线",
    "pending": "待定",
    "branch": "分支",
    "optional": "可选",
    "public_task": "公共任务",
    "unreachable": "不可达",
}
ACTIVITY_NAMES = {
    0: "交易所",
    1: "酒馆",
    2: "造船厂",
    3: "港口",
    4: "旅馆",
    5: "王宫",
    6: "商会",
    7: "建筑 7",
    8: "银行",
    9: "道具店",
    10: "教会",
    11: "占卜",
    21: "王宫谒见",
}


def read_tiers(path: Path) -> dict[str, tuple[str, str]]:
    """从分级清单第 4 节取“级”和项目自写的概要（不是原版文本）。"""
    if not path.is_file():
        return {}
    text = path.read_text(encoding="utf-8").split("## 4. 全部事件", 1)[-1]
    text = text.split("## 5.", 1)[0]
    rows = {}
    for line in text.splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) >= 7 and re.fullmatch(r"SNR\d:[0-9A-F]{8}", cells[0]):
            rows[cells[0]] = (cells[5], cells[6])
    return rows


def short(entry_id: str) -> str:
    match = re.fullmatch(r"dos-zh:(SNR\d)\.DAT:event:([0-9A-F]{8})", entry_id)
    return f"{match[1]}:{match[2]}" if match else entry_id


def trigger_text(trigger: dict) -> str:
    kind = trigger["kind"]
    if kind == "town_context":
        port = f"港口 {trigger['port']}" if "port" in trigger else "任意港口"
        if "activity" in trigger:
            return (
                f"{port}·{ACTIVITY_NAMES.get(trigger['activity'], trigger['activity'])}"
            )
        return f"{port}·任意设施"
    if kind == "sea_day":
        day = trigger.get("voyage_day")
        return "海上（任意日）" if day is None else f"海上（航行日 {day}）"
    side = "海战前" if kind == "battle_before" else "海战后"
    return side + (
        f"（对手提督 {trigger['opponent']}）" if "opponent" in trigger else ""
    )


def _requires_text(advance: dict) -> str:
    parts = [f"flag_{r['flag']}={r['value']}" for r in advance["requires"]]
    parts.extend(advance["conditions"])
    return "；".join(parts) if parts else "无"


def _cell(text: str) -> str:
    return text.replace("|", "\\|")


def render_markdown(report: dict, tiers: dict) -> str:
    by_id = {row["id"]: row for row in report["entries"]}
    counts = report["counts"]
    lines = [
        "# 剧情可达性审计（M6-A T1）",
        "",
        "对应 Issue #230。本文由 `python -m tools.story.reachability` 从编译后的剧情数据生成，"
        "机读结果在 [tests/oracles/story/reachability.json](../../tests/oracles/story/reachability.json)，"
        "请勿手改。“概要”和“级”取自 [剧情事件分级清单](presentation-tiers.md)，是项目自写的概括。",
        "",
        "## 1. 方法",
        "",
        "审计口径以执行器为准，逐条读代码确认：",
        "",
        "- **入口选择**（`core/rules/story/entry_selector.gd`）：同一 bank、当前章节、同一触发种类内按目录顺序首个匹配，"
        "正文失败不重试；不带港口的城镇入口只匹配公共 <130、个人 <100 的港口；个人 bank 在章 255 或 `enabled_option_6` 关闭时停用。",
        "- **触发来源**：进建筑 0..11（`core/app/port_flow.gd` → `StoryService.run_building_hooks`，公共先、个人后，公共 V63 非零拦截个人）；"
        "商会接受与报告（`task_entry_flow.gd`、`task_dispatch.gd`，公共 selector 6）；王宫谒见（公共 selector 5，个人→公共 selector 21）；"
        "海上日（`run_periodic_hooks`，只跑个人 bank，参数为 `days_at_sea` 低字节）；战前个人→公共、战后公共→个人（参数为对手提督号）。"
        "城镇地图 101 张均有 0..11 全部 12 个门，所以每个港口都能产生 0..11 与 21 的设施触发。",
        "- **推进**（`core/rules/story/exit_requests.gd`、`story_native_flow.gd`）：F0 节 +1，F1 章 +1、节归零并清旗标 0..31；"
        "公共 F1 章节都归零；F4 终止 VM，不提交延后的 F0/F1；事件被取消或诊断失败时也不提交。"
        "公共阶段另由商会接受（`phase = mode << 8`，模式 1..5，再取 `u8(V6)`）和王宫（`u8(V30)`）直接设定。",
        "- **入口内分析**：从入口起点做必然事实的数据流（合流取交集）。旗标条件记为入口前提，入口内已写的旗标和已知字面量变量用于裁掉"
        "能证明矛盾的分支；其余变量比较、人物与船队状态一律当作可能成立，作为条件列出。",
        "- **跨入口**：从初始阶段 0.0（公共另加任务模式 0.1..0.5）出发求不动点。一次推进要求的“旗标=1”前提，必须有可达入口在"
        "不晚于该阶段、且未被 F1 清掉的窗口内写过该旗标（0..31 只在同章有效，32 起跨章保留）；值为 0 的前提视为可满足。",
        "- **遮蔽**：在“入口出现过的港口、日期、对手值＋一个代表其余值”的触发空间上逐一模拟首匹配，一次都赢不到的入口为被遮蔽。",
        "",
        "### 1.1 主线判定依据",
        "",
        "- 阶段图的结点是（章, 节），边是可行的 F0/F1。**主线阶段**是从 0.0 到该主角 F4 结局所在阶段的每条路径都经过的阶段（支配点）。",
        "- 主线阶段里**唯一**能推进到下一主线阶段的入口记为“主线”；有多个入口都能推进时，先触发哪个取决于玩家走到哪里，"
        "静态分析分不清，记为“待定”。包含 F4 的入口记为“主线”。",
        "- 主线入口推进前需要某旗标为 1 时，若窗口内只有一个其他入口能写它，该入口也记为“主线”（前置）；有多个写入者，"
        "或推进入口自己也能写，记为“待定”。",
        "- 位于能到结局、但不是每条路径都经过的阶段里的推进入口记为“分支”；其余可达入口记为“可选”。公共剧本（SNR0）不分主线，记为“公共任务”。",
        "- 局限：变量比较（金钱、名声、日期、船队、同伴等）不求解；旗标写入只看静态可达，不证明同一次游戏历史中先后可行。"
        "所以“可达”是上界，“不可达”只在能证明时给出。没有文本的 C 级结构入口与普通入口同等计入推进，不算不可达。",
        "",
        "## 2. 统计",
        "",
        "| 剧本 | 入口 | 可达 | 不可达 | 主线 | 待定 | 分支 | 可选 | 结构入口 |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    scripts = []
    for row in report["entries"]:
        if row["script"] not in scripts:
            scripts.append(row["script"])
    for script in scripts:
        rows = [r for r in report["entries"] if r["script"] == script]
        hero = rows[0]["hero_id"]
        name = "公共" if hero < 0 else HEROES.get(hero, str(hero))

        def n(role: str, items: list = rows) -> int:
            return sum(1 for r in items if r["role"] == role)

        lines.append(
            f"| {name}（{script}） | {len(rows)} | {sum(r['reachable'] for r in rows)} | "
            f"{n('unreachable')} | {n('main')} | {n('pending')} | {n('branch')} | "
            f"{n('optional')} | {sum(r['structural'] for r in rows)} |"
        )
    lines.append(
        f"| 合计 | {counts['entries']} | {counts['reachable']} | {counts['unreachable']} | "
        f"{counts['roles'].get('main', 0)} | {counts['roles'].get('pending', 0)} | "
        f"{counts['roles'].get('branch', 0)} | {counts['roles'].get('optional', 0)} | "
        f"{sum(r['structural'] for r in report['entries'])} |"
    )
    lines += [
        "",
        f"入口总数 {counts['entries']}，与 `events/index.json` 的 `counts.entries`（{counts['index_entries']}）一致。"
        "公共剧本的 42 个入口计入“公共任务”或“不可达”。",
        "",
        "## 3. 各主角主线链",
        "",
        "“推进”列是该入口里能提交的推进指令和到达它所需的条件；条件中 `vN[来源]` 的来源是入口内对该槽的最后写入，"
        "`入口前值` 表示沿用之前事件留下的值，带 `*` 表示经过算术。",
    ]
    for hero_key, route in sorted(report["routes"].items(), key=lambda x: int(x[0])):
        hero = int(hero_key)
        ending = route.get("ending") or {}
        chain = route.get("chain", [])
        main = sum(1 for e in chain if by_id[e]["role"] == "main")
        lines += [
            "",
            f"### 3.{hero + 1} {HEROES.get(hero, hero)}（{route['script']}）",
            "",
            f"结局：{short(ending.get('entry', ''))} 的 F4（kind {ending.get('kind')}），阶段 "
            f"{'.'.join(map(str, ending.get('phase', [])))}。"
            f"主线阶段 {len(route.get('mandatory_phases', []))} 个；主线链 {len(chain)} 个入口，"
            f"其中主线 {main}、待定 {len(chain) - main}。",
            "",
            "| 阶段 | 入口 | 级 | 判定 | 触发 | 推进 | 依据 | 概要 |",
            "|---|---|---|---|---|---|---|---|",
        ]
        for entry_id in chain:
            row = by_id[entry_id]
            tier, summary = tiers.get(short(entry_id), ("", ""))
            advances = [
                f"{a['op'].upper()}：{_requires_text(a)}"
                for a in row["advances"]
                if a["commits"]
            ]
            lines.append(
                f"| {row['chapter']}.{row['section']} | {short(entry_id)} | {tier} | "
                f"{ROLE_NAMES[row['role']]} | {trigger_text(row['trigger'])} | "
                f"{_cell('<br>'.join(advances) or '—')} | {_cell(row.get('role_reason', ''))} | "
                f"{_cell(summary)} |"
            )
    lines += ["", "## 4. 不可达清单", ""]
    unreachable = [r for r in report["entries"] if not r["reachable"]]
    if not unreachable:
        lines.append("没有能证明不可达的入口。")
    else:
        lines += [
            "| 入口 | 阶段 | 触发 | 原因 | 相关入口 | 概要 |",
            "|---|---|---|---|---|---|",
        ]
        for row in unreachable:
            reason = row["unreachable"]
            tier, summary = tiers.get(short(row["id"]), ("", ""))
            lines.append(
                f"| {short(row['id'])} | {row['chapter']}.{row['section']} | "
                f"{trigger_text(row['trigger'])} | {_cell(reason['detail'])} | "
                f"{', '.join(short(x) for x in reason['by']) or '—'} | {_cell(summary)} |"
            )
    inert = [r for r in report["entries"] if r.get("inert_flags")]
    lines += [
        "",
        "## 5. 可触发但无效果的入口",
        "",
        "这些入口能被选中，但入口内全部动作都需要某个旗标为 1，而窗口内没有可达入口能写它。"
        "按首匹配规则它们仍会占住触发（挡住后面的入口），所以不计入不可达。",
        "",
    ]
    if not inert:
        lines.append("无。")
    else:
        lines += ["| 入口 | 阶段 | 触发 | 缺少的旗标 |", "|---|---|---|---|"]
        for row in inert:
            lines.append(
                f"| {short(row['id'])} | {row['chapter']}.{row['section']} | "
                f"{trigger_text(row['trigger'])} | "
                f"{', '.join(f'flag_{f}' for f in row['inert_flags'])} |"
            )
    lines += [
        "",
        "## 6. 声明阶段与可达阶段",
        "",
        "“可达但无入口”指推进能到、但剧本没有任何入口的阶段：到了这里该主角的个人剧情不再触发任何事件，"
        "相当于剧情停摆，T2 路线推进器应避开这些推进分支。",
        "",
        "| 剧本 | 声明阶段数 | 可达阶段数 | 不可达阶段 | 可达但无入口 |",
        "|---|---:|---:|---|---|",
    ]
    for script, phases in report["phases"].items():
        reach = {tuple(p["phase"]) for p in phases["reachable"]}
        declared = [tuple(p) for p in phases["declared"]]
        missing = [f"{c}.{s}" for c, s in declared if (c, s) not in reach]
        extra = []
        for row in phases["reachable"]:
            if tuple(row["phase"]) in set(declared):
                continue
            sources = sorted({short(v.split("@", 1)[0]) for v in row["via"]})
            extra.append(
                f"{row['phase'][0]}.{row['phase'][1]}（来自 {', '.join(sources)}）"
            )
        lines.append(
            f"| {script} | {len(declared)} | {sum(1 for p in declared if p in reach)} | "
            f"{', '.join(missing) or '—'} | {'；'.join(extra) or '—'} |"
        )
    lines += [
        "",
        "上表三处“可达但无入口”（若昂 6.0、卡特琳娜 8.0、奥托 6.0）都不是剧情链断裂，也不在结局之后，"
        "而是原版刻意设计的坏结局死路：剧本在推进前亲口宣告玩家已看不到结局。"
        "若昂在决战前确认攻击卡特琳娜或艾泽格（SNR1:000037B4），卡特琳娜确认攻击约翰或艾泽格"
        "（SNR2:00002C4D），奥托在约定决战日后满 30 天仍未交锋（SNR3:00001E26）。"
        "T2 路线推进器（#231）核对过这三处台词并避开了它们。",
        "",
        "## 7. 与执行器、研究合同的核对",
        "",
        "本节随工具输出生成；结论逐条读代码与研究导出确认。",
        "",
    ]
    lines += NOTES
    return "\n".join(lines) + "\n"


NOTES = [
    "- **公共王宫任务与原生 flag_17**：SNR0 的 6.0..12.2 共 24 个入口只能经王宫谒见进入，"
    "`task_entry_flow.gd` 的 `palace()` 和各章 6.0..12.0 的推进都要求公共 `flag_17`=1。"
    "全部剧本都只把 flag_17 清零，从不置 1；研究资料（economy-facilities `buildings.md`，英文 MAIN 0x2BBBB；"
    "中文 MAIN 2B048..2B071、2DB31..2DBB2）说明它由酒馆“请客”与码头入口的王宫邀请检测原生置位。"
    "#236 已在 `royal_invitation_flow.gd` 接入这两处写入，审计把它计为已实现的原生写入，"
    "这 24 个入口在执行器口径下可达。",
    "- 入口选择、通配港口域、公共先于个人与 V63 拦截、战前个人→公共与战后公共→个人、海上日只跑个人 bank、"
    "F0/F1 延后提交与 F1 只清 32 个旗标，执行器与研究合同 `dos-v1/families/dispatch/contracts.json`"
    "（shared/personal_first_match、town_context、sea_day、battle_before/after、progression）一致。",
    "- 研究导出 `dispatch/entries.json` 按语法字节对统计：每个入口至少赢 1 对、117 个部分遮蔽、"
    "`runtime_feasibility` 全为 `not_solved`。本审计在执行器实际产生的触发空间上重算，同样没有完全被遮蔽的入口。",
    "- 六个 F4 结局节点与阶段：工具从数据中找到的结果与 `core/rules/story/route_rules.gd` 的 `ENDINGS`、"
    "研究 `dispatch/endings.json` 一致（pytest 对 route_rules.gd 校验）。",
    "- 观察（不算不一致）：`StoryNativeFlow` 的 C7 在 UI 返回取消时结束事件且不提交延后的 F0/F1，原版 C7 没有取消返回；"
    "但游戏层 `GameInteraction.wait_continue` 恒返回确认，实际不会发生。",
    "- 观察：`run_port_entry_hooks` 发 `port_entry` 触发，原版目录没有这类入口（执行器已带 needs-research 诊断），"
    "本审计不把它计为原版入口的触发来源。",
]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--data", type=Path, required=True, help="构建输出的 data 目录")
    parser.add_argument("--json", type=Path, help="机读结果输出路径")
    parser.add_argument("--doc", type=Path, help="Markdown 输出路径")
    parser.add_argument(
        "--tiers",
        type=Path,
        default=Path(__file__).resolve().parents[2]
        / "docs/story/presentation-tiers.md",
    )
    parser.add_argument("--check", action="store_true", help="只比较，不写文件")
    args = parser.parse_args(argv)
    report = build_report(args.data)
    text = dump(report)
    doc = render_markdown(report, read_tiers(args.tiers))
    status = 0
    for path, content in ((args.json, text), (args.doc, doc)):
        if path is None:
            continue
        if args.check:
            if not path.is_file() or path.read_text(encoding="utf-8") != content:
                print(f"不一致：{path}", file=sys.stderr)
                status = 1
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
    counts = report["counts"]
    print(
        f"入口 {counts['entries']}，可达 {counts['reachable']}，不可达 {counts['unreachable']}，"
        f"角色 {counts['roles']}"
    )
    return status


if __name__ == "__main__":
    raise SystemExit(main())
