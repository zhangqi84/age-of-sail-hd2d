# 需求：REQ-M05-NAV、REQ-M08-EXPLORE   验收：ACC-M05-NAV、ACC-M08-EXPLORE、ACC-X-SAVE-RECOVER
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var raw: PackedByteArray = []
	raw.resize(10000)
	raw[40 * 100 + 42] = 0x74
	data._world_map = WorldMapDef.new(100, 100, raw)
	data.rows_for_test(&"ports")[1]["world_x"] = 42
	data.rows_for_test(&"ports")[1]["world_y"] = 40
	state.port_locations[1].known = true
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## R7:M05-NAV-C36：缺失奖励、错用线性或将post普通槽套双倍均须失败。
func test_arrival_awards_hero_then_roster_square_experience() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	ctx.state.party.days_at_sea = 2
	ctx.state.party.person_ids[0] = 7
	ctx.state.party.person_ids[1] = 3
	for identifier: int in [0, 7, 3]:
		ctx.state.person(identifier).nav_level = 100
		ctx.state.person(identifier).nav_exp = 0
	ctx.state.person(7).post = Person.Post.CAPTAIN
	ctx.state.person(3).post = Person.Post.ADMIRAL
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(ctx.state.person(0).nav_exp, 8)
	assert_eq(ctx.state.person(7).nav_exp, 8)
	assert_eq(ctx.state.person(3).nav_exp, 4)
	assert_eq(ctx.rng.main.trace().size(), 0)


## R7:X-SAVE-RECOVER-C20：模型丢弃地点或服务重建后丢失地点均须失败。
func test_landing_site_round_trip_rebuilds_voyage_context() -> void:
	var ctx: FlowContext = context([])
	var document: Dictionary = ctx.state.to_dict()
	document.voyage["landing_kind"] = 3
	document.voyage["current_landing_site_id"] = 42
	var restored: GameState = GameState.from_dict(document)
	assert_not_null(restored, "现代模型必须接受当前登陆地点")
	if restored == null:
		return
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(restored, 123, &"manual", &"sea")), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	var services: Services = Services.for_state(loaded.state, ctx.data, ctx.events)
	assert_eq(services.voyage.landing_site, 42)
	assert_eq(services.voyage.landing_water, -1, "档里没有水域时不由地点推断")


## R7:X-SAVE-RECOVER-C21：旧档缺字段必须迁移成功且保留kind。
func test_version_two_missing_landing_site_migrates_without_guessing() -> void:
	var ctx: FlowContext = context([])
	ctx.state.voyage.landing_kind = 3
	var document: Dictionary = SaveData.capture(ctx.state, 123, &"manual", &"sea").to_dict()
	document["save_version"] = 2
	var saved_state: Dictionary = document["state"]
	var saved_voyage: Dictionary = saved_state["voyage"]
	saved_voyage.erase("current_landing_site_id")
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	backend.files["slot_01"] = JSON.stringify(document).to_utf8_buffer()
	Diagnostics.clear()
	var loaded: SaveLoadResult = SaveStore.new(backend, ctx.data).load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_eq(loaded.state.voyage.landing_kind, 3)
	var legacy_site: int = loaded.state.voyage.to_dict().get("current_landing_site_id", -1)
	assert_eq(legacy_site, -1)
	assert_true(
		Diagnostics.history().any(
			func(d: Dictionary) -> bool: return d.code == &"voyage.saved_landing_site_legacy"
		)
	)


## R7:M05-NAV-C37：100日主角封顶70、普通名册封顶100，零日不抽签。
func test_arrival_caps_and_zero_days_do_not_draw_when_not_leveling() -> void:
	for days: int in [0, 70, 100, 255]:
		var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
		ctx.state.party.days_at_sea = days
		ctx.state.party.person_ids[0] = 7
		ctx.state.person(7).post = Person.Post.ACCOUNTANT
		for identifier: int in [0, 7]:
			ctx.state.person(identifier).nav_level = 99
			ctx.state.person(identifier).nav_exp = -20000
		assert_eq(await ctx.services.voyage.port_call(ctx), 1)
		var expected: Dictionary = {
			0: [-20000, -20000], 70: [-10200, -15100], 100: [-10200, -10000], 255: [-10200, -10000]
		}
		var hero_expected: int = expected[days][0]
		var mate_expected: int = expected[days][1]
		assert_eq(ctx.state.person(0).nav_exp, hero_expected)
		assert_eq(ctx.state.person(7).nav_exp, mate_expected)
		assert_eq(ctx.rng.main.trace().size(), 0)


## R7:M05-NAV-C38：跨多级只抽7次且主角先于原名册7、3，不按ID排序。
func test_leveling_order_keeps_seven_draws_per_person_even_at_attribute_cap() -> void:
	var answers: Array[Dictionary] = [{"expect": "confirm:ui:voyage.enter_port", "choose": 1}]
	for index: int in 3:
		answers.append({"expect": "show_text:ui:fleet.nav_level_up"})
	var ctx: FlowContext = context(answers)
	ctx.state.party.days_at_sea = 10
	ctx.state.party.person_ids[0] = 7
	ctx.state.party.person_ids[1] = 3
	for identifier: int in [0, 7, 3]:
		var person: Person = ctx.state.person(identifier)
		person.nav_level = 1
		person.nav_exp = 0
		person.post = Person.Post.FIRST_MATE
		person.leadership = 100
		person.seamanship = 100
		person.knowledge = 100
		person.intuition = 100
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(ctx.rng.main.trace().size(), 21)
	var levels: Array[int] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"fleet.level_up":
			levels.append(event.data.id)
	assert_eq(levels, [0, 7, 3])
	assert_eq(ctx.state.person(0).nav_level, 3)
	assert_eq(ctx.state.person(0).nav_exp, 50)


## R7:M05-NAV-C39：已有库存命中移到队首，不因再次入港重新抽船。
func test_arrival_cached_used_stock_moves_to_front_without_random() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	ctx.state.person(0).nav_level = 1
	ctx.state.party.days_at_sea = 0
	ctx.state.used_ship_stock.clear()
	for port: int in [0, 1, 2]:
		var stock: UsedShipStock = UsedShipStock.new()
		stock.id = port
		stock.port_id = port
		stock.ship_type_ids.assign([0, -1, -1, -1, -1])
		ctx.state.used_ship_stock.append(stock)
	var cached: UsedShipStock = ctx.state.used_ship_stock[1]
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_same(ctx.state.used_ship_stock[0], cached)
	assert_eq(cached.ship_type_ids, [0, -1, -1, -1, -1])
	assert_eq(ctx.rng.main.trace().size(), 0)


## R7:M05-NAV-C40（RC-326 改）：普通港 miss 进港即生成，先 3 次本地再 2 次共享（DOS-EN 21159/2118A/211B3）。
func test_arrival_stock_miss_generates_three_local_then_two_shared() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	ctx.state.person(0).nav_level = 1
	ctx.state.person(0).nav_exp = 0
	ctx.state.party.days_at_sea = 0
	ctx.state.used_ship_stock.clear()
	ctx.state.port(1).ship_stock_selector = 0
	ctx.state.port(1).industry = 1000
	ctx.state.port(1).commerce = 0
	ctx.data._facilities["used"] = [{"id": 0, "values": [0, 0, 0, 0, 0, 0, 0, 0]}]
	ctx.data._facilities["shared"] = [
		{"id": 0, "values": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]}
	]
	Diagnostics.clear()
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_eq(ctx.state.used_ship_stock.size(), 1, "进港即进三港缓存")
	assert_eq(ctx.state.used_ship_stock[0].port_id, 1)
	assert_eq(ctx.state.used_ship_stock[0].ship_type_ids, [0, 0, 0, 0, 0])
	var tags: Array[StringName] = []
	for entry: RngTraceEntry in ctx.rng.main.trace():
		tags.append(entry.tag)
	assert_eq(
		tags,
		(
			[
				&"shipyard.local_stock",
				&"shipyard.local_stock",
				&"shipyard.local_stock",
				&"shipyard.shared_stock",
				&"shipyard.shared_stock"
			]
			as Array[StringName]
		),
		"零日奖励不取随机，库存先本地后共享"
	)
	assert_eq(ctx.state.person(0).nav_exp, 0)
	for row: Dictionary in Diagnostics.history():
		var code: StringName = row.code
		assert_ne(code, &"voyage.arrival_stock_adaptation_pending")


## FLEET-13：中文20E14 主语三分支与增量拼接（最后一项不带“、”，全未涨时无第二行）。
func test_port_level_up_text_subject_and_raised_parts() -> void:
	var ctx: FlowContext = context([])
	var state: GameState = ctx.state
	var labels: Array[StringName] = InformationProjection.ABILITY_LABELS
	var text: TextRef = VoyageService.level_up_text(state, 7, false, 7, [1, 0, 2])
	assert_eq(text.id, &"ui:fleet.nav_level_up")
	var subject: TextRef = text.args[0]
	assert_eq(subject.id, InformationText.main(0x479a2).id, "说话者自己升级称“助手”")
	var head: TextRef = text.args[1]
	assert_eq(head.id, InformationText.main(0x479ac).id)
	var first: TextRef = text.args[2]
	assert_eq(first.id, InformationText.main(0x479c2).id)
	var first_label: TextRef = first.args[0]
	assert_eq(first_label.id, labels[0])
	var last: TextRef = text.args[3]
	assert_eq(last.id, labels[2], "最后一项只传标签，“、”由“上升。”盖掉")
	var empty: String = text.args[4]
	assert_eq(empty, "")
	var tail: TextRef = text.args[5]
	assert_eq(tail.id, InformationText.main(0x479c7).id)
	text = VoyageService.level_up_text(state, 0, true, 7, [0, 0, 0])
	var captain: TextRef = text.args[0]
	assert_eq(captain.id, InformationText.main(0x479a7).id, "主角调用称“船长”")
	var rest: Array = text.args.slice(2)
	assert_eq(rest, ["", "", "", ""], "三项都没涨只有第一行")
	text = VoyageService.level_up_text(state, 7, false, -1, [0, 3, 0])
	var named: TextRef = text.args[0]
	var expected: TextRef = InformationText.person_first(state.person(7))
	assert_eq(named.id, expected.id, "其他人用人物名")
	var only: TextRef = text.args[2]
	assert_eq(only.id, labels[1])
