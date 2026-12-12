# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data.rows_for_test(&"discoveries")[0]["difficulty"] = 0
	data.rows_for_test(&"discoveries")[0]["category"] = 1
	var state: GameState = GameState.from_dict(data.initial_state())
	state.discoveries[0].excluded = false
	state.discoveries[0].discovered = false
	state.person(0).intuition = 100
	state.person(0).luck = 100
	state.person(0).swordplay = 0
	state.player_fleet().ships[0].crew = 10
	state.inventories[0].food = 20
	state.inventories[0].crew_health = 77
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func landing(ctx: FlowContext, water: int = 1) -> LandingFlow:
	var world: WorldService = ctx.services.world
	return LandingFlow.new(ctx, world, 0, water)


func show_answer() -> Dictionary:
	return {"expect": "show_text:ui:world.message"}


func card_answer() -> Dictionary:
	return {"expect": "world.discovery_card"}


## ACC-M08-EXPLORE-C21
## ACC-M08-EXPLORE-C22
func test_chinese_types_one_and_five_share_casualties_without_extra_random() -> void:
	for category: int in [1, 5]:
		var ctx: FlowContext = context([show_answer(), show_answer(), card_answer()])
		ctx.data.rows_for_test(&"discoveries")[0]["category"] = category
		await landing(ctx).search()
		assert_eq(ctx.state.player_fleet().ships[0].crew, 5)
		assert_eq(ctx.state.inventories[0].crew_health, 77)
		assert_eq(ctx.state.inventories[0].food, 20)
		assert_true(ctx.state.discoveries[0].discovered)
		assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C21
func test_food_gate_precedes_already_discovered_and_strict_threshold() -> void:
	var ctx: FlowContext = context([show_answer()])
	ctx.state.inventories[0].food = 0
	ctx.state.discoveries[0].discovered = true
	await landing(ctx).search()
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.texts[0].args, [428])
	ctx = context([show_answer()])
	ctx.data.rows_for_test(&"discoveries")[0]["difficulty"] = 50
	await landing(ctx).search()
	assert_false(ctx.state.discoveries[0].discovered)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C23
func test_gift_signed_food_gate_word_friendship_and_cancel() -> void:
	var ctx: FlowContext = context(
		[{"expect": "confirm:ui:world.gift_confirm", "choose": 1}, show_answer()]
	)
	var flow: LandingFlow = landing(ctx)
	flow.friendship = 65534
	await flow.gift()
	assert_eq(ctx.state.inventories[0].food, 0)
	assert_eq(flow.friendship, 3)
	assert_eq(ctx.rng.main.trace().size(), 0)
	ctx = context([{"expect": "confirm:ui:world.gift_confirm", "choose": 1}, show_answer()])
	ctx.state.inventories[0].food = 32768
	flow = landing(ctx)
	await flow.gift()
	assert_eq(ctx.state.inventories[0].food, 32768)
	assert_eq(flow.friendship, 0)
	ctx = context([{"expect": "confirm:ui:world.gift_confirm", "cancelled": true}])
	await landing(ctx).gift()
	assert_eq(ctx.state.inventories[0].food, 20)


## RC-280：赠礼确认框原句下写耗粮，数值取规则常量、按顶栏换算（20 → 2）。
func test_gift_confirm_states_food_cost_in_hud_units() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:world.gift_confirm", "cancelled": true}])
	await landing(ctx).gift()
	var ui: ScriptedInteraction = ctx.ui._interaction
	var asked: TextRef = ui.confirm_questions[0] if not ui.confirm_questions.is_empty() else null
	assert_not_null(asked)
	if asked != null:
		var cost: int = asked.args[1]
		assert_eq(cost, SupplyRules.shown(ExploreRules.GIFT_FOOD))
		assert_eq(cost, 2)
		var original: TextRef = asked.args[0]
		assert_eq(original.id, &"ui:world.confirm", "原句照旧")
	assert_eq(ctx.state.inventories[0].food, 20, "取消不扣粮")


## ACC-M08-EXPLORE-C19
## ACC-M08-EXPLORE-C20
func test_entry_decline_has_no_draw_and_accept_wait_has_one_r100() -> void:
	# 村落：“从村落”439 与 440 接成同一是否框。
	var ctx: FlowContext = context([{"expect": "confirm:ui:world.confirm", "choose": 0}])
	var flow: LandingFlow = landing(ctx)
	var result: FlowResult = await flow.run()
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_null(flow.site)
	assert_eq(ctx.rng.main.trace().size(), 0)
	ctx = context(
		[
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.village", "choose": 4}
		]
	)
	flow = landing(ctx)
	result = await flow.run()
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_true(flow.spring)
	assert_eq(ctx.state.voyage.landing_kind, 3)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(ctx.rng.main.trace().size(), 1)
	assert_eq(ctx.rng.main.trace()[0].tag, &"world.landing.spring")


## A2 海上 16、17：登陆菜单每次打开前报村落与友好度（只是表现事件，不取随机）。
func test_menu_cue_reports_village_and_friendship() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.village", "choose": 1},
			{"expect": "confirm:ui:world.gift_confirm", "choose": 1},
			show_answer(),
			{"expect": "world.village", "choose": 4}
		]
	)
	var seen: Array[GameEvent] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == SeaLandingCue.MENU:
				seen.append(event)
	)
	await landing(ctx).run()
	assert_eq(seen.size(), 2)
	var before: int = seen[0].data["friendship"]
	var after: int = seen[1].data["friendship"]
	var village: bool = seen[1].data["village"]
	assert_eq(before, 0)
	assert_eq(after, 5)
	assert_true(village)
	assert_eq(ctx.rng.main.trace().size(), 1, "只有进入时抽泉水那一次")


## ACC-M08-EXPLORE-C25
func test_water_confirmed_zero_discards_fraction_and_cancel_leaves_it() -> void:
	for cancelled: bool in [false, true]:
		var ctx: FlowContext = context(
			[
				show_answer(),
				{"expect": "world.water.ship", "choose": 2000},
				{"expect": "input_number:ui:world.number", "choose": 0, "cancelled": cancelled},
				{"expect": "world.water.ship", "cancelled": true}
			]
		)
		ctx.state.inventories[0].water = 19
		var flow: LandingFlow = landing(ctx)
		flow.spring = true
		await LandingSupplyFlow.water(flow)
		assert_eq(ctx.state.inventories[0].water, 19 if cancelled else 10)
		assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C21
## RC-122 / 中文39C90..39C9F：置已发现位后调399A0弹发现物卡，类别0（财宝音）、普通类别、
## 类别1/5（遭袭结算伤亡后）三条命中路径都弹，卡带地点身份并等确认。
func test_every_hit_path_shows_the_discovery_card_after_marking() -> void:
	var cases: Dictionary = {
		0: [show_answer(), card_answer()],
		4: [show_answer(), card_answer()],
		1: [show_answer(), show_answer(), card_answer()],
		5: [show_answer(), show_answer(), card_answer()],
	}
	for category: int in cases:
		var scripted: Array = cases[category]
		var answers: Array[Dictionary] = []
		answers.assign(scripted)
		var ctx: FlowContext = context(answers)
		ctx.data.rows_for_test(&"discoveries")[0]["category"] = category
		await landing(ctx).search()
		var ui: ScriptedInteraction = ctx.ui._interaction
		assert_eq(ui.remaining(), 0, "类别%d" % category)
		assert_eq(ui.menus.size(), 1, "类别%d" % category)
		var card: InfoPanelSpec = ui.menus[-1] as InfoPanelSpec
		assert_not_null(card, "类别%d" % category)
		if card == null:
			continue
		assert_eq(card.id, &"world.discovery_card")
		assert_eq(card.discovery_id, 0)
		var first: Dictionary = card.fields[0]
		var key: StringName = first.get("key", &"")
		assert_eq(key, &"description")
		assert_true(ctx.state.discoveries[0].discovered)
