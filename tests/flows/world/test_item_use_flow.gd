# 需求：REQ-M06-TRADE、REQ-M05-NAV、REQ-M10-COMMAND、REQ-M08-WEATHER
# 验收：ACC-M06-TRADE、ACC-M10-COMMAND、ACC-X-STAGED-CANCEL、ACC-X-RNG-BOUND
extends GutTest


class LoadingInteraction:
	extends ScriptedInteraction
	var context: FlowContext
	var replace_on: StringName

	func choose(menu: MenuSpec) -> Choice:
		if menu.id == replace_on:
			context.state = GameState.from_dict(SyntheticData.state_dict())
			return Choice.cancel()
		return await super.choose(menu)

	func show_text(ref: TextRef) -> Choice:
		if ref.id == replace_on:
			context.state = GameState.from_dict(SyntheticData.state_dict())
			return Choice.answer()
		return await super.show_text(ref)


## ACC-X-STAGED-CANCEL-C10、ACC-X-STAGED-CANCEL-C01
func test_selector_and_action_cancel_preserve_state() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "item.pick", "choose": 0},
			{"expect": "item.action", "cancelled": true},
			{"expect": "item.pick", "cancelled": true}
		]
	)
	ctx.state.party.item_ids.assign([0])
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await _run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.to_dict(), before)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	if input.menus.size() < 2:
		return
	assert_true(input.menus[0] is ItemMenuSpec)
	assert_true(input.menus[1] is ItemMenuSpec)
	var action: ItemMenuSpec = input.menus[1]
	assert_false(action.fields.is_empty())
	assert_eq(input.menus.size(), 3, "选择器/MENU33/选择器；没有独立详情等待")


## ACC-M06-TRADE-C13
func test_emergency_default_deletes_first_matching_id() -> void:
	var ctx: FlowContext = _context(_use_answers(2, "ui:item.refusal"))
	_set_category(ctx, 44, 9)
	ctx.state.party.item_ids.assign([44, -1, 44])
	await _run(ctx)
	assert_eq(ctx.state.party.item_ids, [-1, -1, 44])


## ACC-X-RNG-BOUND-C10、ACC-X-RNG-BOUND-C04
func test_balm_draws_once_with_or_without_storm() -> void:
	for anomaly: int in [0, 1]:
		var offset: int = 0x48519 if anomaly == 1 else 0x48532
		var ctx: FlowContext = _context(_use_answers(0, _main(offset)))
		_set_category(ctx, 42, 9)
		ctx.state.calendar.tick = 12
		ctx.state.voyage.anomaly = anomaly
		ctx.state.party.item_ids.assign([42])
		var rng: TestSequenceRng = TestSequenceRng.new([5])
		ctx.rng.main = rng
		await _run(ctx)
		assert_eq(ctx.state.voyage.anomaly, 0)
		assert_eq(ctx.state.voyage.balm_days, 15)
		assert_eq(rng.bounds, [6])
		assert_eq(rng.tags, [&"world.balm.days"])
		assert_eq(ctx.state.party.item_ids, [-1])


## ACC-M06-TRADE-C14
## ACC-M06-TRADE-C04
func test_two_emergency_items_clear_flags_without_rng() -> void:
	var answers: Array[Dictionary] = _use_answers(0, _main(0x484dc))
	answers.pop_back()
	answers.append_array(_use_answers(1, _main(0x48549)))
	var ctx: FlowContext = _context(answers)
	_set_category(ctx, 41, 9)
	_set_category(ctx, 43, 9)
	ctx.state.party.item_ids.assign([41, 43])
	ctx.state.voyage.rats = true
	ctx.state.voyage.scurvy = true
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	await _run(ctx)
	assert_false(ctx.state.voyage.rats)
	assert_false(ctx.state.voyage.scurvy)
	assert_eq(ctx.state.party.item_ids, [-1, -1])
	assert_eq(rng.bounds, [])


## ACC-M06-TRADE-C15
func test_aids_preserve_state() -> void:
	# 7测量/12地图已按#320实现，见 test_item_measure_map.gd。
	var ctx: FlowContext = _context(_use_answers(0, _main(0x484c6)))
	_set_category(ctx, 24, 8)
	ctx.state.party.item_ids.assign([24])
	var before: Dictionary = ctx.state.to_dict()
	await _run(ctx)
	assert_eq(ctx.state.to_dict(), before)


## ACC-X-STAGED-CANCEL-C11
func test_load_during_action_menu_exits_before_writes() -> void:
	var ctx: FlowContext = _context([{"expect": "item.pick", "choose": 0}])
	ctx.state.party.item_ids.assign([0])
	var old: GameState = ctx.state
	var original: ScriptedInteraction = ctx.ui._interaction
	var input: LoadingInteraction = LoadingInteraction.new(
		[{"expect": "item.pick", "choose": 0}], fail_test
	)
	input.context = ctx
	input.replace_on = &"item.action"
	ctx.ui = UiPort.new(input, ctx.rng)
	var result: FlowResult = await _run(ctx)
	input.context = null
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_false(old.items[0].equipped)
	assert_eq(original.remaining(), 1)


## ACC-M10-COMMAND-C10
func test_battle_items_return_to_same_unit_command() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "battle_input:combat.command", "action": "item"},
			{"expect": "item.pick", "cancelled": true},
			{"expect": "battle_input:combat.command", "action": "wait"},
			{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1}
		],
		fail_test
	)
	session.state.party.item_ids.assign([0])
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var before: Array[int] = [unit.orders, unit.crew, unit.durability, unit.ammunition]
	await PlayerTurnFlow.run(session, unit)
	assert_eq([unit.orders, unit.crew, unit.durability, unit.ammunition], before)
	var input: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(input.remaining(), 0)


## ACC-M06-TRADE-C16
## ACC-M07-SUMMARY-C08
func test_equipment_rebuilds_three_groups_and_clears_invalid_equipped_type() -> void:
	var ctx: FlowContext = _context(_equip_answers(0, _main(0x4848a)))
	ctx.state.party.item_ids.assign([0, 1, 2, 3, 4, 5, 6])
	var categories: Array[int] = [0, 1, 2, 4, 5, 6, 8]
	for identifier: int in categories.size():
		_set_category(ctx, identifier, categories[identifier])
		ctx.state.items[identifier].equipped = identifier != 0
		ctx.state.items[identifier].unresolved_condition_80 = true
	ctx.state.items[37].equipped = true
	await _run(ctx)
	for identifier: int in categories.size():
		assert_eq(ctx.state.items[identifier].equipped, identifier in [0, 4, 5])
		assert_true(ctx.state.items[identifier].unresolved_condition_80)
	assert_true(ctx.state.items[37].equipped, "非随身物不受重建影响")
	assert_eq(ctx.state.party.item_ids, [0, 1, 2, 3, 4, 5, 6])


## ACC-M06-TRADE-C17
## ACC-M07-SUMMARY-C08
func test_unequip_and_rejected_equipment() -> void:
	var ctx: FlowContext = _context(_equip_answers(0, _main(0x4847f)))
	ctx.state.party.item_ids.assign([0, 1])
	ctx.state.items[0].equipped = true
	ctx.state.items[1].equipped = true
	await _run(ctx)
	assert_false(ctx.state.items[0].equipped)
	assert_true(ctx.state.items[1].equipped)
	ctx = _context(_equip_answers(0, _main(0x4846e)))
	_set_category(ctx, 0, 7)
	ctx.state.party.item_ids.assign([0])
	var before: Dictionary = ctx.state.to_dict()
	await _run(ctx)
	assert_eq(ctx.state.to_dict(), before)


## ACC-M06-TRADE-C18
func test_sea_entry_and_empty_item_gates() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "sea.29", "choose": 4},
			{"expect": "item.pick", "cancelled": true},
			{"expect": "sea.29", "cancelled": true}
		]
	)
	ctx.state.voyage.anchored = false
	ctx.state.party.item_ids.assign([0])
	var before: Dictionary = ctx.state.calendar.to_dict()
	var result: FlowResult = await SeaMenuFlow.run(ctx, ctx.services.voyage)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.calendar.to_dict(), before)
	ctx.state.party.item_ids.fill(-1)
	assert_false(SeaMenuFlow.options(ctx)[4].enabled)
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.party.item_ids.fill(-1)
	var options: Array[MenuOption] = CommandRules.options(
		session.battle, session.battle.sides[0].units[0], session.battle.viewport, false
	)
	assert_false(options[6].enabled)


## ACC-X-STAGED-CANCEL-C12、ACC-X-RNG-BOUND-C04
func test_load_during_cure_feedback_preserves_committed_effect_but_stops_deletion() -> void:
	var answers: Array[Dictionary] = _use_answers(0, _main(0x48519))
	var ctx: FlowContext = _context(answers)
	_set_category(ctx, 42, 9)
	ctx.state.party.item_ids.assign([42])
	ctx.state.voyage.anomaly = 1
	ctx.state.calendar.tick = 12
	var old: GameState = ctx.state
	var rng: TestSequenceRng = TestSequenceRng.new([5])
	ctx.rng.main = rng
	var input: LoadingInteraction = LoadingInteraction.new(answers, fail_test)
	input.context = ctx
	input.replace_on = StringName(_main(0x48519))
	ctx.ui = UiPort.new(input, ctx.rng)
	var result: FlowResult = await _run(ctx)
	input.context = null
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(old.voyage.anomaly, 0)
	assert_eq(old.voyage.balm_days, 15)
	assert_eq(old.party.item_ids, [42])
	assert_eq(rng.bounds, [6])


## ACC-X-STAGED-CANCEL-C13
func test_load_during_equip_feedback_stops_equipment_write() -> void:
	var answers: Array[Dictionary] = _equip_answers(0, _main(0x4848a))
	var ctx: FlowContext = _context(answers)
	ctx.state.party.item_ids.assign([0])
	var old: GameState = ctx.state
	var input: LoadingInteraction = LoadingInteraction.new(answers, fail_test)
	input.context = ctx
	input.replace_on = StringName(_main(0x4848a))
	ctx.ui = UiPort.new(input, ctx.rng)
	var result: FlowResult = await _run(ctx)
	input.context = null
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_false(old.items[0].equipped)


## ACC-X-RNG-BOUND-C11
## ACC-X-RNG-BOUND-C01
func test_wait_draws_come_only_from_picker_and_action_menu() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "item.pick", "choose": 0, "wait_units": 2},
			{"expect": "item.action", "choose": 1, "wait_units": 3},
			{"expect": "show_text:" + _main(0x484c6), "wait_units": 7},
			{"expect": "item.pick", "cancelled": true, "wait_units": 1}
		]
	)
	_set_category(ctx, 24, 8)
	ctx.state.party.item_ids.assign([24])
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	await _run(ctx)
	assert_eq(rng.bounds, [100, 100, 100, 100, 100, 100])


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
