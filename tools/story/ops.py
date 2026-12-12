"""DOS 操作数→项目表达式；此模块只用于构建，不加载到 Godot。

来源：MOD09:A:opcode:04/40/4C/1D/D0-DC、MOD09:B:DISPATCH、
继承 interpreter-contract/state_selectors；DOS 共享 WORD 槽优先。
bound_field 表达式指有名引用，不能由运行时把整数解释成内存地址。
"""

from .decode import decode_instruction, number


ASSIGNMENTS = (
    0x00,
    0x04,
    0x05,
    0x0C,
    0x0D,
    0x0F,
    0x10,
    0x11,
    0x14,
    0x1C,
    0x1D,
    0x1F,
    0x2C,
)
ARITHMETIC = (0x40, 0x41, 0x42, 0x43, 0x4C, 0x4D, 0x4E, 0x4F, 0x6C, 0x6D)
CONDITIONS = (0x80, 0x81, 0x82, 0x83, 0x8C, 0x8D, 0x8E, 0x8F, 0x92, 0xAC, 0xAD)

# 参数顺序/宽度是解码合同，不是对被调业务函数的语义推断。
# 待查命令只定参数结构，生成时必须携带 needs-research 和诊断。
NATIVES = {
    # C0/C3/C4/C5：对话窗口栈（snr-display-context.md 43D0E0/43D160/43D1F0/43D260，#203）。
    0xC0: (
        [("presentation", 1)],
        "StoryNativeFlow",
        "窗口 n<4 选择或新开：已在栈中只重选，栈未满（最多 2 层）才压栈；n≥4 不生效",
        False,
    ),
    0xC3: (
        [],
        "StoryNativeFlow",
        "弹出窗口栈一层：弹出编号非零恢复底图，零号清文字区；再选下层或置空",
        False,
    ),
    0xC4: ([], "StoryNativeFlow", "清空窗口栈，当前窗口为空", False),
    # DOS 原脚本 0 处；按 Windows 43D260 合同登记，参数名与执行器一致。
    0xC5: (
        [("presentation", 1)],
        "StoryNativeFlow",
        "仅当窗口 n<4 已在栈中时切换当前窗口，否则不变",
        False,
    ),
    0xC7: ([], "待 M3", "等待输入/刷新边界", False),
    0xC8: ([("text_index", 2)], "TextService", "格式化并显示当前脚本 MES 文本", False),
    0xC9: (
        [("destination_slot", 1), ("text_index", 2)],
        "待 M3",
        "从 MES 构建选择并写回变量槽",
        False,
    ),
    0xCA: (
        [("track", 1)],
        "待 M3",
        "选择音乐；0x15 另有驱动调用，保留可能的等待；dos-v1 music-command",
        False,
    ),
    # CB/CC/CD：插图与 KAO 头像（story-event-resource-findings.md、
    # portrait-resource-consumer-static.md，#203）。
    0xCB: (
        [("first_value", 2), ("second_value", 2), ("argument", 1)],
        "StoryNativeFlow",
        "插图：x、y 与 EVENT(当前主角+1) 成员号；全局序号 = 45E3B0 累加基数 + 成员",
        False,
    ),
    0xCC: (
        [("value", 2)],
        "StoryNativeFlow",
        "立即 WORD 作 KAO 成员号画入当前窗口；当前窗口为空不画",
        False,
    ),
    0xCD: (
        [("value_slot", 1)],
        "StoryNativeFlow",
        "共享槽执行时值的低 16 位作 KAO 成员号画入当前窗口",
        False,
    ),
    0xD0: (
        [
            ("destination_slot", 1),
            ("binding_type", 1),
            ("entity_slot", 1),
            ("field_offset", 1),
        ],
        "StoryService",
        "捕获实体槽的低 BYTE，写入同一共享槽的有名引用",
        False,
    ),
    0xD1: (
        [("entity_slot", 1)],
        "WorldService",
        "舰队目标重设已核；非40h舰队的当前调度槽上下文待核",
        True,
    ),
    0xD4: (
        [("text_index", 2)],
        "TextService",
        "仅格式化 MES 到文本上下文，不显示",
        False,
    ),
    0xDC: (
        [
            ("destination_slot", 1),
            ("binding_type", 1),
            ("entity", 1),
            ("field_offset", 1),
        ],
        "StoryService",
        "捕获即时实体，写入同一共享槽的有名引用",
        False,
    ),
    0xE2: (
        [("goods_slot", 1), ("amount_slot", 1)],
        "待 M3",
        "装货；同货优先；不写数量槽，frozen_pending异常容量边界保留",
        True,
    ),
    0xE3: (
        [("goods_slot", 1), ("amount_slot", 1)],
        "待 M3",
        "卸货；数量槽先清零再WORD累加卸后总库存，frozen_pending边界保留",
        True,
    ),
    0xE4: (
        [("value_slot", 1)],
        "待 M3",
        "现金设置；保留 s16 输入转换和上限规则",
        False,
    ),
    0xE6: (
        [("value_slot", 1)],
        "待 M3",
        "现金增加；保留 s16 输入转换和上限规则",
        False,
    ),
    0xE7: ([("value_slot", 1)], "待 M3", "现金扣除；保留原有符号转换次序", False),
    0xE8: ([("scenario", 1)], "待 M3", "脚本战斗入口，返回后读取消耗/结果", False),
    0xE9: (
        [("flag", 1)],
        "StoryService",
        "选择成功置位；失败只清该字节从最低位到目标位的前缀",
        False,
    ),
    0xEA: (
        [("destination_slot", 1)],
        "待 M3",
        "现金按s32除10000向零取整，再u16写槽；frozen_pending版本边界保留",
        True,
    ),
    0xEB: (
        [("destination_slot", 1), ("upper_bound", 2)],
        "StoryService",
        "剧情随机写槽；上界为零写零且不消费 seed",
        False,
    ),
    0xEC: ([("value_slot", 1)], "StoryService", "s16 槽值左移八位写剧情 seed", False),
    0xED: (
        [("destination_slot", 1)],
        "StoryService",
        "剧情 seed 逻辑右移八位并截断为 WORD 写槽",
        False,
    ),
    0xEE: (
        [("destination_slot", 1)],
        "FleetService",
        "中文38539→376E7：活动船实例容量减AF36占用，空舱按WORD顺序累加写槽",
        False,
    ),
    0xF0: ([], "StoryService", "设置下一节请求并继续，退出时先处理节请求", False),
    0xF1: ([], "StoryService", "设置下一章请求并继续；章切换清前四字节旗标", False),
    0xF4: (
        [("hero", 1)],
        "StoryService",
        "中文版普通结局：一次存档机会后结局演出并回标题；无普通后继",
        False,
    ),
    0xF8: ([], "StoryService", "清返回控制并继续", False),
    0xF9: (
        [("ship_type", 1), ("unused_argument", 1)],
        "待 M3",
        "只传第一个操作数；第二个消耗但不传入业务调用",
        True,
    ),
    0xFA: (
        [("unused_argument", 1), ("text_index", 2)],
        "待 M3",
        "格式化船名并激活预留船槽",
        False,
    ),
    0xFB: (
        [("person", 1)],
        "待 M3",
        "立即人物ID；有空名册先写名册，满表仍写岗位/舰队/港口",
        False,
    ),
}


def _catalog() -> dict:
    rows = {}
    for code in ASSIGNMENTS + ARITHMETIC + CONDITIONS:
        group = (
            "assignment"
            if code in ASSIGNMENTS
            else "arithmetic"
            if code in ARITHMETIC
            else "condition"
        )
        rows[code] = {
            "group": group,
            "value_width": 8 if group == "assignment" and code & 3 == 1 else 16,
            "contract": "MOD09:A:opcode / dos-v1/families/binding/opcode-native-evidence.json",
        }
    for code, (args, service, summary, pending) in NATIVES.items():
        rows[code] = {
            "group": "native",
            "arguments": args,
            "service": service,
            "summary": summary,
            "needs_research": pending,
            "contract": "MOD09:EFFECTIVE:R01-R06 / interpreter-contract.special_operations",
        }
    rows[0xF2] = {
        "group": "end",
        "summary": "立即终止当前事件",
        "contract": "MOD09:EFFECTIVE:R04",
    }
    rows[0xFE] = {
        "group": "jump",
        "summary": "跳到指定节点",
        "contract": "MOD09:B:DISPATCH",
    }
    return rows


CATALOG = _catalog()


def operand(mode: int, value: int) -> dict:
    kind = ("slot", "bound_field", "flag", "literal")[mode]
    return {
        "kind": kind,
        "slot" if mode < 2 else "flag" if mode == 2 else "value": value,
    }


def operation(raw: bytes) -> dict:
    """结构中间层。绑定/文本参数必须由生成器改写，未改写不能发布。"""
    if not raw or raw[0] not in CATALOG:
        raise ValueError("未登记的 DOS 操作码")
    decoded = decode_instruction(raw, 0, 0)
    if len(raw) != decoded["size"]:
        raise ValueError("操作数长度不符")
    code = raw[0]
    if code in (0xF2, 0xFE):
        return {"op": "end" if code == 0xF2 else "jump"}
    if code in NATIVES:
        layout, _service, _summary, pending = NATIVES[code]
        args, cursor = {}, 1
        for name, width in layout:
            args[name] = number(raw, cursor, width)
            cursor += width
        result = {"op": "native", "command": f"{code:02x}", "args": args}
        if pending:
            result.update(
                semantics="needs-research",
                diagnostic="原生命令的完整业务副作用待领域模块核实",
            )
        return result
    destination, source = (code >> 4) & 3, (code >> 2) & 3
    if code in ASSIGNMENTS:
        if code & 3 == 3:
            selectors = (
                "formatted_text",
                "world_cell",
                "year",
                "month",
                "day",
                "current_port",
                "duel_balance",
                "tick",
            )
            if raw[2] >= len(selectors):
                raise ValueError("未知状态选择器")
            value = {"kind": "state", "name": selectors[raw[2]]}
            if raw[2] == 0:
                return {
                    "op": "assign_text",
                    "target": operand(destination, raw[1]),
                    "value": value,
                }
        else:
            value = operand(source, number(raw, 2, len(raw) - 2))
        return {
            "op": "assign",
            "target": operand(destination, raw[1]),
            "value": value,
            "value_width_bits": 8 if code & 3 == 1 else 16,
            "width_bits": 1
            if destination == 2
            else 8
            if destination == 1 and code & 3 == 1
            else 16,
        }
    if code in ARITHMETIC:
        operators = {
            0: "add",
            1: "subtract",
            2: "multiply",
            3: "divide",
            32: "bit_or",
            33: "bit_and",
        }
        return {
            "op": "arithmetic",
            "operator": operators[code & 0x23],
            "target": operand((code >> 4) & 1, raw[1]),
            "value": operand(source, raw[2]),
            "width_bits": 8 if code & 0x10 else 16,
            "signed": False,
        }
    if destination == 2:
        condition = {
            "operator": "equal",
            "left": operand(2, raw[1]),
            "right": operand(3, code & 1),
            "width_bits": 1,
            "signed": False,
        }
    else:
        condition = {
            "operator": ("equal", "not_equal", "greater_or_equal", "less_or_equal")[
                code & 3
            ],
            "left": operand(destination, raw[1]),
            "right": operand(source, raw[2]),
            "width_bits": 16,
            "signed": False,
        }
        if destination == 1 or source == 1:
            condition.update(
                left_width_bits=8 if destination == 1 else 16,
                right_width_bits=8 if source == 1 else 16,
            )
    return {"op": "if", "condition": condition}
