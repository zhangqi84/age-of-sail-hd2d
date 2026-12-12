"""剧情可达性审计的合成用例；不依赖原版、研究导出或构建数据。"""

from tools.story.reachability import (
    ScriptAudit,
    analyze_entry,
    first_match,
    summarize_entry,
)


def flag_if(name, value, then, other):
    return {
        "op": "if",
        "condition": {
            "left": {"kind": "flag", "name": name},
            "operator": "equal",
            "right": {"kind": "literal", "value": value},
            "width_bits": 1,
        },
        "successors": [then, other],
    }


def set_flag(name, value, nxt):
    return {
        "op": "assign",
        "target": {"kind": "flag", "name": name},
        "value": {"kind": "literal", "value": value},
        "successors": [nxt],
    }


def native(command, nxt, **args):
    return {"op": "native", "command": command, "args": args, "successors": [nxt]}


END = {"op": "end", "successors": []}


def town(entry_id, chapter, section, start, port=None, activity=None, scope="personal"):
    params = {}
    if port is not None:
        params["port"] = {"kind": "port", "_id": port}
    if activity is not None:
        params["activity"] = f"town_activity_{activity}"
    return {
        "id": entry_id,
        "chapter": chapter,
        "section": section,
        "scope": scope,
        "start": start,
        "trigger": {"kind": "town_context", "params": params},
    }


def test_internal_flag_write_prunes_contradicting_branch():
    nodes = {
        "a": set_flag("flag_3", 1, "b"),
        "b": flag_if("flag_3", 0, "dead", "c"),
        "dead": native("f0", "c"),
        "c": END,
    }
    facts = analyze_entry(nodes, "a")
    assert "dead" not in facts.states
    assert facts.states["c"].pre == frozenset()


def test_entry_precondition_is_recorded_on_advance():
    script = {
        "nodes": {
            "a": flag_if("flag_1", 1, "b", "c"),
            "b": native("f0", "c"),
            "c": END,
        }
    }
    facts = summarize_entry(script, town("e", 0, 0, "a", port=0, activity=1))
    (control,) = facts["controls"]
    assert control["op"] == "f0" and control["commits"]
    assert control["guard"]["flags"] == [{"flag": 1, "value": 1}]


def test_f4_terminates_without_committing_pending_advance():
    script = {
        "nodes": {
            "a": native("f0", "b"),
            "b": native("f4", "c", hero={"_id": 0}),
            "c": END,
        }
    }
    facts = summarize_entry(script, town("e", 0, 0, "a", port=0))
    rows = {c["op"]: c for c in facts["controls"]}
    assert not rows["f0"]["commits"]
    assert rows["f4"]["kind"] == 0


def test_first_match_shadowing_follows_executor_wildcard_domain():
    entries = [
        town("wild", 0, 0, "x"),
        town("lisbon_pub", 0, 0, "x", port=0, activity=1),
        town("supply", 0, 0, "x", port=110, activity=1),
    ]
    result = first_match(entries, "personal")
    assert result["lisbon_pub"]["wins"] == 0
    assert result["lisbon_pub"]["shadowed_by"] == ["wild"]
    # 个人通配只覆盖港口 <100，补给港入口仍能被选中。
    assert result["supply"]["wins"] > 0


def _script(entries, nodes):
    return {"entries": entries, "nodes": nodes}


def test_phase_needs_flag_writer_in_window():
    nodes = {
        "w": set_flag("flag_1", 1, "end"),
        "r": flag_if("flag_1", 1, "go", "end"),
        "go": native("f0", "end"),
        "end": END,
    }
    reachable = ScriptAudit(
        _script(
            [
                town("writer", 0, 0, "w", port=0, activity=1),
                town("reader", 0, 0, "r", port=0, activity=3),
            ]
            + [town("next", 0, 1, "end", port=0, activity=3)],
            nodes,
        ),
        0,
    )
    assert (0, 1) in reachable.reach
    blocked = ScriptAudit(
        _script(
            [
                town("reader", 0, 0, "r", port=0, activity=3),
                town("next", 0, 1, "end", port=0),
            ],
            nodes,
        ),
        0,
    )
    assert (0, 1) not in blocked.reach
    assert blocked.blocked_into((0, 1))[0]["missing"] == [1]


def test_f1_clears_low_flags_but_keeps_high_flags():
    def audit(flag):
        nodes = {
            "w": set_flag(f"flag_{flag}", 1, "up"),
            "up": native("f1", "end"),
            "r": flag_if(f"flag_{flag}", 1, "go", "end"),
            "go": native("f0", "end"),
            "end": END,
        }
        entries = [
            town("writer", 0, 0, "w", port=0),
            town("reader", 1, 0, "r", port=0),
            town("goal", 1, 1, "end", port=0),
        ]
        return ScriptAudit(_script(entries, nodes), 0)

    assert (1, 1) not in audit(5).reach
    assert (1, 1) in audit(40).reach


def test_route_marks_unique_advancer_main_and_alternatives_pending():
    nodes = {
        "f0": native("f0", "end"),
        "f4": native("f4", "end", hero={"_id": 0}),
        "end": END,
    }
    entries = [
        town("a", 0, 0, "f0", port=0, activity=1),
        town("b", 0, 1, "f0", port=0, activity=1),
        town("c", 0, 1, "f0", port=0, activity=3),
        town("side", 0, 1, "end", port=0, activity=4),
        town("goal", 0, 2, "f4", port=0, activity=7),
    ]
    ending = {"entry": "goal", "node": "f4", "phase": [0, 2], "kind": 0}
    route = ScriptAudit(_script(entries, nodes), 0, ending).route()
    roles = {k: v["role"] for k, v in route["roles"].items()}
    assert roles == {"a": "main", "b": "pending", "c": "pending", "goal": "main"}
    assert route["chain"] == ["a", "b", "c", "goal"]
    assert route["mandatory_phases"] == [[0, 0], [0, 1], [0, 2]]
