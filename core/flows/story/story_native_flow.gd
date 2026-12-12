# gdlint: disable=max-returns
# K11 ST-3：各原生命令独立返回；UI替换保护必须在命令写回之前返回。
class_name StoryNativeFlow
extends RefCounted
## CB 插图：45E3B0 七个 DWORD，EVENT0..6 成员数的累加基数（story-event-resource-findings.md）。
const EVENT_BASES: Array[int] = [0, 1, 6, 12, 17, 22, 28]
## 现代化改动（DEC-MODERNIZE，RC-242，用户选 B）：未完成委托“要放弃吗”的 E9。答“否”后原版走 F8 回门外，
## 现在跳过这个 F8，照常进设施。用户定只改商会两处（送信、海盗征剿）和交易所的采购委托；
## 交易所运送、银行讨债、王宫委托保持原版。
const ABANDON_ASKS: Array[String] = [
	"dos-zh:SNR0.DAT:instruction:00000DE0",
	"dos-zh:SNR0.DAT:instruction:00000EF7",
	"dos-zh:SNR0.DAT:instruction:000010CD",
]
var text_service: TextService
var text_entries: Dictionary = {}
var random_source: GameRng
## 格式缓冲 4702C8 的现代对应：C8/C9/D4/FA 覆盖，E9 询问沿用；由 EventRunner 跨事件保留。
var formatted_ref: TextRef
## 对话窗口栈（C0/C3/C4/C5）；由 EventRunner 跨事件保留，只存内存。
var windows: StoryWindowStack = StoryWindowStack.new()
## C4：说话人统一解析与当前事件键（“SNR1:00000032”，不是原版剧本时为空）。
var stage: StageResolver
var event_key: String = ""
var _ctx: FlowContext
var _bank: StoryVars
var _fields: StoryProjection
var _exits: ExitRequests
var _warned: Dictionary[String, bool]
var _kept_task: bool = false


func _init(
	ctx: FlowContext,
	bank: StoryVars,
	fields: StoryProjection,
	exits: ExitRequests,
	warned: Dictionary[String, bool]
) -> void:
	_ctx = ctx
	_bank = bank
	_fields = fields
	_exits = exits
	_warned = warned


func run(node: Dictionary) -> FlowResult:
	var owner: GameState = _ctx.state
	var services: Services = _ctx.services
	var code: String = node["command"]
	var args: Dictionary = node["args"]
	match code:
		"ca":
			# 中文383DA读BYTE→37067；原请求15h包装关闭结束重启。
			var track: int = args["track"]
			_ctx.events.emit(&"audio.music", {"track": track, "restart_off": track == 0x15})
		"d0", "dc":
			var target: Dictionary = args["target"]
			var entity: Dictionary = args["entity"]
			var view: Dictionary = args["view"]
			_fields.write(target, _fields.bind(entity, view))
		"d1":
			var slot: int = number(StoryProjection._record(args["entity"]))
			var world: WorldService = _ctx.services.world as WorldService
			if not _fields.valid:
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			if world == null:
				_unwired(code)
			elif not world.retarget_story_fleet(IntOps.u8(slot)):
				var result: FlowResult = FlowResult.make(FlowResult.Kind.CANCELLED)
				result.data["reason"] = "needs_research"
				return result
		"eb":
			var bound: int = args["upper_bound"]
			_fields.write(
				StoryProjection._record(args["destination"]),
				random_source.roll(bound, &"story.event.random")
			)
		"ec":
			random_source.seed_state = IntOps.u32(
				IntOps.s16(number(StoryProjection._record(args["value"]))) << 8
			)
		"ed":
			_fields.write(
				StoryProjection._record(args["destination"]),
				IntOps.u16(random_source.seed_state >> 8)
			)
		"f0":
			_exits.next_section = true
		"f1":
			_exits.next_chapter = true
		"f8":
			if not _kept_task:
				_exits.normal_return = false
		"f4":
			var hero: Dictionary = args["hero"]
			var kind: int = hero["_id"]
			if kind not in [0, 1, 2, 3, 4, 5, 0x0f]:
				Diagnostics.warn(&"story.f4_kind_invalid", {"kind": kind})
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			# CH38551，CA4 &= BD；0F保存链只清02h，保留40h。
			_ctx.state.settings.enabled_option_1 = false
			if kind != 0x0f:
				_ctx.state.settings.enabled_option_6 = false
			_ctx.events.emit(&"story.ending", {"hero": _ctx.state.player.hero_id, "kind": kind})
			var result: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, kind)
			result.data = {"reason": "ending", "hero": _ctx.state.player.hero_id, "kind": kind}
			return result

		"c8":
			# 格式化后 43D2A0→4032C0 只输出文字，C8 本身不等待（errata）；连续 C8 拼接成同一页。
			var ref: TextRef = text_ref(StoryProjection._text(args["text_id"]))
			formatted_ref = ref
			_emit_cue(String(ref.id))
			await _ctx.ui.append_text(ref)
			if _ctx.state != owner or _ctx.services != services:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		"c7":
			# 4386F0：显示“继续”标记后等待输入；不清窗口、不清头像。取消沿用旧 C8 显示取消语义。
			_ctx.events.emit(&"story.continue_wait", {})
			var answer: Choice = await _ctx.ui.wait_continue()
			if _ctx.state != owner or _ctx.services != services:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if answer.cancelled:
				return FlowResult.make(FlowResult.Kind.CANCELLED)
		"c0":
			_window_open(_byte(args, "presentation"))
		"c5":
			# DOS 原脚本 0 处；按 Windows 43D260 合同实现，参数布局与 C0 相同。
			var slot: int = _byte(args, "presentation")
			if windows.select(slot):
				_ctx.events.emit(
					&"story.window",
					{"op": "select", "slot": slot, "stack": windows.stack.duplicate()}
				)
		"c3":
			var popped: Dictionary = windows.pop()
			if popped["popped"] == StoryWindowStack.NONE:
				# TODO(needs-research): 空栈 C3 的原行为未核；保守置当前为空，不发底图恢复。
				Diagnostics.warn(&"story.window_stack_empty")
			var payload: Dictionary = {
				"op": "pop",
				"slot": popped["popped"],
				"current": windows.current,
				"restore_background": popped["restore_background"],
				"clear_text": popped["clear_text"],
				"stack": windows.stack.duplicate()
			}
			_ctx.events.emit(&"story.window", payload)
		"c4":
			windows.close_all()
			_ctx.events.emit(
				&"story.window", {"op": "close_all", "slot": StoryWindowStack.NONE, "stack": []}
			)
		"cb":
			_illustration(args)
		"cc":
			# 43E180 取 16 位立即数 → 43D4B0 → 434E70；成员号不是人物 ID，也不代表说话人。
			_portrait(IntOps.u16(StoryProjection._integer(args["value"])), "immediate")
		"cd":
			# 取 V[v] 的 16 位值；成员号来自执行时的槽值，不按变量号推断。
			var value: Variant = _fields.evaluate(StoryProjection._record(args["value"]))
			if not value is int:
				Diagnostics.warn(&"story.portrait_value_not_numeric")
			else:
				_portrait(IntOps.u16(StoryProjection._integer(value)), "variable")
		"c9":
			# 原MES选项按NEWLINE分隔；显示端使用同一TextRef的分行视图。
			var ref: TextRef = text_ref(StoryProjection._text(args["text_id"]))
			var menu: MenuSpec = MenuSpec.make(ref.id)
			menu.title = ref
			menu.context["script_choice"] = true
			if owner.player != null:
				menu.context["person_id"] = owner.player.hero_id
			if text_service == null:
				_fields.fail_reference(&"story.choice_text_unavailable")
				return FlowResult.make(FlowResult.Kind.CANCELLED)
			var formatted: FormattedText = text_service.format(ref)
			var count: int = 1
			for control: TextControl in formatted.controls:
				if control.kind == TextControl.Kind.NEWLINE:
					count += 1
			for index: int in count:
				var label: TextRef = text_ref(StoryProjection._text(args["text_id"]))
				label.line = index
				menu.options.append(MenuOption.make(index, label))
			# story-buffer-static-findings 缓冲所有权：C9 经 43E440 原读覆盖 4702C8，LF 改 NUL，
			# 缓冲作为串只剩第一段；不经美元替换（原三处 C9 均无美元 token）。
			formatted_ref = menu.options[0].label
			var answer: Choice = await _ctx.ui.choose(menu)
			if _ctx.state != owner or _ctx.services != services:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			_fields.write(
				StoryProjection._record(args["destination"]),
				255 if answer.cancelled else answer.value
			)
		"d4":
			formatted_ref = text_ref(StoryProjection._text(args["text_id"]))
			if not formatted_ref.args.is_empty():
				# TODO(needs-research): 原18处改名均无参数；扩展动态名称需持久参数快照。
				Diagnostics.warn(&"story.dynamic_name_pending")
				_fields.fail_reference(&"story.dynamic_name_pending")
			elif text_service == null:
				_fields.fail_reference(&"story.format_text_unavailable")
			else:
				# 命名文本字段存ID，保持两语言可用；不能把当前语言字面串写成ID。
				_fields.formatted_text = String(formatted_ref.id)
		"ea":
			# callee-reconciliation/operations.json /11：s32现金/10000向零，再u16。
			if _ctx.services.economy == null:
				_unwired(code)
			else:
				_fields.write(
					StoryProjection._record(args["destination"]),
					IntOps.u16(
						IntOps.div_trunc(IntOps.s32(_ctx.services.economy.get_money()), 10000)
					)
				)
		"e4", "e6", "e7":
			_money(code, number(StoryProjection._record(args["value"])))
		"e2", "e3":
			if _ctx.services.fleet == null:
				_unwired(code)
			else:
				# E3先捕获两输入再清结果槽；同槽输入也不被清零次序破坏。
				var goods: int = IntOps.u8(number(StoryProjection._record(args["goods"])))
				var amount: int = IntOps.u16(number(StoryProjection._record(args["amount"])))
				if code == "e2":
					_ctx.services.fleet.cargo.script_load(goods, amount)
				else:
					_fields.write(StoryProjection._record(args["amount"]), 0)
					_fields.write(
						StoryProjection._record(args["amount"]),
						_ctx.services.fleet.cargo.script_unload(goods, amount)
					)
		"ee":
			if _ctx.services.fleet == null:
				_unwired(code)
			else:
				_fields.write(
					StoryProjection._record(args["destination"]),
					_ctx.services.fleet.get_story_free_cargo()
				)
		"fb":
			if _ctx.services.fleet == null:
				_unwired(code)
			else:
				var person: Dictionary = args["person"]
				if not _ctx.services.fleet.script_join(StoryProjection._integer(person["_id"])):
					_fields.fail_reference(&"story.join_rejected")
		"f9":
			if _ctx.services.fleet == null:
				_unwired(code)
			else:
				var model: Dictionary = args["ship_type"]
				if _ctx.services.fleet.reserve_gift(StoryProjection._integer(model["_id"])) < 0:
					Diagnostics.warn(&"story.gift_reservation_rejected")
				else:
					_gift_order(0)
		"fa":
			if _ctx.services.fleet == null:
				_unwired(code)
			elif text_service == null:
				_fields.fail_reference(&"story.format_text_unavailable")
			else:
				var ref: TextRef = text_ref(StoryProjection._text(args["text_id"]))
				# FA 先经 43E1D0 格式化写 4702C8，再由 43E000 复制为船名。
				formatted_ref = ref
				# 无运行时参数的船名只记文本 ID，显示时再查文本（#332）。
				var name_id: String = String(ref.id) if ref.args.is_empty() else ""
				if _ctx.services.fleet.activate_gift(text_service.plain(ref), name_id):
					_gift_order(255)
		"e8":
			if not _ctx.services.combat is CombatService:
				_unwired(code)
			else:
				# 中文37577→ADF8是person getter；旧导入字段名scenario保留兼容。
				# E8直接17D49，不领奖，不把中点布尔改成海战6/7或剧情返回值。
				var original: int = args["scenario"]
				var setup: DuelSetup = DuelSetup.new()
				setup.opponent_id = _ctx.data.id_of(StringName("original:person:%d" % original))
				var outcome: DuelOutcome = await (_ctx.services.combat as CombatService).run_duel(
					_ctx, setup
				)
				if outcome.flow_result.kind != FlowResult.Kind.OK:
					return outcome.flow_result
		"e9":
			# E9 本身不格式化，询问沿用缓冲中最近一次格式结果（可来自之前的事件）。
			# 现代化改动（RC-200，用户 11-03 选 B）：会话内从未格式化（新游戏/读档后首次）时原版沿用
			# 进程里的残留缓冲，内容不定；这里补一句现代问句，不把缓冲存进存档。
			# 已知唯一可达处：SNR0 第 12 章第 2 节 2B65，讨伐委托无目标国（v18=7）时 E9 前没有文字。
			var question: TextRef = (
				formatted_ref if formatted_ref != null else TextRef.ui("story.confirm_fallback")
			)
			var answer: Choice = await _ctx.ui.confirm(question)
			if _ctx.state != owner or _ctx.services != services:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			var flag: int = args["flag"]
			var metadata: Dictionary = node.get("metadata", {})
			var source: String = metadata.get("source_id", "")
			_kept_task = answer.value == 0 and source in ABANDON_ASKS
			if answer.value != 0:
				_bank.set_flag("flag_%d" % flag, true)
			else:
				# MOD09 interpreter E9失败只清本字节最低位到目标位的前缀。
				for index: int in range(flag & ~7, flag + 1):
					_bank.set_flag("flag_%d" % index, false)
		_:
			_unwired(code)
	return FlowResult.make()


func text_ref(identifier: String) -> TextRef:
	var arguments: Array = []
	var entry: Dictionary = text_entries.get(identifier, {})
	var bindings: Array = entry.get("bindings", [])
	for binding: Dictionary in bindings:
		var source: String = binding["source"]
		var index: int = binding["index"]
		if arguments.size() <= index:
			arguments.resize(index + 1)
		# MOD09 frozen 43E1D0：$d为u16，$r为已加载字符串引用，$n/$s取当前主角。
		if source.begins_with("$d"):
			var value: Variant = _bank.read("v%d" % source.substr(2).to_int())
			if not value is int:
				_fields.fail_reference(&"story.text_number_expected")
				arguments[index] = 0
			else:
				arguments[index] = IntOps.u16(StoryProjection._integer(value))
		elif source.begins_with("$r"):
			var value: Variant = _bank.read("v%d" % source.substr(2).to_int())
			if not value is Dictionary:
				_fields.fail_reference(&"story.expected_string_reference")
				arguments[index] = ""
			else:
				var reference: Dictionary = value
				var name_id: String = _fields.string_id(reference)
				arguments[index] = TextRef.of(StringName(name_id))
		elif source in ["$n", "$s"]:
			if _ctx.state.person(_ctx.state.player.hero_id) == null:
				_fields.fail_reference(&"story.hero_missing")
			arguments[index] = hero_name(_ctx.state, source)
		else:
			# TODO(needs-research): 未登记消费者参数拒绝本段，不从临近槽猜取。
			Diagnostics.warn(&"story.text_binding_unwired", {"source": source})
			_fields.fail_reference(&"story.text_binding_unwired")
			arguments[index] = ""
	return TextRef.of(StringName(identifier), arguments)


## $n／$s：当前主角的名／姓（名有自定义时用自定义）；没有主角时为空串。
static func hero_name(state: GameState, source: String) -> Variant:
	var hero: Person = state.person(state.player.hero_id)
	if hero == null:
		return ""
	if source == "$n" and not hero.custom_name.is_empty():
		return hero.custom_name
	var name_id: String = hero.first_name_text_id if source == "$n" else hero.last_name_text_id
	return "" if name_id.is_empty() else TextRef.of(StringName(name_id))


## RC-129：只由主角姓名（$n／$s）组成的参数表，供回想补齐这次没经过的文本拍；
## 有别的参数来源（变量、字符串引用）时算不出来，返回空数组。
static func hero_args(state: GameState, entry: Dictionary) -> Array:
	var bindings: Array = entry.get("bindings", [])
	var arguments: Array = []
	for binding: Dictionary in bindings:
		var source: String = binding.get("source", "")
		var index: int = binding.get("index", -1)
		if source not in ["$n", "$s"] or index < 0:
			return []
		if arguments.size() <= index:
			arguments.resize(index + 1)
		arguments[index] = hero_name(state, source)
	return arguments


func number(expression: Dictionary) -> int:
	var value: Variant = _fields.evaluate(expression)
	if not value is int:
		_fields.fail_reference(&"story.native_number")
		return 0
	return value


func _money(code: String, value: int) -> void:
	if _ctx.services.economy == null:
		_unwired(code)
		return
	# MOD09 interpreter E4/E6/E7：s16转现金；E7再转u32比较，负数不能当作收入。
	var signed_value: int = IntOps.s16(value)
	var old: int = _ctx.services.economy.get_money()
	var updated: int = old
	if code == "e7":
		var cost: int = IntOps.u32(signed_value)
		updated = old - cost if old >= cost else 0
	else:
		updated = mini(600000000, IntOps.u32(signed_value + (old if code == "e6" else 0)))
	_ctx.services.economy.add_money(updated - old, &"story.native")


## DEC-MODERNIZE 现代插句（StoryModernInserts 的一行）：照原版一句台词的 C0/CC/C8/C7 次序开窗、
## 站头像、出字、等键，然后把窗口栈、当前窗口与该窗口的头像都还原成插句前的样子。
## 不写格式缓冲、不取随机、不改领域状态。还原不了的组合（见 insert_blocker）跳过并申报。
func modern_insert(row: Dictionary) -> FlowResult:
	var blocker: StringName = insert_blocker(row)
	if not blocker.is_empty():
		Diagnostics.warn(blocker, {"event": row["event"], "after": row["after"]})
		return FlowResult.make()
	var owner: GameState = _ctx.state
	var services: Services = _ctx.services
	var previous: int = windows.current
	var window: int = row["window"]
	var pushed: bool = window not in windows.stack
	var previous_face: int = windows.faces.get(window, -1)
	_window_open(window)
	var face: int = row["face"]
	if face >= 0:
		_portrait(face, "modern_insert")
	var text_key: StringName = row["text"]
	_emit_cue(String(text_key))
	await _ctx.ui.append_text(TextRef.of(text_key))
	if _ctx.state != owner or _ctx.services != services:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	_ctx.events.emit(&"story.continue_wait", {})
	var answer: Choice = await _ctx.ui.wait_continue()
	if _ctx.state != owner or _ctx.services != services:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	if answer.cancelled:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if pushed:
		# 插句临时压的窗口照 C3 弹掉（演出层随之收起该窗口的立绘），窗口栈回到插句前。
		var popped: Dictionary = windows.pop()
		_ctx.events.emit(
			&"story.window",
			{
				"op": "pop",
				"slot": popped["popped"],
				"current": windows.current,
				"restore_background": popped["restore_background"],
				"clear_text": popped["clear_text"],
				"stack": windows.stack.duplicate()
			}
		)
	elif face >= 0 and previous_face != face:
		# 原本就在栈里的窗口：把插句前的头像画回去，名牌随头像还原。
		windows.faces[window] = previous_face
		_ctx.events.emit(
			&"story.portrait",
			{"slot": window, "member": previous_face, "source": "modern_insert_restore"}
		)
	if (
		previous != StoryWindowStack.NONE
		and windows.current != previous
		and windows.select(previous)
	):
		_ctx.events.emit(
			&"story.window", {"op": "select", "slot": previous, "stack": windows.stack.duplicate()}
		)
	return FlowResult.make()


## 插句还原不了时返回诊断码，可插时返回空：
## - 窗口不在栈里且栈已满：开窗不压栈，插完收不回；
## - 窗口已在栈里但还没画过头像，插句却要站头像：插完没有原头像可画回；
## - 旁白插句（face 为 -1）用的窗口已画着别人的头像：插句旁边会留着原说话人。
func insert_blocker(row: Dictionary) -> StringName:
	var window: int = row["window"]
	var face: int = row["face"]
	if window not in windows.stack:
		if windows.stack.size() >= StoryWindowStack.MAX_DEPTH:
			return &"story.modern_insert_stack_full"
		return &""
	var current_face: int = windows.faces.get(window, -1)
	if face >= 0 and current_face < 0:
		return &"story.modern_insert_face_unrestorable"
	if face < 0 and current_face >= 0:
		return &"story.modern_insert_face_left_over"
	return &""


func _byte(args: Dictionary, key: String) -> int:
	return IntOps.u8(StoryProjection._integer(args[key]))


## C0 n（43D0E0）：n≥4 原函数不接受，窗口栈不变。
func _window_open(slot: int) -> void:
	var opened: Dictionary = windows.open(slot)
	if not opened["valid"]:
		Diagnostics.warn(&"story.window_slot_invalid", {"slot": slot})
		return
	var payload: Dictionary = {
		"op": "open", "slot": slot, "pushed": opened["pushed"], "stack": windows.stack.duplicate()
	}
	_ctx.events.emit(&"story.window", payload)


## C4：这句台词（C8 或现代插句）印出前，按当前窗口与该窗口头像解析说话人，发给演出层。
## 表现层只照 StageCue 显示，不再自己认人（RC-044、RC-128、RC-175 一脉）。
func _emit_cue(text_key: String) -> void:
	if stage == null:
		return
	var window: int = windows.current
	var face: int = windows.faces.get(window, -1) if window != StoryWindowStack.NONE else -1
	var cue: StageCue = stage.story_line(
		_ctx.state, _ctx.data, event_key, window, face, text_key, _raw_text(text_key)
	)
	_ctx.events.emit(&"story.cue", {"cue": cue, "text_id": text_key})


func _raw_text(text_key: String) -> String:
	var entry: Variant = text_entries.get(text_key)
	if entry is Dictionary:
		var row: Dictionary = entry
		var text: Variant = row.get("text")
		if text is String:
			return text
	return ""


## 43D4B0 要求当前窗口非空；为空时原函数不绘制。
func _portrait(member: int, source: String) -> void:
	if windows.current == StoryWindowStack.NONE:
		Diagnostics.warn(&"story.portrait_without_window", {"member": member})
		return
	windows.faces[windows.current] = member
	_ctx.events.emit(
		&"story.portrait", {"slot": windows.current, "member": member, "source": source}
	)


## CB（43D420）：EVENTn.DAT 的 n 为当前主角编号 + 1（415A90 写入）；n 超出 0..6 时
## 原版只把基数退回 0，文件名照旧，不改成 EVENT0。坐标两个 WORD 原样转交。
func _illustration(args: Dictionary) -> void:
	var member: int = _byte(args, "argument")
	var file_number: int = _ctx.state.player.hero_id + 1
	var base: int = 0
	if file_number >= 0 and file_number < EVENT_BASES.size():
		base = EVENT_BASES[file_number]
	else:
		Diagnostics.warn(&"story.illustration_file_invalid", {"hero": _ctx.state.player.hero_id})
	var payload: Dictionary = {
		"file": "event%d" % file_number,
		"member": member,
		"index": base + member,
		"x": IntOps.u16(StoryProjection._integer(args["first_value"])),
		"y": IntOps.u16(StoryProjection._integer(args["second_value"]))
	}
	_ctx.events.emit(&"story.illustration", payload)


func _unwired(command: String) -> void:
	if not _warned.has(command):
		_warned[command] = true
		Diagnostics.warn(&"story.native_unwired", {"command": command})


func _gift_order(days: int) -> void:
	if _ctx.services.economy == null:
		_unwired("gift_order")
	else:
		var port: int = (
			_fields.current_port if _fields.current_port >= 0 else _ctx.state.world.current_port_id
		)
		_ctx.services.economy.story_order_status(port, days)
