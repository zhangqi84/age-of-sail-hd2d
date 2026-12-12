# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
# MOD08:DOS:EXPLORE:RULE:* 的分支与边界补测；期望值取自研究合同与
# exports/world-simulation/dos-v1/explore/{arithmetic-cases,initialization-cases}.json 的手抄向量。
extends GutTest


func _context(answers: Array[Dictionary], draws: Array[int] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	state.party.item_ids.fill(-1)
	for site: DiscoveryState in state.discoveries:
		site.excluded = false
		site.discovered = false
		site.rumor = false
		site.reported = false
		site.content = 0
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	ctx.rng.main = TestSequenceRng.new(draws)
	return ctx


func _sequence(ctx: FlowContext) -> TestSequenceRng:
	return ctx.rng.main as TestSequenceRng


func _interaction(ctx: FlowContext) -> ScriptedInteraction:
	return ctx.ui._interaction


func _world_of(ctx: FlowContext) -> WorldService:
	return ctx.services.world


func _dialog(ctx: FlowContext) -> WorldDialog:
	return WorldDialog.new(ctx, _world_of(ctx))


func _messages(ctx: FlowContext) -> Array[int]:
	var result: Array[int] = []
	for ref: TextRef in _interaction(ctx).texts:
		if ref.id == &"ui:world.message" and not ref.args.is_empty():
			var message: int = ref.args[0]
			result.append(message)
	return result


func _event_types(ctx: FlowContext) -> Array[StringName]:
	var result: Array[StringName] = []
	for event: GameEvent in ctx.events.history():
		result.append(event.type)
	return result


func _show_answer() -> Dictionary:
	return {"expect": "show_text:ui:world.message"}


func _confirm_answer(yes: bool) -> Dictionary:
	return {"expect": "confirm:ui:world.confirm", "choose": 1 if yes else 0}


# ---------- init ----------


## ACC-M08-EXPLORE-C13
func test_init_controlled_rejection_draws_match_research_bookkeeping() -> void:
	# initialization-cases.json：阶段1 [0,0,1..49]，阶段2 [0,50,50,51..59]。
	var draws: Array[int] = [0, 0]
	for index: int in range(1, 50):
		draws.append(index)
	draws.append_array([0, 50, 50] as Array[int])
	for index: int in range(51, 60):
		draws.append(index)
	var ctx: FlowContext = _context([], draws)
	for site: DiscoveryState in ctx.state.discoveries:
		site.rumor = true
	assert_true(ExplorationInit.run(ctx, _world_of(ctx)))
	var rng: TestSequenceRng = _sequence(ctx)
	assert_eq(rng.bounds.size(), 63, "51次阶段1 + 12次阶段2，拒绝也消耗")
	for index: int in rng.bounds.size():
		assert_eq(rng.bounds[index], 98)
		assert_eq(
			rng.tags[index], &"world.init.discovery" if index < 51 else &"world.init.treasure"
		)
	for index: int in 98:
		var site: DiscoveryState = ctx.state.discoveries[index]
		assert_eq(site.excluded, index >= 50, "地点%d" % index)
		assert_true(site.rumor, "保留其他标志位")
		assert_eq(site.content, 90 + index - 50 if index >= 50 and index < 60 else 0)
	for k: int in 10:
		assert_eq(ctx.state.items[80 + k].rating_or_discovery, 50 + k, "地图%d指向地点" % (80 + k))


## ACC-M08-EXPLORE-C15
func test_init_rejects_randomized_template_or_missing_economy_without_draws() -> void:
	for branch: int in 2:
		var ctx: FlowContext = _context([])
		if branch == 0:
			ctx.state.discoveries[97].content = 90
		else:
			ctx.services.economy = null
		var before: Dictionary = ctx.state.to_dict()
		assert_false(ExplorationInit.run(ctx, _world_of(ctx)))
		assert_eq(_sequence(ctx).bounds.size(), 0)
		assert_eq(ctx.state.to_dict(), before)


# ---------- lookout ----------


func _lookout_context(answers: Array[Dictionary], draws: Array[int] = []) -> FlowContext:
	var ctx: FlowContext = _context(answers, draws)
	ctx.state.player_fleet().world_x = 100
	ctx.state.player_fleet().world_y = 100
	ctx.state.person(0).intuition = 0
	for location: PortLocation in ctx.state.port_locations:
		location.known = false
		location.lookout_excluded = true
	for site: DiscoveryState in ctx.state.discoveries:
		site.excluded = true
	return ctx


func _place_port(ctx: FlowContext, port_id: int, pos: Vector2i) -> void:
	ctx.data.rows_for_test(&"ports")[port_id]["world_x"] = pos.x
	ctx.data.rows_for_test(&"ports")[port_id]["world_y"] = pos.y
	ctx.state.port_locations[port_id].lookout_excluded = false


func _place_site(ctx: FlowContext, site_id: int, pos: Vector2i) -> void:
	ctx.data.rows_for_test(&"discoveries")[site_id]["world_x"] = pos.x
	ctx.data.rows_for_test(&"discoveries")[site_id]["world_y"] = pos.y
	ctx.state.discoveries[site_id].excluded = false


## ACC-M08-EXPLORE-C17
func test_lookout_port_found_first_with_economy_fame_log9_and_zero_reward_silent() -> void:
	# 普通港声望=25×经济表+1C；0奖励不显示476；补给港（无经济记录）50；上限50000。
	var rows: Array[Vector3i] = [Vector3i(0, 3, 75), Vector3i(0, 0, 0), Vector3i(120, 0, 50)]
	for row: Vector3i in rows:
		var answers: Array[Dictionary] = []
		if row.z != 0:
			answers.append(_show_answer())
		var ctx: FlowContext = _lookout_context(answers)
		_place_port(ctx, row.x, Vector2i(101, 100))
		_place_site(ctx, 0, Vector2i(100, 100))
		if ctx.state.port(row.x) != null:
			ctx.state.port(row.x).geography_id = row.y
		ctx.state.hero_fame[0].adventure = 49990 if row.z == 75 else 0
		var result: FlowResult = await LookoutFlow.run(ctx, _world_of(ctx), Rect2i(), 0)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_true(ctx.state.port_locations[row.x].known, "港口先于地点扫描")
		assert_false(ctx.state.discoveries[0].rumor, "一次只处理首个发现")
		var expected_fame: int = 50000 if row.z == 75 else row.z
		assert_eq(ctx.state.hero_fame[0].adventure, expected_fame)
		assert_eq(_messages(ctx), [476] as Array[int] if row.z != 0 else [] as Array[int])
		var logged: bool = false
		for event: GameEvent in ctx.events.history():
			if event.type == &"world.port_discovered":
				logged = event.data.get("log_type", -1) == 9
		assert_true(logged, "港口发现写日志类型9")
		# #321 中文36321：持久日志type9，+4为港口。
		assert_eq(ctx.state.voyage_log.size(), 1)
		var entry: VoyageLogEntry = ctx.state.voyage_log[0]
		assert_eq([entry.kind, entry.subject] as Array[int], [9, row.x] as Array[int])
		assert_eq(_sequence(ctx).bounds.size(), 0, "近框不取随机")


## ACC-M08-EXPLORE-C17
func test_lookout_uses_highest_party_intuition_and_skips_known_or_flagged_entries() -> void:
	var ctx: FlowContext = _lookout_context([_show_answer()], [199])
	# 已知港/排除港、已有传闻或排除的地点都跳过，不取随机。
	_place_port(ctx, 0, Vector2i(105, 100))
	ctx.state.port_locations[0].known = true
	_place_site(ctx, 0, Vector2i(105, 100))
	ctx.state.discoveries[0].rumor = true
	_place_site(ctx, 1, Vector2i(105, 100))
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).intuition = 200
	var result: FlowResult = await LookoutFlow.run(ctx, _world_of(ctx), Rect2i(96, 96, 24, 24), 7)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(_sequence(ctx).bounds, [200] as Array[int], "仅首个合格远候选取R200")
	assert_true(ctx.state.discoveries[1].rumor, "R200=199<船员最高直觉200")
	assert_false(ctx.state.discoveries[1].discovered, "瞭望只置40，不置20")
	assert_eq(ctx.state.hero_fame[0].adventure, 50)


## ACC-M08-EXPLORE-C18
func test_lookout_in_port_scans_nothing() -> void:
	var ctx: FlowContext = _lookout_context([])
	ctx.state.world.current_port_id = 0
	_place_site(ctx, 0, Vector2i(100, 100))
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await LookoutFlow.run(ctx, _world_of(ctx), Rect2i(), 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(_sequence(ctx).bounds.size(), 0)


# ---------- landing / menus ----------


func _landing_context(answers: Array[Dictionary], draws: Array[int] = []) -> FlowContext:
	var ctx: FlowContext = _context(answers, draws)
	ctx.state.person(0).luck = 50
	ctx.state.inventories[0].food = 100
	return ctx


## ACC-M08-EXPLORE-C19
func test_open_land_shows_only_440_and_spring_uses_luck_times_water_against_r100() -> void:
	# 地点0带80（排除）→开放陆地：无439；W=0时luck×0>R100恒假。
	for water: int in [0, 1]:
		var ctx: FlowContext = _landing_context(
			[_confirm_answer(true), {"expect": "world.land", "choose": 3}], [49]
		)
		ctx.state.discoveries[0].excluded = true
		var flow: LandingFlow = LandingFlow.new(ctx, _world_of(ctx), 0, water)
		var result: FlowResult = await flow.run()
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(_messages(ctx), [] as Array[int], "开放陆地不显示439")
		assert_eq(flow.spring, water == 1, "luck50×W > R100=49")
		assert_eq(_sequence(ctx).bounds, [100] as Array[int])
		assert_eq(_sequence(ctx).tags[0], &"world.landing.spring")


## ACC-M08-EXPLORE-C19
func test_reentry_skips_confirmation_rerolls_spring_and_resets_friendship() -> void:
	var ctx: FlowContext = _landing_context([{"expect": "world.village", "choose": 4}], [50])
	var flow: LandingFlow = LandingFlow.new(ctx, _world_of(ctx), 0, 1)
	flow.friendship = 77
	flow.spring = true
	var result: FlowResult = await flow.run(false)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(flow.friendship, 0)
	assert_false(flow.spring, "luck50×1 > R100=50 为假")
	assert_eq(_sequence(ctx).bounds, [100] as Array[int])
	assert_eq(_messages(ctx), [] as Array[int])


## ACC-M08-EXPLORE-C20
func test_land_menu_four_commands_noncancellable_sail_no_then_yes() -> void:
	var ctx: FlowContext = _landing_context(
		[
			{"expect": "world.land", "cancelled": true},
			{"expect": "world.land", "choose": 0},
			_confirm_answer(false),
			{"expect": "world.land", "choose": 0},
			_confirm_answer(true)
		]
	)
	ctx.state.voyage.anchored = true
	var calendar: Dictionary = ctx.state.calendar.to_dict()
	var flow: LandingFlow = LandingFlow.new(ctx, _world_of(ctx), -1, 1)
	var result: FlowResult = await flow.menu(false)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var menu: MenuSpec = _interaction(ctx).menus[0]
	assert_false(menu.cancellable)
	var commands: Array[StringName] = []
	for option: MenuOption in menu.options:
		var command: StringName = option.label.args[0]
		commands.append(command)
	assert_eq(commands, [&"sail", &"repair", &"search", &"wait"] as Array[StringName])
	assert_false(ctx.state.voyage.anchored, "确认离开清锚定")
	assert_eq(_interaction(ctx).menus.size(), 3, "否→回菜单；宿主取消不退出")
	assert_eq(ctx.state.calendar.to_dict(), calendar, "命令不推进模拟时钟")
	assert_eq(_sequence(ctx).bounds.size(), 0)


## ACC-M08-EXPLORE-C20
func test_wait_sets_landing_kind_by_village_and_water_and_keeps_clock() -> void:
	# 村落→3（原AND7F OR38），陆地W>=1→1（OR2800），W=0→2（OR3000）。
	var rows: Array[Vector3i] = [Vector3i(1, 1, 3), Vector3i(0, 1, 1), Vector3i(0, 0, 2)]
	for row: Vector3i in rows:
		var village: bool = row.x == 1
		var ctx: FlowContext = _landing_context(
			[
				{
					"expect": "world.village" if village else "world.land",
					"choose": 4 if village else 3
				}
			]
		)
		ctx.state.voyage.auto_navigation = true
		var calendar: Dictionary = ctx.state.calendar.to_dict()
		var flow: LandingFlow = LandingFlow.new(ctx, _world_of(ctx), 0, row.y)
		await flow.menu(village)
		assert_eq(ctx.state.voyage.landing_kind, row.z)
		assert_true(ctx.state.voyage.anchored)
		assert_false(ctx.state.voyage.auto_navigation)
		assert_eq(ctx.state.calendar.to_dict(), calendar)
		if village:
			assert_eq(_interaction(ctx).menus[0].options.size(), 5)


# ---------- search / crew ----------


## ACC-M08-EXPLORE-C21
func test_search_type0_chest_before_431_other_types_431_and_no_rewards_or_draws() -> void:
	for category: int in [0, 2, 3, 4, 6, 7]:
		var ctx: FlowContext = _landing_context(
			[_show_answer(), {"expect": "world.discovery_card"}]
		)
		ctx.data.rows_for_test(&"discoveries")[0]["category"] = category
		ctx.data.rows_for_test(&"discoveries")[0]["difficulty"] = 0
		ctx.state.person(0).intuition = 0
		ctx.state.person(0).luck = 7
		ctx.state.player.money = 1234
		var crew: int = ctx.state.player_fleet().ships[0].crew
		await LandingFlow.new(ctx, _world_of(ctx), 0, 1).search()
		assert_eq(_messages(ctx), [431] as Array[int], "类型%d" % category)
		assert_true(ctx.state.discoveries[0].discovered)
		var types: Array[StringName] = _event_types(ctx)
		var card: int = types.find(&"world.discovery_card")
		assert_gt(card, types.find(&"world.discovered"), "发现位先于卡片")
		assert_eq(types.has(&"world.discovery_chest"), category == 0)
		# NAV-12：发现事件带图片 ID（DiscoveryDef.picture_id）。
		var picture: StringName = ctx.data.discovery(0).picture_id
		assert_ne(picture, &"")
		for event: GameEvent in ctx.events.history():
			if String(event.type).begins_with("world.discover"):
				var got: StringName = StringName(str(event.data.get("picture_id", "")))
				assert_eq(got, picture, String(event.type))
		assert_eq(ctx.state.player.money, 1234)
		assert_eq(ctx.state.inventories[0].food, 100)
		assert_eq(ctx.state.hero_fame[0].adventure, 0)
		assert_eq(ctx.state.player_fleet().ships[0].crew, crew)
		assert_eq(_sequence(ctx).bounds.size(), 0, "中文搜索无R16")


## ACC-M08-EXPLORE-C21
func test_search_threshold_strict_with_u8_wrapped_friendship_vectors() -> void:
	# arithmetic-cases.json thresholds：base50（智力100、运气100）+u8(friendship)，u8截断。
	var friendships: PackedInt32Array = [0, 5, 60, 205, 206, 255, 256, 65535]
	var thresholds: PackedInt32Array = [50, 55, 110, 255, 0, 49, 50, 49]
	for index: int in friendships.size():
		assert_eq(ExploreRules.search_score(100, 100, friendships[index]), thresholds[index])
	# 等于难度不通过（strict_equal_pass=false）：显示429，不置发现位。
	var ctx: FlowContext = _landing_context([_show_answer()])
	ctx.data.rows_for_test(&"discoveries")[0]["difficulty"] = 49
	ctx.state.person(0).intuition = 100
	ctx.state.person(0).luck = 100
	var flow: LandingFlow = LandingFlow.new(ctx, _world_of(ctx), 0, 1)
	flow.friendship = 255
	await flow.search()
	assert_eq(_messages(ctx), [429] as Array[int])
	assert_false(ctx.state.discoveries[0].discovered)


## ACC-M08-EXPLORE-C22
func test_crew_loss_signed_low16_product_vectors_from_research() -> void:
	# arithmetic-cases.json crew：p=50时656人乘积回绕为−32736，损失−327，船员增至983。
	var crews: PackedInt32Array = [0, 1, 2, 50, 500, 655, 656, 1000]
	var expected: Dictionary = {
		0: [0, 1, 2, 50, 500, 655, 656, 1000],
		1: [0, 1, 2, 50, 495, 649, 650, 990],
		25: [0, 1, 2, 38, 375, 492, 492, 750],
		50: [0, 1, 1, 25, 250, 328, 983, 1155]
	}
	for percent: int in expected:
		var rows: Array = expected[percent]
		for index: int in crews.size():
			var after: int = rows[index]
			assert_eq(SeaEventRules.crew_after(crews[index], percent), after)


## ACC-M08-EXPLORE-C22
func test_type_one_zero_loss_still_shows_427_with_total_zero() -> void:
	# 剑术100、战斗等级25 → 百分比0；中文39AFF对非零模式仍显示427且参数0，无“至少1人”。
	var ctx: FlowContext = _landing_context(
		[_show_answer(), _show_answer(), {"expect": "world.discovery_card"}]
	)
	ctx.data.rows_for_test(&"discoveries")[0]["category"] = 5
	ctx.data.rows_for_test(&"discoveries")[0]["difficulty"] = 0
	ctx.state.person(0).swordplay = 100
	ctx.state.person(0).battle_level = 25
	ctx.state.player_fleet().ships[0].crew = 3
	await LandingFlow.new(ctx, _world_of(ctx), 0, 1).search()
	assert_eq(_messages(ctx), [430, 427] as Array[int])
	assert_eq(_interaction(ctx).texts[1].args, [427, 0])
	assert_eq(ctx.state.player_fleet().ships[0].crew, 3)


# ---------- plunder ----------


## ACC-M08-EXPLORE-C24
func test_plunder_r4_zero_counterattack_then_charm_luck_and_food_amount() -> void:
	var ctx: FlowContext = _landing_context(
		[
			_confirm_answer(true),
			_show_answer(),
			_show_answer(),
			_show_answer(),
			{"expect": "world.cargo.ship", "cancelled": true},
			_confirm_answer(true)
		],
		[3, 0]
	)
	ctx.state.person(0).swordplay = 0
	ctx.state.person(0).battle_level = 0
	ctx.state.person(0).charm = 51
	ctx.state.person(0).luck = 1
	ctx.state.player_fleet().ships[0].crew = 10
	var flow: LandingFlow = LandingFlow.new(ctx, _world_of(ctx), 0, 1)
	flow.friendship = 40
	await flow.plunder()
	assert_eq(_sequence(ctx).bounds, [5, 4] as Array[int])
	assert_eq(_messages(ctx), [437, 438, 427] as Array[int])
	assert_eq(_interaction(ctx).texts[0].args, [437, 50], "(R5+2)×10桶")
	assert_eq(ctx.state.player_fleet().ships[0].crew, 5, "伤亡50%")
	assert_eq(ctx.state.person(0).charm, 50)
	assert_eq(ctx.state.person(0).luck, 0)
	assert_eq(flow.friendship, 0)


## ACC-M08-EXPLORE-C24
func test_plunder_charm_full_byte_domain_matches_unsigned_min_formula() -> void:
	# 手算：Charm −= min_u16(2, (Charm−50)&FFFF)，结果取低8位；无50下限。
	for charm: int in 256:
		var expected: int = (charm - mini(2, (charm - 50) & 0xffff)) & 0xff
		assert_eq(ExploreRules.plunder_charm(charm), expected, "charm=%d" % charm)
	assert_eq(ExploreRules.plunder_charm(2), 0)
	assert_eq(ExploreRules.plunder_charm(255), 253)


# ---------- water / repair ----------


## ACC-M08-EXPLORE-C25
func test_water_w0_decline_dry_spring_and_zero_capacity_branches() -> void:
	# W=0拒绝424：无写；W=0接受但无泉：425；有泉但容量0：422后回选船。
	var ctx: FlowContext = _landing_context([_confirm_answer(false)])
	var flow: LandingFlow = LandingFlow.new(ctx, _world_of(ctx), -1, 0)
	flow.spring = true
	await LandingSupplyFlow.water(flow)
	assert_eq(_messages(ctx), [] as Array[int])
	ctx = _landing_context([_confirm_answer(true), _show_answer()])
	flow = LandingFlow.new(ctx, _world_of(ctx), -1, 0)
	flow.spring = false
	await LandingSupplyFlow.water(flow)
	assert_eq(_messages(ctx), [425] as Array[int])
	ctx = _landing_context(
		[
			_show_answer(),
			{"expect": "world.water.ship", "choose": 2000},
			_show_answer(),
			{"expect": "world.water.ship", "cancelled": true}
		]
	)
	# 可用容量=船型容量−当前载重（MOD07 getter）；令二者相等得到0。
	ctx.state.inventories[0].water = 37
	ctx.services.fleet.refresh_weather_loads()
	ctx.state.ship(2000).cargo_capacity = ctx.state.inventories[0].load_cache
	flow = LandingFlow.new(ctx, _world_of(ctx), -1, 1)
	flow.spring = true
	await LandingSupplyFlow.water(flow)
	assert_eq(_messages(ctx), [426, 422] as Array[int])
	assert_eq(ctx.state.inventories[0].water, 37)
	assert_eq(_sequence(ctx).bounds.size(), 0)


## ACC-M08-EXPLORE-C27
func test_repair_all_full_no_lumber_and_component_full_messages() -> void:
	# 418全满；419总木材0；420所选部件缺0。均不写入、回选船器。
	for branch: int in 3:
		var answers: Array[Dictionary] = [{"expect": "world.repair.ship", "choose": 2000}]
		if branch == 2:
			answers.append({"expect": "world.repair.component", "choose": 0})
		answers.append(_show_answer())
		answers.append({"expect": "world.repair.ship", "cancelled": true})
		var ctx: FlowContext = _landing_context(answers)
		var desc: FleetShip = ctx.state.player_fleet().ships[0]
		var model: ShipTypeDef = ctx.data.ship_type(ctx.state.ship(2000).type_id)
		desc.max_durability = 50
		desc.durability = 50
		desc.rudder = model.base_rudder
		desc.sails = model.base_sails
		ctx.state.inventories[0].materials = 0 if branch == 1 else 3
		if branch != 0:
			desc.sails = model.base_sails - 1
		var flow: LandingFlow = LandingFlow.new(ctx, _world_of(ctx), -1, 1)
		await LandingSupplyFlow.repair(flow)
		assert_eq(_messages(ctx), [[418, 419, 420][branch]] as Array[int])
		assert_eq(ctx.state.inventories[0].materials, 0 if branch == 1 else 3)
		assert_eq(desc.max_durability, 50)
