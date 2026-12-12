# 需求：REQ-M09-VM   验收：ACC-M09-VM
# #203：剧情演出指令 C0/C3/C4/C5 窗口栈、C7 等待、C8 追加、CB 插图、CC/CD 头像。
# 期望值按 snr-display-context.md、errata、story-event-resource-findings.md 与
# portrait-resource-consumer-static.md 手算，不取自被测实现。
extends GutTest


func _context_for(interaction: Interaction) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state, data, interaction, events, Services.for_state(state, data, events)
	)


func _context(answers: Array[Dictionary] = []) -> FlowContext:
	return _context_for(ScriptedInteraction.new(answers, fail_test))


func _native(command: String, args: Dictionary, next: String) -> Dictionary:
	return {
		"op": "native",
		"command": command,
		"args": args,
		"successors": [] if next.is_empty() else [next]
	}


## 按顺序把指令串成一条事件，起点为 n0。
func _chain(steps: Array) -> Dictionary:
	var nodes: Dictionary = {}
	for index: int in steps.size():
		var step: Array = steps[index]
		var command: String = step[0]
		var args: Dictionary = step[1]
		var next: String = "n%d" % (index + 1) if index + 1 < steps.size() else ""
		nodes["n%d" % index] = _native(command, args, next)
	return nodes


func _run(ctx: FlowContext, nodes: Dictionary, runner: EventRunner = null) -> FlowResult:
	var executor: EventRunner = runner if runner != null else EventRunner.new()
	return await executor.run(
		ctx, {"nodes": nodes}, {"id": "show", "scope": "personal", "start": "n0"}
	)


func _events_of(ctx: FlowContext, type: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: GameEvent in ctx.events.history():
		if item.type == type:
			result.append(item.data)
	return result


func _num(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value


func _text(row: Dictionary, key: String) -> String:
	var value: String = row[key]
	return value


func _flag_of(row: Dictionary, key: String) -> bool:
	var value: bool = row[key]
	return value


func _diagnostic_codes() -> Array[StringName]:
	var codes: Array[StringName] = []
	for row: Dictionary in Diagnostics.history():
		var code: StringName = row["code"]
		codes.append(code)
	return codes


## ACC-M09-VM-C43
func test_c0_selects_or_pushes_at_most_two_and_full_stack_still_moves_current() -> void:
	var ctx: FlowContext = _context()
	var runner: EventRunner = EventRunner.new()
	Diagnostics.clear()
	var steps: Array = [
		["c0", {"presentation": 1}],
		["c0", {"presentation": 2}],
		["c0", {"presentation": 1}],
		["c0", {"presentation": 3}],
		["c0", {"presentation": 4}],
	]
	var result: FlowResult = await _run(ctx, _chain(steps), runner)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var opened: Array[Dictionary] = _events_of(ctx, &"story.window")
	assert_eq(opened.size(), 4, "n=4 不被 43D0E0 接受，不发窗口事件")
	var pushed: Array = []
	var stacks: Array = []
	for row: Dictionary in opened:
		assert_eq(_text(row, "op"), "open")
		pushed.append(row["pushed"])
		stacks.append(row["stack"])
	assert_eq(pushed, [true, true, false, false])
	assert_eq(stacks, [[1], [1, 2], [1, 2], [1, 2]])
	# 栈满时 C0 3 仍改当前指针（不压栈），n=4 不改。
	assert_eq(runner.windows.current, 3)
	assert_eq(runner.windows.stack, [1, 2] as Array[int])
	assert_true(_diagnostic_codes().has(&"story.window_slot_invalid"))


## ACC-M09-VM-C43
func test_c5_switches_only_to_window_already_on_stack() -> void:
	var ctx: FlowContext = _context()
	var runner: EventRunner = EventRunner.new()
	var steps: Array = [
		["c0", {"presentation": 0}],
		["c0", {"presentation": 2}],
		["c5", {"presentation": 0}],
		["c5", {"presentation": 3}],
		["c5", {"presentation": 7}],
	]
	await _run(ctx, _chain(steps), runner)
	var selected: Array = []
	for row: Dictionary in _events_of(ctx, &"story.window"):
		if row["op"] == "select":
			selected.append(row["slot"])
	assert_eq(selected, [0], "3 不在栈中、7 越界：均不生效")
	assert_eq(runner.windows.current, 0)
	assert_eq(runner.windows.stack, [0, 2] as Array[int])


## ACC-M09-VM-C44
func test_c3_pops_one_layer_restoring_background_only_for_nonzero_top() -> void:
	var ctx: FlowContext = _context()
	var runner: EventRunner = EventRunner.new()
	Diagnostics.clear()
	var steps: Array = [
		["c0", {"presentation": 0}],
		["c0", {"presentation": 2}],
		["c3", {}],
		["c3", {}],
		["c3", {}],
	]
	await _run(ctx, _chain(steps), runner)
	var pops: Array[Dictionary] = []
	for row: Dictionary in _events_of(ctx, &"story.window"):
		if row["op"] == "pop":
			pops.append(row)
	assert_eq(pops.size(), 3)
	# 第一次弹出 2：非零恢复底图，当前回到下层 0。
	assert_eq(_num(pops[0], "slot"), 2)
	assert_true(_flag_of(pops[0], "restore_background"))
	assert_false(_flag_of(pops[0], "clear_text"))
	assert_eq(_num(pops[0], "current"), 0)
	# 第二次弹出 0：不恢复底图，改为清文字区；栈空后当前为空。
	assert_eq(_num(pops[1], "slot"), 0)
	assert_false(_flag_of(pops[1], "restore_background"))
	assert_true(_flag_of(pops[1], "clear_text"))
	assert_eq(_num(pops[1], "current"), StoryWindowStack.NONE)
	# 空栈 C3：保守不恢复，只诊断。
	assert_eq(_num(pops[2], "slot"), StoryWindowStack.NONE)
	assert_false(_flag_of(pops[2], "restore_background"))
	assert_true(_diagnostic_codes().has(&"story.window_stack_empty"))
	assert_eq(runner.windows.current, StoryWindowStack.NONE)


## ACC-M09-VM-C45
func test_c4_closes_all_windows_and_later_portrait_has_no_window() -> void:
	var ctx: FlowContext = _context()
	var runner: EventRunner = EventRunner.new()
	Diagnostics.clear()
	var steps: Array = [
		["c0", {"presentation": 1}],
		["c0", {"presentation": 3}],
		["c4", {}],
		["cc", {"value": 9}],
	]
	var result: FlowResult = await _run(ctx, _chain(steps), runner)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var last: Dictionary = _events_of(ctx, &"story.window").back()
	assert_eq(_text(last, "op"), "close_all")
	var remaining: Array = last["stack"]
	assert_eq(remaining, [])
	assert_eq(runner.windows.stack.size(), 0)
	assert_eq(runner.windows.current, StoryWindowStack.NONE)
	assert_eq(_events_of(ctx, &"story.portrait").size(), 0, "43D4B0 当前窗口为空时不绘制")
	assert_true(_diagnostic_codes().has(&"story.portrait_without_window"))


## ACC-M09-VM-C43、ACC-M09-VM-C45
func test_window_stack_survives_events_but_resets_when_state_is_replaced() -> void:
	var ctx: FlowContext = _context()
	var runner: EventRunner = EventRunner.new()
	await _run(ctx, _chain([["c0", {"presentation": 2}]]), runner)
	await _run(ctx, _chain([["cc", {"value": 5}]]), runner)
	var portraits: Array[Dictionary] = _events_of(ctx, &"story.portrait")
	assert_eq(portraits.size(), 1, "事件入口不重置窗口栈")
	assert_eq(_num(portraits[0], "slot"), 2)
	ctx.state = GameState.from_dict(ctx.state.to_dict())
	await _run(ctx, _chain([["cc", {"value": 5}]]), runner)
	assert_eq(_events_of(ctx, &"story.portrait").size(), 1, "换状态后窗口栈不沿用")


## ACC-M09-VM-C46、ACC-M09-VM-C27
func test_consecutive_c8_join_one_page_and_only_c7_waits_without_random() -> void:
	var steps: Array = [
		["c8", {"text_id": "test:a"}],
		["c8", {"text_id": "test:b"}],
		["c7", {}],
		["c7", {}],
	]
	# 第二个 C7 前没有新文字：空页，应答键为 continue。
	var interaction: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "show_text:test:b", "wait_units": 4}, {"expect": "continue"}], fail_test
	)
	var ctx: FlowContext = _context_for(interaction)
	var seeds: Array[int] = [
		ctx.rng.main.seed_state, ctx.rng.story.seed_state, ctx.rng.ext.seed_state
	]
	Diagnostics.clear()
	var result: FlowResult = await _run(ctx, _chain(steps))
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(interaction.remaining(), 0)
	assert_true(interaction.mismatches.is_empty())
	var ids: Array[StringName] = []
	for ref: TextRef in interaction.appended:
		ids.append(ref.id)
	assert_eq(ids, [&"test:a", &"test:b"] as Array[StringName])
	assert_eq(interaction.pages.size(), 2)
	var first: Array = interaction.pages[0]
	assert_eq(first.size(), 2, "两条 C8 拼接为同一页，中间不停顿")
	var second: Array = interaction.pages[1]
	assert_eq(second.size(), 0)
	assert_eq(_events_of(ctx, &"story.continue_wait").size(), 2)
	# C7 处理例程 3e09:510E 只调继续标记 47AB：不抽随机，也不再发未核诊断。
	assert_eq([ctx.rng.main.seed_state, ctx.rng.story.seed_state, ctx.rng.ext.seed_state], seeds)
	assert_false(_diagnostic_codes().has(&"ui.wait_unverified"))


## ACC-M09-VM-C46
func test_other_prompt_ends_unwaited_page() -> void:
	# C8 后直接 E9：确认框本身等待，追加页随之结束，下一个 C7 是空页。
	var interaction: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "confirm:test:ask", "choose": 1}, {"expect": "continue"}], fail_test
	)
	var ctx: FlowContext = _context_for(interaction)
	var steps: Array = [
		["c8", {"text_id": "test:ask"}],
		["e9", {"flag": 3}],
		["c7", {}],
	]
	var result: FlowResult = await _run(ctx, _chain(steps))
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(interaction.remaining(), 0)
	assert_true(interaction.mismatches.is_empty())


## ACC-M09-VM-C48
func test_cb_reads_event_file_of_current_hero_with_cumulative_base() -> void:
	# 45E3B0 = [0,1,6,12,17,22,28]；n = 主角 + 1。
	var expected: Array = [[0, "event1", 1], [3, "event4", 17], [5, "event6", 28]]
	for row: Array in expected:
		var hero: int = row[0]
		var file: String = row[1]
		var base: int = row[2]
		var ctx: FlowContext = _context()
		ctx.state.player.hero_id = hero
		var steps: Array = [
			["cb", {"first_value": 112, "second_value": 24, "argument": 3}],
		]
		var result: FlowResult = await _run(ctx, _chain(steps))
		assert_eq(result.kind, FlowResult.Kind.OK)
		var shown: Array[Dictionary] = _events_of(ctx, &"story.illustration")
		assert_eq(shown.size(), 1)
		assert_eq(_text(shown[0], "file"), file)
		assert_eq(_num(shown[0], "member"), 3)
		assert_eq(_num(shown[0], "index"), base + 3)
		assert_eq(_num(shown[0], "x"), 112)
		assert_eq(_num(shown[0], "y"), 24)
		assert_eq(_events_of(ctx, &"story.window").size(), 0, "CB 不改窗口栈")


## ACC-M09-VM-C48
func test_cb_with_out_of_range_file_digit_falls_back_to_base_zero_only() -> void:
	var ctx: FlowContext = _context()
	ctx.state.player.hero_id = 6
	Diagnostics.clear()
	await _run(ctx, _chain([["cb", {"first_value": 112, "second_value": 24, "argument": 2}]]))
	var shown: Dictionary = _events_of(ctx, &"story.illustration")[0]
	assert_eq(_text(shown, "file"), "event7", "文件名照旧，不改成 EVENT0")
	assert_eq(_num(shown, "index"), 2)
	assert_true(_diagnostic_codes().has(&"story.illustration_file_invalid"))


## ACC-M09-VM-C49
func test_cc_draws_immediate_word_member_into_current_window() -> void:
	var ctx: FlowContext = _context()
	var steps: Array = [
		["c0", {"presentation": 1}],
		["cc", {"value": 0x0123}],
		["c0", {"presentation": 3}],
		["cc", {"value": 0xFFFF}],
	]
	await _run(ctx, _chain(steps))
	var portraits: Array[Dictionary] = _events_of(ctx, &"story.portrait")
	assert_eq(portraits.size(), 2)
	assert_eq([_num(portraits[0], "slot"), _num(portraits[0], "member")], [1, 0x0123])
	assert_eq([_num(portraits[1], "slot"), _num(portraits[1], "member")], [3, 0xFFFF])
	assert_eq(_text(portraits[0], "source"), "immediate")
	assert_false(portraits[0].has("person"), "成员号不转成人物 ID")


## ACC-M09-VM-C50
func test_cd_draws_low_word_of_slot_value_at_draw_time() -> void:
	var ctx: FlowContext = _context()
	ctx.state.story.personal_values[50] = 37
	var steps: Array = [
		["c0", {"presentation": 0}],
		["cd", {"value": {"kind": "variable", "name": "v50"}}],
	]
	await _run(ctx, _chain(steps))
	var portraits: Array[Dictionary] = _events_of(ctx, &"story.portrait")
	assert_eq(portraits.size(), 1)
	assert_eq(_num(portraits[0], "slot"), 0)
	assert_eq(_num(portraits[0], "member"), 37)
	assert_eq(_text(portraits[0], "source"), "variable")
	# 槽内是引用而非数值：只诊断，不绘制，也不终止事件。
	ctx = _context()
	Diagnostics.clear()
	var nodes: Dictionary = _chain(
		[
			["c0", {"presentation": 0}],
			["cd", {"value": {"kind": "variable", "name": "v51"}}],
		]
	)
	var bank: StoryVars = StoryVars.new(ctx.state.story, "personal")
	bank.write("v51", {"view": {"parts": []}})
	var result: FlowResult = await _run(ctx, nodes)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(_events_of(ctx, &"story.portrait").size(), 0)
	assert_true(_diagnostic_codes().has(&"story.portrait_value_not_numeric"))
