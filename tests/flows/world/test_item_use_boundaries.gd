# 需求：REQ-M06-TRADE、REQ-M08-WEATHER
# 验收：ACC-M06-TRADE、ACC-X-STAGED-CANCEL、ACC-X-RNG-BOUND
extends GutTest


class FeedbackInteraction:
	extends ScriptedInteraction
	var at_feedback: Callable

	func show_text(ref: TextRef) -> Choice:
		var answer: Choice = await super.show_text(ref)
		at_feedback.call()
		return answer


# 同一ID重复出现只首次读到装备位；原2E781立即清共享记录。
## ACC-M06-TRADE-C20
func test_duplicate_equipment_id_does_not_override_last_distinct_item() -> void:
	var ctx: FlowContext = _context(_equip_answers(3, _main(0x4848a)))
	ctx.state.party.item_ids.assign([1, 2, 1, 3])
	_set_category(ctx, 1, 0)
	_set_category(ctx, 2, 1)
	_set_category(ctx, 3, 6)
	ctx.state.items[1].equipped = true
	ctx.state.items[2].equipped = true
	ctx.state.items[3].equipped = false
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	await _run(ctx)
	assert_false(ctx.state.items[1].equipped)
	assert_true(ctx.state.items[2].equipped)
	assert_true(ctx.state.items[3].equipped)
	assert_eq(rng.bounds, [])
	var input: ScriptedInteraction = ctx.ui._interaction
	var picker: ItemMenuSpec = input.menus[0]
	assert_eq(picker.options.size(), 4, "选择器不合并重复ID槽")
	assert_eq(picker.options[0].value, 0)
	assert_eq(picker.options[2].value, 2)


# 完整类别8 ID表及默认，类别9 ID放在8类也不能产生应急效果。
## ACC-M06-TRADE-C21
func test_all_aid_ids_and_defaults_preserve_state_without_business_rng() -> void:
	var ctx: FlowContext = _context([])
	ctx.state.calendar.tick = 3
	ctx.state.voyage.rats = true
	ctx.state.voyage.scurvy = true
	ctx.state.voyage.anomaly = 1
	var expected: Dictionary[int, String] = {
		23: _main(0x484bb),
		24: _main(0x484c6),
		25: _main(0x484d5),
		26: _main(0x484c6),
		27: _main(0x484c6),
		28: _main(0x484c6)
	}
	for id: int in [
		23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43
	]:
		_set_category(ctx, id, 8)
		ctx.state.party.item_ids.assign([id])
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		var text_id: String = expected.get(id, "ui:item.refusal")
		var input: ScriptedInteraction = ScriptedInteraction.new(
			_use_answers(0, text_id), fail_test
		)
		ctx.ui = UiPort.new(input, ctx.rng)
		var before: Dictionary = ctx.state.to_dict()
		var result: FlowResult = await _run(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.to_dict(), before, "类别8 ID %d" % id)
		assert_eq(rng.bounds, [])
		assert_eq(input.remaining(), 0)
		if id == 23:
			assert_eq(input.texts[0].args, [1])


# 类别9正常41/42/43及45..49默认，类别8 ID误置9仍默认扣除。
## ACC-M06-TRADE-C22
func test_all_emergency_ids_and_defaults_delete_once() -> void:
	var ctx: FlowContext = _context([])
	var expected: Dictionary[int, String] = {
		41: _main(0x484e9), 42: _main(0x48532), 43: _main(0x48558)
	}
	for id: int in [23, 24, 25, 26, 27, 28, 41, 42, 43, 45, 46, 47, 48, 49]:
		_set_category(ctx, id, 9)
		ctx.state.party.item_ids.assign([-1, id, id])
		ctx.state.voyage.balm_days = 0
		var rng: TestSequenceRng = TestSequenceRng.new([0])
		ctx.rng.main = rng
		var text_id: String = expected.get(id, "ui:item.refusal")
		var answers: Array[Dictionary] = _use_answers(2, text_id)
		if id == 41 or id == 43:
			var key: String = "rats" if id == 41 else "scurvy"
			answers.insert(2, {"expect": "confirm:ui:item.no_target." + key, "choose": 1})
		var input: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
		ctx.ui = UiPort.new(input, ctx.rng)
		var result: FlowResult = await _run(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.party.item_ids, [-1, -1, id])
		assert_eq(ctx.state.voyage.balm_days, 10 if id == 42 else 0)
		assert_eq(rng.bounds, [6] if id == 42 else [])
		assert_eq(input.remaining(), 0)


# 反馈过程中只替换经济写入者，也不能向新状态删槽。
## ACC-X-STAGED-CANCEL-C14
## ACC-X-RNG-BOUND-C05
func test_replacing_economy_writer_during_feedback_stops_deletion() -> void:
	var answers: Array[Dictionary] = _use_answers(0, _main(0x48549))
	var ctx: FlowContext = _context(answers)
	_set_category(ctx, 43, 9)
	ctx.state.party.item_ids.assign([43])
	ctx.state.voyage.scurvy = true
	var replacement: GameState = GameState.from_dict(SyntheticData.state_dict())
	replacement.party.item_ids.assign([43])
	var input: FeedbackInteraction = FeedbackInteraction.new(answers, fail_test)
	input.at_feedback = func() -> void:
		assert_false(ctx.state.voyage.scurvy, "效果已在等待前写入")
		assert_eq(ctx.state.party.item_ids, [43], "等待返回前不能删旧槽")
		ctx.services.economy = EconomyService.new(replacement, ctx.data, ctx.events)
	ctx.ui = UiPort.new(input, ctx.rng)
	var result: FlowResult = await _run(ctx)
	input.at_feedback = Callable()
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ctx.state.party.item_ids, [43])
	assert_eq(replacement.party.item_ids, [43])


# 装备反馈过程中只替换人物写入者，也不能写新人物状态。
## ACC-X-STAGED-CANCEL-C15
func test_replacing_fleet_writer_during_feedback_stops_equipment_write() -> void:
	var answers: Array[Dictionary] = _equip_answers(0, _main(0x4848a))
	var ctx: FlowContext = _context(answers)
	ctx.state.party.item_ids.assign([0])
	var replacement: GameState = GameState.from_dict(SyntheticData.state_dict())
	replacement.party.item_ids.assign([0])
	var input: FeedbackInteraction = FeedbackInteraction.new(answers, fail_test)
	input.at_feedback = func() -> void:
		assert_false(ctx.state.items[0].equipped, "等键返回前尚未装备")
		ctx.services.fleet = FleetService.new(replacement, ctx.data, ctx.events)
	ctx.ui = UiPort.new(input, ctx.rng)
	var result: FlowResult = await _run(ctx)
	input.at_feedback = Callable()
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_false(ctx.state.items[0].equipped)
	assert_false(replacement.items[0].equipped)


func _equip_answers(slot: int, text_id: String) -> Array[Dictionary]:
	return [
		{"expect": "item.pick", "choose": slot},
		{"expect": "item.action", "choose": 0},
		{"expect": "show_text:" + text_id},
		{"expect": "item.pick", "cancelled": true}
	]


func _context(answers: Array[Dictionary]) -> FlowContext:
	Diagnostics.clear()
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _set_category(ctx: FlowContext, item_id: int, category: int) -> void:
	var rows: Array = ctx.data.rows_for_test(&"items")
	var row: Dictionary = rows[item_id]
	row["category"] = category


func _run(ctx: FlowContext) -> FlowResult:
	var world: WorldService = ctx.services.world
	return await world.run_items(ctx)


func _use_answers(slot: int, text_id: String) -> Array[Dictionary]:
	return [
		{"expect": "item.pick", "choose": slot},
		{"expect": "item.action", "choose": 1},
		{"expect": "show_text:" + text_id},
		{"expect": "item.pick", "cancelled": true}
	]


func _main(offset: int) -> String:
	return "dos-zh:MAIN.EXE:byte:%08X" % offset


func test_missing_removal_writer_does_not_apply_cure_or_consume_rng() -> void:
	var ctx: FlowContext = _context([])
	_set_category(ctx, 42, 9)
	ctx.state.party.item_ids.assign([42])
	ctx.state.voyage.anomaly = 1
	ctx.services.economy = null
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var before: Dictionary = ctx.state.to_dict()
	var world: WorldService = ctx.services.world
	var result: FlowResult = await ItemUseFlow._use(ctx, world, ctx.data.item(42))
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(rng.bounds, [])
