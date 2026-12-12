# 需求：REQ-M09-VM   验收：ACC-M09-VM
# M3-F：逐条核对解释器条件、算术、赋值、旗标、状态选择器与原生指令的整数语义。
# 期望值由 interpreter-contract.json 与 binding/opcode-contracts.json 独立手算，不取自被测实现。
extends GutTest


func context(answers: Array[Dictionary] = []) -> FlowContext:
	return _context_for(ScriptedInteraction.new(answers, fail_test))


func _context_for(interaction: Interaction) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state, data, interaction, events, Services.for_state(state, data, events)
	)


func v(name: String) -> Dictionary:
	return {"kind": "variable", "name": name}


func lit(value: Variant) -> Dictionary:
	return {"kind": "literal", "value": value}


func flag(name: String) -> Dictionary:
	return {"kind": "flag", "name": name}


func entry(scope: String = "personal") -> Dictionary:
	return {"id": "vm", "scope": scope, "start": "a", "chapter": 0, "section": 0}


func run(ctx: FlowContext, nodes: Dictionary, runner: EventRunner = null) -> FlowResult:
	var executor: EventRunner = runner if runner != null else EventRunner.new()
	return await executor.run(ctx, {"nodes": nodes}, entry())


func bank(ctx: FlowContext) -> StoryVars:
	return StoryVars.new(ctx.state.story, "personal")


## ACC-M09-VM-C18
func test_assign_word_copy_and_byte_read_zero_extends_into_word_slot() -> void:
	# 00/0C/1C 写 WORD；05/0D/11/1D 读 BYTE 后零扩展为 WORD（value_width_bits=8）。
	var rows: Array = [[0x1FF, 16, 0x1FF], [0x1FF, 8, 0xFF], [65537, 16, 1], [256, 8, 0]]
	for row: Array in rows:
		var ctx: FlowContext = context()
		var nodes: Dictionary = {
			"a":
			{
				"op": "assign",
				"target": v("v3"),
				"value": lit(row[0]),
				"value_width_bits": row[1],
				"successors": ["b"]
			},
			"b": {"op": "assign", "target": v("v4"), "value": v("v3"), "successors": []}
		}
		var result: FlowResult = await run(ctx, nodes)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var expected: int = row[2]
		assert_eq(ctx.state.story.personal_values[3], expected, str(row))
		assert_eq(ctx.state.story.personal_values[4], expected, "WORD复制不再截断")


## ACC-M09-VM-C21
## ACC-M09-VM-C22
func test_each_arithmetic_operator_truncates_every_step_to_unsigned_word() -> void:
	# [运算, 原值, 操作数, 期望]；期望按 u16 回绕独立手算，除法为无符号向零截断。
	var rows: Array = [
		["add", 65535, 1, 0],
		["add", 1, 2, 3],
		["subtract", 0, 1, 65535],
		["subtract", 5, 3, 2],
		["multiply", 65535, 2, 65534],
		["multiply", 300, 300, 24464],
		["divide", 65535, 2, 32767],
		["divide", 65535, 10, 6553],
		["divide", 7, 7, 1],
		["divide", 0, 9, 0],
		["bit_or", 0xF0F0, 0x0F0F, 0xFFFF],
		["bit_and", 0xFF00, 0x0FF0, 0x0F00],
		["bit_and", 0x1234, 0, 0],
	]
	for row: Array in rows:
		for operand_from_slot: bool in [false, true]:
			var ctx: FlowContext = context()
			ctx.state.story.personal_values[1] = row[1]
			ctx.state.story.personal_values[2] = row[2]
			var nodes: Dictionary = {
				"a":
				{
					"op": "arithmetic",
					"target": v("v1"),
					"operator": row[0],
					"value": v("v2") if operand_from_slot else lit(row[2]),
					"width_bits": 16,
					"successors": []
				}
			}
			var result: FlowResult = await run(ctx, nodes)
			assert_eq(result.kind, FlowResult.Kind.OK)
			var expected: int = row[3]
			assert_eq(ctx.state.story.personal_values[1], expected, str(row))
	# 43/4F 除零：写 FFFF 并报诊断；后继仍按原图推进（是否终止事件另列 VM-C57 阻塞）。
	var ctx: FlowContext = context()
	ctx.state.story.personal_values[1] = 9
	Diagnostics.clear()
	var zero: Dictionary = {
		"a":
		{
			"op": "arithmetic",
			"target": v("v1"),
			"operator": "divide",
			"value": lit(0),
			"successors": ["b"]
		},
		"b": {"op": "assign", "target": v("v2"), "value": lit(5), "successors": []}
	}
	await run(ctx, zero)
	assert_eq(ctx.state.story.personal_values[1], 65535)
	assert_eq(ctx.state.story.personal_values[2], 5)
	var codes: Array[StringName] = []
	for row: Dictionary in Diagnostics.history():
		codes.append(row.code)
	assert_has(codes, &"story.division_by_zero")


## ACC-M09-VM-C23
## ACC-M09-VM-C24
func test_each_comparison_operator_is_unsigned_at_word_and_byte_boundaries() -> void:
	# 80/8C 等于、81/8D 不等、82/8E/92 大于等于、83/8F 小于等于；均无符号。
	var rows: Array = [
		["equal", 65535, 65535, 16, 16, true],
		["equal", 0, 65535, 16, 16, false],
		["not_equal", 0, 65535, 16, 16, true],
		["not_equal", 7, 7, 16, 16, false],
		["greater_or_equal", 65535, 0, 16, 16, true],
		["greater_or_equal", 0, 65535, 16, 16, false],
		["greater_or_equal", 5, 5, 16, 16, true],
		["less_or_equal", 0, 65535, 16, 16, true],
		["less_or_equal", 65535, 0, 16, 16, false],
		["less_or_equal", 5, 5, 16, 16, true],
		# 两侧各按自身宽度读取：BYTE 侧 0x1FF 读作 255，不把 WORD 侧一起截成 BYTE。
		["equal", 0x1FF, 255, 8, 16, true],
		["equal", 255, 0x1FF, 8, 16, false],
		["greater_or_equal", 0x1FF, 256, 8, 16, false],
		["less_or_equal", 256, 0x2FF, 16, 8, false],
	]
	for row: Array in rows:
		var ctx: FlowContext = context()
		var nodes: Dictionary = {
			"a":
			{
				"op": "if",
				"condition":
				{
					"left": lit(row[1]),
					"right": lit(row[2]),
					"left_width_bits": row[3],
					"right_width_bits": row[4],
					"operator": row[0]
				},
				"successors": ["t", "f"]
			},
			"t": {"op": "assign", "target": v("v0"), "value": lit(1), "successors": []},
			"f": {"op": "assign", "target": v("v0"), "value": lit(2), "successors": []}
		}
		var result: FlowResult = await run(ctx, nodes)
		var path: Array = result.data["path"]
		assert_eq(path, ["a", "t" if row[5] else "f"], str(row))
	var bad: FlowContext = context()
	var unknown: Dictionary = {
		"a":
		{
			"op": "if",
			"condition": {"left": lit(1), "right": lit(1), "operator": "less"},
			"successors": ["t", "t"]
		},
		"t": {"op": "assign", "target": v("v0"), "value": lit(1), "successors": []}
	}
	var failed: FlowResult = await run(bad, unknown)
	assert_eq(failed.kind, FlowResult.Kind.CANCELLED)
	assert_eq(bad.state.story.personal_values[0], 0)


## ACC-M09-VM-C20
## ACC-M09-VM-C25
func test_flag_set_and_ac_ad_flag_conditions_use_zero_or_one() -> void:
	var ctx: FlowContext = context()
	var nodes: Dictionary = {
		# 2C：非零写入置位；0 清位。
		"a": {"op": "assign", "target": flag("flag_9"), "value": lit(2), "successors": ["b"]},
		"b": {"op": "assign", "target": flag("flag_10"), "value": lit(0), "successors": ["c"]},
		# AD：旗标等于1；AC：旗标等于0。
		"c":
		{
			"op": "if",
			"condition": {"left": flag("flag_9"), "right": lit(1), "operator": "equal"},
			"successors": ["d", "bad"]
		},
		"d":
		{
			"op": "if",
			"condition": {"left": flag("flag_10"), "right": lit(0), "operator": "equal"},
			"successors": ["e", "bad"]
		},
		"e":
		{
			"op": "if",
			"condition": {"left": flag("flag_9"), "right": lit(0), "operator": "equal"},
			"successors": ["bad", "done"]
		},
		"bad": {"op": "assign", "target": v("v0"), "value": lit(99), "successors": []},
		"done": {"op": "end", "successors": []}
	}
	bank(ctx).set_flag("flag_10", true)
	var result: FlowResult = await run(ctx, nodes)
	var path: Array = result.data["path"]
	assert_eq(path, ["a", "b", "c", "d", "e", "done"])
	assert_true(bank(ctx).flag("flag_9"))
	assert_false(bank(ctx).flag("flag_10"))
	assert_eq(ctx.state.story.personal_values[0], 0)


## ACC-M09-VM-C19
func test_state_selectors_read_calendar_port_byte_and_world_cell_word() -> void:
	var ctx: FlowContext = context()
	ctx.state.calendar.year_offset = 255
	ctx.state.calendar.month = 12
	ctx.state.calendar.day = 30
	ctx.state.calendar.tick = 3
	var fleet: Fleet = ctx.state.player_fleet()
	# 选择器1：u16(x/24 + 90*(y/24))；y/24=800 时 72000 回绕为 6464。
	fleet.world_x = 24 * 89 + 23
	fleet.world_y = 24 * 800 + 5
	var names: Array[String] = ["year", "month", "day", "tick", "current_port", "world_cell"]
	var nodes: Dictionary = {}
	for index: int in names.size():
		nodes["n%d" % index] = {
			"op": "assign",
			"target": v("v%d" % index),
			"value": {"kind": "state", "name": names[index]},
			"successors": ["n%d" % (index + 1)] if index + 1 < names.size() else []
		}
	nodes["a"] = {"op": "jump", "successors": ["n0"]}
	var runner: EventRunner = EventRunner.new()
	runner.current_port = -1
	await run(ctx, nodes, runner)
	var values: Array[int] = ctx.state.story.personal_values
	# 89 + 90*800 = 72089，u16 后为 6553；current_port=-1 按 BYTE 读作 255。
	assert_eq(values.slice(0, 6), [255, 12, 30, 3, 255, 6553])
	runner.current_port = 41
	await run(ctx, nodes, runner)
	assert_eq(ctx.state.story.personal_values[4], 41)
	var bad: Dictionary = {
		"a":
		{
			"op": "assign",
			"target": v("v9"),
			"value": {"kind": "state", "name": "weather"},
			"successors": []
		}
	}
	var failed: FlowResult = await run(ctx, bad)
	assert_eq(failed.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.story.personal_values[9], 0)


## ACC-M09-VM-C26
func test_fe_jump_follows_target_and_missing_node_cancels_with_diagnostic() -> void:
	var ctx: FlowContext = context()
	var nodes: Dictionary = {
		"a": {"op": "jump", "successors": ["c"]},
		"b": {"op": "assign", "target": v("v0"), "value": lit(1), "successors": []},
		"c": {"op": "assign", "target": v("v1"), "value": lit(2), "successors": ["missing"]}
	}
	Diagnostics.clear()
	var result: FlowResult = await run(ctx, nodes)
	var path: Array = result.data["path"]
	assert_eq(path, ["a", "c"])
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.story.personal_values[0], 0)
	assert_eq(ctx.state.story.personal_values[1], 2)
	var code: StringName = Diagnostics.history()[-1].code
	assert_eq(code, &"story.node_missing")
	var unknown: Dictionary = {"a": {"op": "teleport", "successors": []}}
	var failed: FlowResult = await run(ctx, unknown)
	assert_eq(failed.kind, FlowResult.Kind.CANCELLED)


## ACC-M09-VM-C27、ACC-M09-VM-C46
func test_c8_appends_without_wait_and_c7_cancel_stops_event_dropping_pending_exits() -> void:
	# C8 只追加文字不消费应答；等待在 C7。C7 取消结束事件，延后的 F0 不提交。
	var ctx: FlowContext = context([{"expect": "show_text:test:line", "cancelled": true}])
	ctx.state.story.personal_phase = 0x0102
	var nodes: Dictionary = {
		"a": {"op": "native", "command": "f0", "args": {}, "successors": ["b"]},
		"b":
		{"op": "native", "command": "c8", "args": {"text_id": "test:line"}, "successors": ["w"]},
		"w": {"op": "native", "command": "c7", "args": {}, "successors": ["c"]},
		"c": {"op": "assign", "target": v("v0"), "value": lit(9), "successors": []}
	}
	var result: FlowResult = await run(ctx, nodes)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	var path: Array = result.data["path"]
	assert_eq(path, ["a", "b", "w"])
	assert_eq(ctx.state.story.personal_phase, 0x0102)
	assert_eq(ctx.state.story.personal_values[0], 0)
	ctx = context([{"expect": "show_text:test:line"}])
	var ok: FlowResult = await run(ctx, nodes)
	assert_eq(ok.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.story.personal_values[0], 9)
	assert_eq(ctx.state.story.personal_phase, 0x0100)
	# C8 后无 C7：不消费任何应答即走完后继。
	var interaction: ScriptedInteraction = ScriptedInteraction.new([], fail_test)
	ctx = _context_for(interaction)
	var no_wait: Dictionary = {
		"b":
		{"op": "native", "command": "c8", "args": {"text_id": "test:line"}, "successors": ["c"]},
		"c": {"op": "assign", "target": v("v0"), "value": lit(7), "successors": []}
	}
	var direct: FlowResult = await _run_from(ctx, no_wait, "b")
	assert_eq(direct.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.story.personal_values[0], 7)
	assert_eq(interaction.appended.size(), 1)
	assert_eq(interaction.remaining(), 0)


func _run_from(ctx: FlowContext, nodes: Dictionary, start: String) -> FlowResult:
	var start_entry: Dictionary = entry()
	start_entry["start"] = start
	return await EventRunner.new().run(ctx, {"nodes": nodes}, start_entry)


## ACC-M09-VM-C30
func test_e9_accept_sets_flag_and_refusal_clears_low_bits_through_target_in_same_byte() -> void:
	for accepted: bool in [true, false]:
		# C8 不等待，E9 直接以同一格式缓冲提问。
		var ctx: FlowContext = context(
			[{"expect": "confirm:test:ask", "choose": 1 if accepted else 0}]
		)
		var vars: StoryVars = bank(ctx)
		for index: int in range(6, 18):
			vars.set_flag("flag_%d" % index, index != 13)
		var nodes: Dictionary = {
			"a":
			{"op": "native", "command": "c8", "args": {"text_id": "test:ask"}, "successors": ["b"]},
			"b": {"op": "native", "command": "e9", "args": {"flag": 13}, "successors": []}
		}
		var result: FlowResult = await run(ctx, nodes)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var expected: Dictionary = {
			6: true, 7: true, 8: true, 12: true, 13: true, 14: true, 15: true, 16: true
		}
		if not accepted:
			# 13 位于第二字节（8..15）：清 8..13，保留 14/15 及相邻字节。
			expected = {
				6: true, 7: true, 8: false, 12: false, 13: false, 14: true, 15: true, 16: true
			}
		for index: int in expected:
			var want: bool = expected[index]
			assert_eq(vars.flag("flag_%d" % index), want, "flag %d" % index)
	# 现代化改动（RC-200，用户 11-03 选 B）：E9 前无格式化文本时问兜底句，照常写旗标。
	var missing: FlowContext = context(
		[{"expect": "confirm:ui:story.confirm_fallback", "choose": 1}]
	)
	var direct: FlowResult = await run(
		missing, {"a": {"op": "native", "command": "e9", "args": {"flag": 1}, "successors": []}}
	)
	assert_eq(direct.kind, FlowResult.Kind.OK, "E9 前无格式化文本时问兜底句")
	assert_true(bank(missing).flag("flag_1"))


## ACC-M09-VM-C31
func test_eb_nonzero_bound_consumes_exactly_one_story_roll_in_unsigned_domain() -> void:
	for bound: int in [1, 6, 41, 65535]:
		var ctx: FlowContext = context()
		ctx.rng.story.seed_state = 0x12345678
		ctx.rng.story.set_trace(true)
		ctx.rng.main.set_trace(true)
		var oracle: GameRng = GameRng.create_story(0x12345678)
		var expected: int = oracle.roll(bound, &"oracle")
		var nodes: Dictionary = {
			"a":
			{
				"op": "native",
				"command": "eb",
				"args": {"destination": v("v7"), "upper_bound": bound},
				"successors": []
			}
		}
		await run(ctx, nodes)
		assert_eq(ctx.state.story.personal_values[7], expected)
		assert_lt(ctx.state.story.personal_values[7], bound)
		assert_eq(ctx.rng.story.trace().size(), 1)
		assert_eq(ctx.rng.story.trace()[0].bound, bound)
		assert_eq(ctx.rng.main.trace().size(), 0, "剧情随机不消费 main")
		assert_eq(ctx.rng.story.seed_state, oracle.seed_state)


## ACC-M09-VM-C35
func test_e4_sets_signed_word_cash_and_e6_negative_wraps_before_cap() -> void:
	# [指令, 原现金, 槽值, 期望]；s16 → u32，再按 600000000 上限。
	var rows: Array = [
		["e4", 5000, 100, 100],
		["e4", 5000, 32767, 32767],
		["e4", 5000, 65535, 600000000],
		["e4", 5000, 0, 0],
		["e6", 10, 65535, 9],
		["e6", 0, 65535, 600000000],
		["e6", 599999999, 1, 600000000],
		["e7", 5, 65535, 0],
	]
	for row: Array in rows:
		var ctx: FlowContext = context()
		ctx.state.player.money = row[1]
		ctx.state.story.personal_values[0] = row[2]
		var nodes: Dictionary = {
			"a": {"op": "native", "command": row[0], "args": {"value": v("v0")}, "successors": []}
		}
		await run(ctx, nodes)
		var money: int = row[3]
		assert_eq(ctx.state.player.money, money, str(row))


## ACC-M09-VM-C03
func test_personal_selector_rejects_chapter_ff_and_disabled_option_but_public_does_not() -> void:
	var candidate: Dictionary = {
		"id": "x",
		"scope": "personal",
		"chapter": 255,
		"section": 0,
		"trigger": {"kind": "sea_day", "params": {}},
		"start": "a"
	}
	var trigger: Dictionary = {"kind": "sea_day", "params": {"voyage_day_low_byte": 1}}
	assert_true(EntrySelector.select([candidate], "personal", 255, 0, trigger).is_empty())
	candidate["chapter"] = 254
	assert_false(EntrySelector.select([candidate], "personal", 254, 0, trigger).is_empty())
	assert_true(EntrySelector.select([candidate], "personal", 254, 0, trigger, false).is_empty())
	var public: Dictionary = candidate.duplicate(true)
	public["scope"] = "public"
	public["chapter"] = 255
	assert_false(EntrySelector.select([public], "public", 255, 0, trigger, false).is_empty())
	# 章或节不同、触发种类不同都不匹配。
	assert_true(EntrySelector.select([public], "public", 255, 1, trigger).is_empty())
	assert_true(
		(
			EntrySelector
			. select([public], "public", 255, 0, {"kind": "battle_before", "params": {}})
			. is_empty()
		)
	)


## ACC-M09-VM-C59
func test_public_diplomacy_cancel_resets_public_phase_and_only_low_three_flag_bits() -> void:
	# dispatch/contracts.json public-cancel-diplomacy：重置公共章/节，AND F8 只清 B16..B18。
	var ctx: FlowContext = context()
	ctx.state.story.public_phase = 0x0305
	ctx.state.story.personal_phase = 0x0102
	ctx.state.story.public_values[5] = 9
	var public: StoryVars = StoryVars.new(ctx.state.story, "public")
	for index: int in range(15, 24):
		public.set_flag("flag_%d" % index, true)
	bank(ctx).set_flag("flag_16", true)
	StoryService.new().reset_battle_diplomacy_story(ctx)
	assert_eq(ctx.state.story.public_phase, 0)
	assert_eq(ctx.state.story.personal_phase, 0x0102)
	assert_eq(ctx.state.story.public_values[5], 9)
	for index: int in range(15, 24):
		assert_eq(public.flag("flag_%d" % index), index < 16 or index > 18, "flag %d" % index)
	assert_true(bank(ctx).flag("flag_16"), "个人 bank 不受影响")
