# 需求：REQ-M06-TRADE   验收：ACC-M06-TRADE、ACC-X-STAGED-CANCEL
# M3-C：物品父流程（中文2EC4C）的类别×动作矩阵、分阶段提交与存档续行；合成夹具，不是原机回放。
extends GutTest


class SnapshotInteraction:
	extends ScriptedInteraction
	var context: FlowContext
	var watch: StringName
	var snapshots: Array[Dictionary] = []

	func show_text(ref: TextRef) -> Choice:
		if ref.id == watch:
			snapshots.append(
				{
					"rats": context.state.voyage.rats,
					"items": context.state.party.item_ids.duplicate(),
					"args": ref.args.duplicate()
				}
			)
		return await super.show_text(ref)


## ACC-M06-TRADE-C01
func test_twenty_slot_selector_keeps_slot_values_duplicates_and_last_slot() -> void:
	var ctx: FlowContext = _context(_equip_answers(19, _main(0x4848a)))
	var ids: Array[int] = []
	for slot: int in 19:
		ids.append(slot + 30)
	ids.append(31)
	ctx.state.party.item_ids.assign(ids)
	for slot: int in 20:
		_set_category(ctx, slot + 30, 6 if slot == 1 else 10)
	var spec: ItemMenuSpec = ItemUseFlow.picker(ctx)
	assert_eq(spec.options.size(), 20)
	for slot: int in 20:
		assert_eq(spec.options[slot].value, slot)
		var row: Dictionary = spec.row_metadata[slot]
		var row_slot: int = row["slot"]
		var row_item: int = row["item_id"]
		assert_eq(row_slot, slot)
		assert_eq(row_item, ids[slot])
	await _run(ctx)
	assert_true(ctx.state.items[31].equipped, "末槽19重复ID按槽值选中")
	assert_eq(ctx.state.party.item_ids, ids)
	var empty: FlowContext = _context([{"expect": "item.pick", "cancelled": true}])
	empty.state.party.item_ids.fill(-1)
	assert_eq(ItemUseFlow.picker(empty).options.size(), 0)
	var before: Dictionary = empty.state.to_dict()
	var result: FlowResult = await _run(empty)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(empty.state.to_dict(), before)


## ACC-M06-TRADE-C02
func test_each_category_below_seven_equips_and_unequips_within_its_group() -> void:
	for category: int in 7:
		var answers: Array[Dictionary] = _equip_answers(0, _main(0x4848a))
		answers.pop_back()
		answers.append_array(_equip_answers(0, _main(0x4847f)))
		var ctx: FlowContext = _context(answers)
		_set_category(ctx, 0, category)
		ctx.state.party.item_ids.assign(_bag([0]))
		await _run(ctx)
		assert_false(ctx.state.items[0].equipped, "类别%d再次选择取下" % category)
		ctx = _context(_equip_answers(0, _main(0x4848a)))
		_set_category(ctx, 0, category)
		ctx.state.party.item_ids.assign(_bag([0]))
		await _run(ctx)
		assert_true(ctx.state.items[0].equipped, "类别%d可佩戴" % category)


## ACC-M06-TRADE-C02、ACC-X-STAGED-CANCEL-C02
func test_three_groups_are_exclusive_and_later_cancel_keeps_committed_equipment() -> void:
	var answers: Array[Dictionary] = []
	for slot: int in [0, 1, 2, 3, 4]:
		answers.append({"expect": "item.pick", "choose": slot})
		answers.append({"expect": "item.action", "choose": 0})
		answers.append({"expect": "show_text:" + _main(0x4848a)})
	answers.append({"expect": "item.pick", "choose": 0})
	answers.append({"expect": "item.action", "cancelled": true})
	answers.append({"expect": "item.pick", "cancelled": true})
	var ctx: FlowContext = _context(answers)
	var categories: Array[int] = [0, 3, 4, 5, 6]
	for index: int in categories.size():
		_set_category(ctx, index, categories[index])
	ctx.state.party.item_ids.assign(_bag([0, 1, 2, 3, 4]))
	await _run(ctx)
	var equipped: Array[bool] = []
	for index: int in 5:
		equipped.append(ctx.state.items[index].equipped)
	assert_eq(equipped, [false, true, false, true, true], "每组只留最后佩戴，取消不回退")
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_eq(loaded.to_dict(), ctx.state.to_dict())


## ACC-M06-TRADE-C03
func test_other_categories_refuse_equip_and_non_item_actions_without_writes() -> void:
	for category: int in 16:
		if category < 7:
			continue
		var ctx: FlowContext = _context(_equip_answers(0, _main(0x4846e)))
		_set_category(ctx, 0, category)
		ctx.state.party.item_ids.assign(_bag([0]))
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		var before: Dictionary = ctx.state.to_dict()
		await _run(ctx)
		assert_eq(ctx.state.to_dict(), before, "类别%d佩戴拒绝" % category)
		assert_eq(rng.bounds, [])
	for category: int in [0, 1, 2, 3, 4, 5, 6, 10, 11, 13, 14, 15]:
		var ctx: FlowContext = _context(_use_answers(0, "ui:item.refusal"))
		_set_category(ctx, 0, category)
		ctx.state.party.item_ids.assign(_bag([0]))
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		var before: Dictionary = ctx.state.to_dict()
		await _run(ctx)
		assert_eq(ctx.state.to_dict(), before, "类别%d使用拒绝" % category)
		assert_eq(rng.bounds, [])


## ACC-M06-TRADE-C04、ACC-X-STAGED-CANCEL-C03
func test_failed_emergency_items_still_delete_first_slot_and_cancel_does_not_refund() -> void:
	var cases: Array[Array] = [[41, 0x484e9], [43, 0x48558], [42, 0x48532]]
	for row: Array in cases:
		var identifier: int = row[0]
		var offset: int = row[1]
		var answers: Array[Dictionary] = _use_answers(0, _main(offset))
		if identifier != 42:
			var key: String = "rats" if identifier == 41 else "scurvy"
			answers.insert(2, {"expect": "confirm:ui:item.no_target." + key, "choose": 1})
		var ctx: FlowContext = _context(answers)
		_set_category(ctx, identifier, 9)
		ctx.state.party.item_ids.assign(_bag([identifier, 5, identifier]))
		ctx.state.voyage.rats = false
		ctx.state.voyage.scurvy = false
		ctx.state.voyage.anomaly = 0
		var rng: TestSequenceRng = TestSequenceRng.new([0])
		ctx.rng.main = rng
		await _run(ctx)
		assert_eq(ctx.state.party.item_ids, _bag([-1, 5, identifier]), "ID%d失败仍扣首槽" % identifier)
		assert_eq(rng.bounds, [6] if identifier == 42 else [], "仅香油抽R6")


## RC-218（DEC-MODERNIZE）：没有对应病症时先问，答否不扣道具、不写状态。
func test_declining_no_target_warning_keeps_item() -> void:
	var cases: Array[Array] = [[41, "rats"], [43, "scurvy"]]
	for row: Array in cases:
		var identifier: int = row[0]
		var key: String = row[1]
		var answers: Array[Dictionary] = [
			{"expect": "item.pick", "choose": 0},
			{"expect": "item.action", "choose": 1},
			{"expect": "confirm:ui:item.no_target." + key, "choose": 0},
			{"expect": "item.pick", "cancelled": true}
		]
		var ctx: FlowContext = _context(answers)
		_set_category(ctx, identifier, 9)
		ctx.state.party.item_ids.assign(_bag([identifier, 5]))
		ctx.state.voyage.rats = false
		ctx.state.voyage.scurvy = false
		await _run(ctx)
		assert_eq(ctx.state.party.item_ids, _bag([identifier, 5]), "ID%d答否不扣" % identifier)


## ACC-X-STAGED-CANCEL-C06
func test_cure_commits_before_text_wait_and_deletion_after_it() -> void:
	var answers: Array[Dictionary] = _use_answers(0, _main(0x484dc))
	var ctx: FlowContext = _context([])
	var input: SnapshotInteraction = SnapshotInteraction.new(answers, fail_test)
	input.context = ctx
	input.watch = StringName(_main(0x484dc))
	ctx.ui = UiPort.new(input, ctx.rng)
	_set_category(ctx, 41, 9)
	ctx.state.party.item_ids.assign(_bag([41]))
	ctx.state.voyage.rats = true
	await _run(ctx)
	input.context = null
	assert_eq(input.snapshots.size(), 1)
	var rats: bool = input.snapshots[0]["rats"]
	var carried: Array = input.snapshots[0]["items"]
	assert_false(rats, "效果在文字等待前提交")
	assert_eq(carried, _bag([41]) as Array, "删除在等待返回后")
	assert_eq(ctx.state.party.item_ids, _bag([-1]))
	var watch: FlowContext = _context([])
	var nested: SnapshotInteraction = SnapshotInteraction.new(
		_use_answers(0, "ui:item.concat"), fail_test
	)
	nested.context = watch
	nested.watch = &"ui:item.concat"
	watch.ui = UiPort.new(nested, watch.rng)
	_set_category(watch, 23, 8)
	watch.state.party.item_ids.assign(_bag([23]))
	watch.state.calendar.tick = 4
	var before: Dictionary = watch.state.to_dict()
	await _run(watch)
	nested.context = null
	assert_eq(watch.state.to_dict(), before, "嵌套参数文字不新增提交点")
	var args: Array = nested.snapshots[0]["args"]
	assert_eq(args.size(), 2)


## ACC-M06-TRADE-C06
func test_sea_and_battle_parents_reuse_item_flow_without_time_or_action_cost() -> void:
	var answers: Array[Dictionary] = [{"expect": "sea.29", "choose": 4}]
	answers.append_array(_use_answers(0, _main(0x48549)))
	answers.append({"expect": "sea.29", "cancelled": true})
	var ctx: FlowContext = _context(answers)
	ctx.state.voyage.anchored = false
	_set_category(ctx, 43, 9)
	ctx.state.party.item_ids.assign(_bag([43]))
	ctx.state.voyage.scurvy = true
	var clock: Dictionary = ctx.state.calendar.to_dict()
	await SeaMenuFlow.run(ctx, ctx.services.voyage)
	assert_false(ctx.state.voyage.scurvy)
	assert_eq(ctx.state.party.item_ids, _bag([-1]))
	assert_eq(ctx.state.calendar.to_dict(), clock)
	var battle: Array[Dictionary] = [{"expect": "battle_input:combat.command", "action": "item"}]
	battle.append_array(_use_answers(0, _main(0x48549)))
	battle.append({"expect": "battle_input:combat.command", "action": "wait"})
	battle.append({"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1})
	var session: BattleSession = CombatFixture.session(battle, fail_test)
	_set_category(session.ctx, 43, 9)
	session.state.party.item_ids.assign(_bag([43]))
	session.state.voyage.scurvy = true
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var orders: int = unit.orders
	var tick: Dictionary = session.state.calendar.to_dict()
	await PlayerTurnFlow.run(session, unit)
	assert_false(session.state.voyage.scurvy)
	assert_eq(session.state.party.item_ids, _bag([-1]))
	assert_eq(unit.orders, orders, "用物品后回到同船命令，不消耗行动")
	assert_eq(session.state.calendar.to_dict(), tick)
	assert_eq(session.battle.round_seq, 0)
	assert_eq((session.ctx.ui._interaction as ScriptedInteraction).remaining(), 0)


## ACC-M06-TRADE-C07、ACC-X-STAGED-CANCEL-C26
func test_equipment_and_deletion_survive_save_and_flow_continues_on_loaded_state() -> void:
	var answers: Array[Dictionary] = _equip_answers(0, _main(0x4848a))
	answers.pop_back()
	answers.append_array(_use_answers(1, _main(0x48549)))
	var ctx: FlowContext = _context(answers)
	_set_category(ctx, 0, 0)
	_set_category(ctx, 43, 9)
	ctx.state.party.item_ids.assign(_bag([0, 43, 43]))
	ctx.state.voyage.scurvy = true
	await _run(ctx)
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_eq(loaded.to_dict(), ctx.state.to_dict())
	assert_true(loaded.items[0].equipped)
	assert_eq(loaded.party.item_ids, _bag([0, -1, 43]))
	var resumed: FlowContext = _context(_equip_answers(0, _main(0x4847f)))
	resumed.state = loaded
	resumed.services = Services.for_state(loaded, ctx.data, resumed.events)
	await _run(resumed)
	assert_false(loaded.items[0].equipped)
	assert_eq(loaded.party.item_ids, _bag([0, -1, 43]))


func _bag(prefix: Array[int]) -> Array[int]:
	var result: Array[int] = prefix.duplicate()
	while result.size() < 20:
		result.append(-1)
	return result


func _equip_answers(slot: int, text_id: String) -> Array[Dictionary]:
	return [
		{"expect": "item.pick", "choose": slot},
		{"expect": "item.action", "choose": 0},
		{"expect": "show_text:" + text_id},
		{"expect": "item.pick", "cancelled": true}
	]


func _use_answers(slot: int, text_id: String) -> Array[Dictionary]:
	return [
		{"expect": "item.pick", "choose": slot},
		{"expect": "item.action", "choose": 1},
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


func _main(offset: int) -> String:
	return "dos-zh:MAIN.EXE:byte:%08X" % offset


## A2 城市 15（主导 11-20 定）：白费时的确认卡是带道具图的纯问句卡，默认焦点“否”，图缺时退 image_selector 共用图。
func test_no_target_card_shows_item_picture_and_defaults_to_no() -> void:
	var definition: ItemDef = ItemDef.new({"id": 41, "image_selector": 7})
	var question: TextRef = TextRef.ui("item.no_target.rats", [TextRef.ui("item.name")])
	var card: ConfirmCardSpec = ItemUseFlow.item_card(question, definition)
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(card.ask, question, "只留问句")
	assert_true(card.default_no, "白费的操作默认否")
	assert_eq(card.badge, &"item.id_41")
	assert_eq(card.badge_fallback, &"item.sel_7")
	assert_null(card.footnote, "不写“剩余 N 个”副行")
