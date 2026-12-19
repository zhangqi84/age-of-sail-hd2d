# 验收：无（RC-262 战利品清单，用户 2026-11-10 选 A2；界面收进一屏，俘获与分货规则不变）
# 清单开关打开时：不再单独提示金币，依次总览、俘获、分货、结果；提交走 CaptureFlow.take 与 assign_cargo_pool。
extends GutTest


## 清单交给回调改写并作答；其余提示照录制应答。
class DeskInteraction:
	extends ScriptedInteraction
	var steps: Array[Callable] = []
	var stages: Array[StringName] = []

	func _init(answers: Array[Dictionary], failure: Callable) -> void:
		super._init(answers, failure)

	func loot_desk() -> bool:
		return true

	func choose(menu: MenuSpec) -> Choice:
		var desk: LootDeskSpec = menu as LootDeskSpec
		if desk == null:
			return await super.choose(menu)
		stages.append(desk.stage if desk.ask == null else StringName("ask:" + String(desk.ask.id)))
		if steps.is_empty():
			return Choice.cancel()
		var step: Callable = steps.pop_front()
		var value: int = step.call(desk)
		return Choice.cancel() if value < 0 else Choice.answer(value)


var ui: DeskInteraction


func _session(answers: Array[Dictionary]) -> BattleSession:
	ui = DeskInteraction.new(answers, fail_test)
	var session: BattleSession = CombatFixture.session([], fail_test, ui)
	var enemy: Fleet = session.state.fleet(session.battle.sides[1].fleet_uid)
	enemy.goods_id = 0
	enemy.goods_amount = 100
	enemy.item_ids.clear()
	enemy.money_hundreds = 2
	session.state.person(2).post = Person.Post.UNASSIGNED
	session.state.party.person_ids.assign([0, 2])
	return session


func _goods_row(desk: LootDeskSpec) -> int:
	for index: int in desk.rows.size():
		if desk.rows[index].kind == &"goods":
			return index
	return -1


func _goods_aboard(session: BattleSession, uid: int) -> int:
	var inventory: ShipInventory = ShipRules.inventory(session.state, uid)
	var index: int = inventory.cargo_goods_ids.find(0)
	return inventory.cargo_amounts[index] if index >= 0 else 0


func test_desk_runs_summary_capture_cargo_result_in_order() -> void:
	var session: BattleSession = _session(
		[{"expect": "input_name:dos-zh:MESSAGE.DAT:byte:00003E58", "text": "俘获船"}]
	)
	var flagship: int = session.state.player_fleet().ships[0].ship_uid
	var source: BattleUnit = session.battle.sides[1].units[0]
	session.state.ship(source.ship_uid).crew_capacity = 60
	var before: int = session.services.economy.get_money()
	var seen: Dictionary = {}
	ui.steps = [
		func(desk: LootDeskSpec) -> int:
			assert_null(desk.prize)
			seen["money"] = desk.money
			seen["capture_left"] = desk.capture_left
			seen["targets"] = desk.targets.size()
			seen["pool"] = desk.unassigned()
			return LootDeskSpec.NEXT,
		func(desk: LootDeskSpec) -> int:
			desk.target = source.id()
			return LootDeskSpec.CAPTURE,
		func(desk: LootDeskSpec) -> int:
			seen["ships"] = desk.ships.size()
			desk.selected = _goods_row(desk)
			desk.ship = flagship
			desk.quantity = 5
			return LootDeskSpec.LOAD,
		func(desk: LootDeskSpec) -> int:
			seen["after_load"] = desk.unassigned()
			seen["quantity"] = desk.quantity
			var kinds: int = 0
			for line: LootDeskRow in desk.rows:
				kinds += 1 if line.amount != 0 else 0
			seen["left_kinds"] = kinds
			return LootDeskSpec.FINISH,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.YES,
		func(desk: LootDeskSpec) -> int:
			assert_true(desk.capture_notes.is_empty(), "有水手且未调离岗位时没有提示")
			seen["captured"] = desk.captured.size()
			seen["loaded"] = desk.loaded.duplicate()
			seen["discarded"] = desk.discarded.size()
			var total: int = 0
			for line: LootDeskRow in desk.discarded:
				total += line.amount
			seen["discarded_total"] = total
			return LootDeskSpec.NEXT
	]
	await LootFlow.run(session)
	assert_eq(
		ui.stages,
		(
			[
				&"summary",
				&"capture",
				&"cargo",
				&"cargo",
				&"ask:ui:combat.spoils.cargo_left",
				&"result"
			]
			as Array[StringName]
		)
	)
	assert_eq(ui.texts.size(), 0, "清单打开时金币不再单独提示")
	assert_eq(session.services.economy.get_money(), before + 300)
	var money: int = seen["money"]
	assert_eq(money, 300)
	var capture_left: int = seen["capture_left"]
	assert_eq(capture_left, 1)
	var targets: int = seen["targets"]
	assert_eq(targets, 1)
	var ships: int = seen["ships"]
	assert_eq(ships, 2, "俘获的船随即出现在船队里")
	var quantity: int = seen["quantity"]
	assert_eq(quantity, 0, "装上后数量归零")
	var pool: int = seen["pool"]
	var after_load: int = seen["after_load"]
	assert_eq(after_load, pool - 5)
	assert_eq(_goods_aboard(session, flagship), 5)
	var captured: int = seen["captured"]
	assert_eq(captured, 1)
	var loaded: Array = seen["loaded"]
	assert_eq(loaded.size(), 1)
	if loaded.size() == 1:
		var entry: Array = loaded[0]
		var entry_uid: int = entry[0]
		assert_eq(entry_uid, flagship)
		var entry_amount: int = entry[2]
		assert_eq(entry_amount, 5)
	# 主导 11-10：丢弃要列全余量非 0 的每一样货，总量等于未分配量。
	var discarded: int = seen["discarded"]
	var left_kinds: int = seen["left_kinds"]
	assert_gt(discarded, 1, "货池剩了不止一样")
	assert_eq(discarded, left_kinds, "每样剩货都列在丢弃里")
	var discarded_total: int = seen["discarded_total"]
	assert_eq(discarded_total, pool - 5, "丢弃总量等于没分完的量")
	assert_eq(session.state.player_fleet().ships.size(), 2)


func test_finish_capture_asks_and_negative_quantity_unloads() -> void:
	var session: BattleSession = _session([])
	var flagship: int = session.state.player_fleet().ships[0].ship_uid
	var pools: Array[int] = []
	ui.steps = [
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.NEXT,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.FINISH,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.NO,
		func(_desk: LootDeskSpec) -> int: return -1,
		func(_desk: LootDeskSpec) -> int: return -1,
		func(_desk: LootDeskSpec) -> int: return -1,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.YES,
		func(desk: LootDeskSpec) -> int:
			pools.append(desk.unassigned())
			desk.selected = _goods_row(desk)
			desk.ship = flagship
			desk.quantity = 9999
			return LootDeskSpec.LOAD,
		func(desk: LootDeskSpec) -> int:
			pools.append(desk.unassigned())
			desk.selected = _goods_row(desk)
			desk.quantity = -3
			return LootDeskSpec.LOAD,
		func(desk: LootDeskSpec) -> int:
			pools.append(desk.unassigned())
			return -1,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.YES,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.NEXT
	]
	await LootFlow.run(session)
	var done: StringName = &"ask:ui:combat.spoils.capture_done"
	var left: StringName = &"ask:ui:combat.spoils.cargo_left"
	var expected: Array[StringName] = [&"summary", &"capture", done, &"capture", done, &"capture"]
	expected.append_array([done, &"cargo", &"cargo", &"cargo", left, &"result"])
	assert_eq(ui.stages, expected, "否回到俘获；取消按否；再问一次答是才结束")
	assert_eq(session.state.player_fleet().ships.size(), 1, "放弃俘获不动船队")
	assert_eq(pools.size(), 3)
	if pools.size() == 3:
		var loaded: int = pools[0] - pools[1]
		assert_gt(loaded, 0, "超量按上限装")
		assert_eq(pools[2], pools[1] + 3, "负数卸回货池")
		assert_eq(_goods_aboard(session, flagship), loaded - 3)


## RC-305 方案 B（用户 11-13）：分配台俘获后命名页点“返回”，沿用敌船原名、回到分配台进入下一步，不再问一次。
func test_desk_capture_name_back_keeps_enemy_name_and_continues() -> void:
	var session: BattleSession = _session(
		[{"expect": "input_name:dos-zh:MESSAGE.DAT:byte:00003E58", "cancelled": true}]
	)
	var source: BattleUnit = session.battle.sides[1].units[0]
	session.state.ship(source.ship_uid).custom_name = "敌船原名"
	var seen: Dictionary = {}
	ui.steps = [
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.NEXT,
		func(desk: LootDeskSpec) -> int:
			desk.target = source.id()
			return LootDeskSpec.CAPTURE,
		func(desk: LootDeskSpec) -> int:
			seen["ships"] = desk.ships.size()
			return LootDeskSpec.FINISH,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.YES,
		func(desk: LootDeskSpec) -> int:
			seen["captured"] = desk.captured.size()
			return LootDeskSpec.NEXT
	]
	await LootFlow.run(session)
	assert_eq(ui.remaining(), 0, "命名只问一次，返回即放行")
	assert_eq(ui.stages[0], &"summary")
	assert_eq(ui.stages[1], &"capture")
	assert_eq(ui.stages[-1], &"result", "流程走到收场")
	var ships: int = seen.get("ships", 0)
	assert_eq(ships, 2, "俘获的船已在船队里，分配台进入下一步")
	var captured: FleetShip = ShipSlotRules.at_slot(session.state, 1)
	assert_not_null(captured)
	if captured != null:
		assert_eq(session.state.ship(captured.ship_uid).custom_name, "敌船原名", "沿用敌船原名")


func test_prize_and_captured_crew_and_officer_notes_reach_desk_without_more_dialogue() -> void:
	var session: BattleSession = _session(
		[{"expect": "input_name:dos-zh:MESSAGE.DAT:byte:00003E58", "text": "朝霞号"}]
	)
	var side: BattleSide = DiplomacyFlow.opponent(session)
	var source: BattleUnit = side.units[0]
	session.state.ship(source.ship_uid).crew_capacity = 60
	source.crew = 9
	session.state.fleet(side.fleet_uid).item_ids.assign([68])
	session.ctx.data.rows_for_test(&"items")[68]["name_text_id"] = "fixture:brooch"
	session.state.party.item_ids.assign([-1])
	var officer: Person = session.state.person(2)
	officer.custom_first_name = "马丁"
	officer.post = Person.Post.FIRST_MATE
	var text: TextService = TextService.load_from("res://content/text")
	text.add_pack_texts({"zh_Hans": {"fixture:brooch": "白银胸花"}})
	var notes: Array[TextRef] = []
	ui.steps = [
		func(desk: LootDeskSpec) -> int:
			assert_eq(desk.money, 300)
			assert_not_null(desk.prize)
			if desk.prize != null:
				assert_eq(text.plain(desk.prize), "白银胸花")
			return LootDeskSpec.NEXT,
		func(desk: LootDeskSpec) -> int:
			desk.target = source.id()
			return LootDeskSpec.CAPTURE,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.FINISH,
		func(_desk: LootDeskSpec) -> int: return LootDeskSpec.YES,
		func(desk: LootDeskSpec) -> int:
			notes.assign(desk.capture_notes)
			return LootDeskSpec.NEXT
	]
	await LootFlow.run(session)
	assert_eq(ui.texts.size(), 0)
	assert_eq(session.state.party.item_ids[0], 68)
	var captured: FleetShip = ShipSlotRules.at_slot(session.state, 1)
	assert_eq(captured.crew, 0)
	assert_eq(session.state.ship(captured.ship_uid).custom_name, "朝霞号")
	assert_eq(ShipRules.inventory(session.state, captured.ship_uid).captain_id, officer.id)
	assert_eq(officer.post, Person.Post.CAPTAIN)
	assert_eq(notes.size(), 2)
	if notes.size() == 2:
		assert_eq(notes[0].id, &"ui:combat.loot.no_crew")
		var named: TextRef = notes[0].args[0]
		assert_eq(named.args, [captured.ship_uid])
		assert_eq(notes[1].id, &"ui:combat.loot.reassigned")
		var who: TextRef = notes[1].args[0]
		var post: TextRef = notes[1].args[1]
		var first: String = who.args[0]
		assert_eq(first, "马丁")
		assert_eq(post.id, &"ui:fleet.post")
		assert_eq(post.args, [Person.Post.FIRST_MATE])
		var commanded: TextRef = notes[1].args[2]
		assert_same(commanded, named)
