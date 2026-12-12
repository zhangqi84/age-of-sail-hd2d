# 需求：REQ-M05-CITY、REQ-M08-EXPLORE   验收：ACC-M05-CITY、ACC-M08-EXPLORE、ACC-X-SAVE-RECOVER
# #291/#293 共用入口回归；这里只验证入口与原规则组合，不以合成状态冒充自然开局。
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	for resident: Notable in state.notables:
		resident.port_id = 99
		resident.category = 255
	state.notables[0].port_id = 0
	state.notables[0].category = 0
	state.notables[0].contract_condition_4 = false
	state.world.current_port_id = 0
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func show_answer() -> Dictionary:
	return {"expect": "show_text:ui:world.message"}


## ACC-M08-EXPLORE-C29
func test_building_seven_opens_collector_contract_and_reports() -> void:
	var ctx: FlowContext = context(
		[
			show_answer(),
			{"expect": "world.collector", "choose": 0},
			show_answer(),
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			show_answer(),
			{"expect": "world.collector", "choose": 1},
			show_answer(),
			{"expect": "world.discovery.report", "choose": 0},
			show_answer(),
			{"expect": "world.collector", "cancelled": true}
		]
	)
	ctx.data.rows_for_test(&"discoveries")[0]["difficulty"] = 24
	ctx.state.discoveries[0].excluded = false
	ctx.state.discoveries[0].discovered = true
	ctx.state.discoveries[0].reported = false
	await PortFlow.default_facility(ctx, 0, 7)
	assert_true(ctx.state.notables[0].contract_condition_4)
	assert_true(ctx.state.discoveries[0].reported)
	assert_eq(ctx.state.player.money, 16000)
	assert_eq(ctx.rng.main.trace().size(), 0)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)


## ACC-M08-EXPLORE-C31
func test_building_seven_cartographer_contract_accept_and_skill_refusal() -> void:
	for skilled: bool in [false, true]:
		# 中文32AB7：495→技能门（无技能496）→497是否框→500。
		var answers: Array[Dictionary] = [
			{"expect": "world.cartographer", "choose": 0}, show_answer()
		]
		if skilled:
			answers.append({"expect": "confirm:ui:world.confirm", "choose": 1})
		answers.append(show_answer())
		answers.append({"expect": "world.cartographer", "cancelled": true})
		var ctx: FlowContext = context(answers)
		ctx.state.notables[0].category = 1
		ctx.state.person(0).skills.clear()
		if skilled:
			ctx.state.person(0).skills.append("cartography")
		await PortFlow.default_facility(ctx, 0, 7)
		assert_eq(ctx.state.notables[0].contract_condition_4, skilled)
		var input: ScriptedInteraction = ctx.ui._interaction
		assert_eq(input.remaining(), 0)


## ACC-M08-EXPLORE-C04
func test_building_seven_treasure_map_pay_and_refuse() -> void:
	for cash: int in [20000, 20001]:
		var answers: Array[Dictionary] = [
			{"expect": "world.cartographer", "choose": 3},
			{"expect": "confirm:ui:world.confirm", "choose": 1}
		]
		# 付款后786一框，783、纬度、经度、784接成一框。
		for index: int in 2 if cash > 20000 else 1:
			answers.append(show_answer())
		answers.append({"expect": "world.cartographer", "cancelled": true})
		var ctx: FlowContext = context(answers)
		ctx.state.notables[0].category = 1
		ctx.state.party.item_ids.fill(-1)
		ctx.state.party.item_ids[0] = 89
		ctx.state.items[89].rating_or_discovery = 0
		ctx.state.player.money = cash
		await PortFlow.default_facility(ctx, 0, 7)
		assert_eq(ctx.state.player.money, 1 if cash > 20000 else cash)
		assert_eq(ctx.state.party.item_ids[0], 89)
		assert_eq(ctx.rng.main.trace().size(), 2)
		var input: ScriptedInteraction = ctx.ui._interaction
		assert_eq(input.remaining(), 0)


## ACC-M08-EXPLORE-C28
func test_collector_cap_compares_wrapped_sum_signed_not_remaining() -> void:
	var ctx: FlowContext = context(
		[show_answer(), {"expect": "world.discovery.report", "choose": 0}, show_answer()]
	)
	ctx.data.rows_for_test(&"discoveries")[0]["difficulty"] = 1
	ctx.state.discoveries[0].excluded = false
	ctx.state.discoveries[0].discovered = true
	ctx.state.discoveries[0].reported = false
	ctx.state.player.money = 0x7ffffff0
	var world: WorldService = ctx.services.world
	await CollectorFlow.report(WorldDialog.new(ctx, world), ctx.state.notables[0])
	# 中文32845/32849先ADD/ADC，再3284D有符号高字比较；越过s32正界不钳制。
	assert_eq(ctx.state.player.money, 0x800000ea)


## ACC-M08-EXPLORE-C33
func test_cartographer_cap_keeps_signed_remaining_comparison() -> void:
	var ctx: FlowContext = context([show_answer(), show_answer()])
	ctx.state.player.money = 0x7ffffff0
	ctx.state.world.total_charted = 1
	ctx.state.world.unreported_charted = 1
	var world: WorldService = ctx.services.world
	await CartographerFlow.report(WorldDialog.new(ctx, world), ctx.state.notables[0])
	assert_eq(ctx.state.player.money, 600000000)
	assert_eq(ctx.state.world.unreported_charted, 0)


## ACC-M08-EXPLORE-C29
func test_building_seven_missing_resident_shows_933_without_random() -> void:
	var ctx: FlowContext = context([show_answer()])
	ctx.state.notables[0].port_id = 1
	await PortFlow.default_facility(ctx, 0, 7)
	var input: ScriptedInteraction = ctx.ui._interaction
	assert_eq(input.remaining(), 0)
	assert_eq(input.texts[0].args, [933])
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_null(ctx.services.economy.active_facility())


## ACC-M08-EXPLORE-C28、ACC-X-SAVE-RECOVER
func test_joao_real_content_contract_search_report_save_restore() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	if not PackFiles.exists(directory.path_join("manifest.json")):
		pending("真实发现链需要生成数据；设置NEWKOUKAI2_DATA，不以合成内容冒充")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var answers: Array[Dictionary] = [
		show_answer(),
		{"expect": "world.collector", "choose": 0},
		show_answer(),
		{"expect": "confirm:ui:world.confirm", "choose": 1},
		show_answer(),
		{"expect": "world.collector", "cancelled": true},
		show_answer(),
		{"expect": "world.discovery_card"},
		show_answer(),
		{"expect": "world.collector", "choose": 1},
		show_answer(),
		{"expect": "world.discovery.report", "choose": 0},
		show_answer(),
		{"expect": "world.collector", "cancelled": true}
	]
	var input: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	assert_eq(NewGameFlow.commit(session).kind, FlowResult.Kind.OK)
	var ctx: FlowContext = session.ctx
	assert_eq(ctx.state.player.hero_id, data.id_of("original:person:0"))
	# 构造验证边界：固定地点0未发现、清排除位并配置一艘有粮活动船；不改主角能力。
	var port_id: int = data.id_of("original:port:0")
	ctx.state.world.current_port_id = port_id
	# 与正式行动父层一致：先经剧情日入口采用当日；直接调用子设施不会自动做该步骤。
	await ctx.services.story.run_sea_day_entry(ctx)
	var world: WorldService = ctx.services.world
	var site: DiscoveryState = world.discovery(data.id_of("original:discovery:0"))
	site.excluded = false
	site.discovered = false
	site.reported = false
	var ship_record: Dictionary = SyntheticData.record("Ship")
	ship_record.merge({"slot": 0, "uid": 900001, "type_id": 0}, true)
	var inventory_record: Dictionary = SyntheticData.record("ShipInventory")
	inventory_record.merge({"slot": 0, "uid": 900002, "ship_uid": 900001, "food": 100}, true)
	var descriptor: FleetShip = FleetShip.new()
	descriptor.uid = 900003
	descriptor.ship_uid = 900001
	descriptor.ship_link = "ship"
	descriptor.activity = 1
	ship_record["slot"] = ctx.state.ships.size()
	ctx.state.ships.append(Ship.from_dict(ship_record))
	ctx.state.inventories.append(ShipInventory.from_dict(inventory_record))
	ctx.state.player_fleet().ships.append(descriptor)
	ctx.state.meta.next_uid = 900004
	var resident: Notable
	for candidate: Notable in ctx.state.notables:
		if candidate.port_id == port_id:
			resident = candidate
			break
	assert_not_null(resident)
	if resident == null:
		return
	var money: int = ctx.state.player.money
	await PortFlow.default_facility(ctx, port_id, 7)
	assert_true(resident.contract_condition_4)
	var landing: LandingFlow = LandingFlow.new(ctx, world, site.id, 1)
	await landing.search()
	assert_true(site.discovered, "使用真实若昂能力与真实难度，经搜索流程产生发现位")
	await PortFlow.default_facility(ctx, port_id, 7)
	assert_true(site.reported)
	var reward: Vector2i = ExploreRules.report_reward(
		data.discovery(site.id).difficulty, CollectorFlow.coefficient(resident)
	)
	assert_eq(ctx.state.player.money, money + reward.x)
	assert_eq(input.remaining(), 0)
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data)
	session.timestamp_clock = func() -> int: return 1
	assert_eq(SaveEntryFlow.write(session, "slot_01", &"manual", &"port"), OK)
	var expected: Dictionary = ctx.state.to_dict()
	ctx.state.player.money = 1
	var loaded: SaveLoadResult = session.save_store.load("slot_01")
	assert_eq(loaded.error, OK)
	assert_true(SaveEntryFlow.adopt_loaded(session, loaded))
	var restore_verified: bool = EntrySelector._equal(expected, session.ctx.state.to_dict())
	if not restore_verified:
		print(
			(
				"SCHOLAR_RESTORE_DIFF "
				+ JSON.stringify(ScholarScenario.differences(expected, session.ctx.state.to_dict()))
			)
		)
	assert_true(restore_verified, "restore_verified：完整状态（含随机、发现和契约）回读一致")
	assert_eq(session.resume_point, &"port")
