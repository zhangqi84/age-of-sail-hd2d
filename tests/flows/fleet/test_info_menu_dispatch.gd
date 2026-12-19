# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY、ACC-X-STAGED-CANCEL
# 中文 MENU26 25DC3/25E98 十项分派（docs/validation/m5-a-research.md“十项全量结论”）。
extends GutTest


func _context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var wind: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/navigation/wind.json")
	)
	assert_true(data._load_navigation(wind))
	var definition: Dictionary = data.rows_for_test(&"ship_types")[0]
	definition.merge({"min_crew": 10, "capacity": 100, "wind_matrix_column": 0}, true)
	var guns: Array[Dictionary] = []
	for index: int in 8:
		guns.append({"id": index, "cargo_weight": 0})
	data._facilities["guns"] = guns
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	var fame: HeroFame = HeroFame.new()
	fame.id = state.player.hero_id
	fame.relations.assign([100, 100, 100, 100, 100, 100])
	state.hero_fame.assign([fame])
	var inventory: ShipInventory = state.inventories[0]
	inventory.cargo_goods_ids.assign([0, -1, -1, -1, -1])
	inventory.cargo_amounts.assign([5, 0, 0, 0, 0])
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M07-SUMMARY-C09
func test_menu26_entries_zero_to_five_dispatch_in_original_order() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "fleet.information", "choose": 0},
			{"expect": "fleet.information.fleet", "choose": 0},
			{"expect": "fleet.information", "choose": 1},
			{"expect": "fleet.information.ships", "choose": 2000},
			{"expect": "fleet.information.ship", "choose": 0},
			{"expect": "fleet.information.ships", "cancelled": true},
			{"expect": "fleet.information", "choose": 2},
			{"expect": "fleet.information.people", "cancelled": true},
			{"expect": "fleet.information", "choose": 3},
			{"expect": "fleet.information.lord", "choose": 0},
			{"expect": "fleet.information", "choose": 4},
			{"expect": "fleet.information.ships", "choose": 2000},
			{"expect": "fleet.information.cargo", "choose": 0},
			{"expect": "fleet.information.ships", "cancelled": true},
			{"expect": "fleet.information", "choose": 5},
			{"expect": "fleet.information.goods", "cancelled": true},
			{"expect": "fleet.information", "choose": 9},
			{"expect": "fleet.information", "choose": 9},
			{"expect": "fleet.information", "cancelled": true}
		]
	)
	ctx.state.world.total_charted = 0
	ctx.rng.main.set_trace(true)
	var before: Dictionary = ctx.state.to_dict()
	Diagnostics.clear()
	var result: FlowResult = await InfoMenuFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	var root: MenuSpec = ui.menus[0]
	var offsets: Array[int] = [0x37c, 0x387, 0x390, 0x399, 0x3a2, 0x3ab, 0x3b6, 0x3c1, 0x3c8, 0x3d1]
	assert_eq(root.options.size(), 11, "原版十项之后加“当前委托”（B1）")
	assert_eq(root.options[10].value, InfoMenuFlow.CURRENT_TASK)
	assert_eq(root.options[10].label.id, &"ui:info.current_task")
	for index: int in offsets.size():
		var option: MenuOption = root.options[index]
		assert_eq(option.value, index)
		assert_eq(option.label.id, InformationText.menu(offsets[index]).id)
	# 中文25DC3..25E76：有船有货时0..5可用；测绘0禁7、日志空禁8、海上禁9（海港地图）。
	for index: int in 6:
		assert_true(root.options[index].enabled, "第%d项可用" % index)
	assert_false(root.options[7].enabled, "测绘总数为0时航海图禁用")
	assert_false(root.options[8].enabled)
	assert_false(root.options[9].enabled, "海上禁用海港地图")
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ctx.rng.main.trace().size(), 0)
	var warnings: Array = Diagnostics.history().filter(
		func(d: Dictionary) -> bool: return d.code == &"fleet.info_window_unwired"
	)
	assert_eq(warnings.size(), 0, "禁用项被选中（如键盘越过）也不进入，不再诊断")


## ACC-M07-SUMMARY-C10
func test_menu26_port_gate_empty_lists_and_cancel_keep_state_and_time() -> void:
	# 10-21 产品决定港内开放：海图禁用；不在城里（无行走状态）时海港地图仍说“暂未开放”。
	var ctx: FlowContext = _context(
		[
			{"expect": "fleet.information", "choose": 7},
			{"expect": "fleet.information", "choose": 9},
			{"expect": "show_text:ui:information.harbor_map_unavailable", "choose": 0},
			{"expect": "fleet.information", "cancelled": true}
		]
	)
	ctx.state.world.current_port_id = 0
	var result: FlowResult = await InfoMenuFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var port_ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(port_ui.remaining(), 0, "海图禁用，选中直接回菜单")
	var port_menu: MenuSpec = port_ui.menus[0]
	assert_false(port_menu.options[InfoMenuFlow.PORT_CHART].enabled)
	assert_true(port_menu.options[InfoMenuFlow.HARBOR_MAP].enabled)
	ctx = _context(
		[
			{"expect": "fleet.information", "choose": 1},
			{"expect": "fleet.information", "choose": 4},
			{"expect": "fleet.information", "choose": 2},
			{"expect": "fleet.information.people", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true}
		]
	)
	ctx.state.player_fleet().ships[0].activity = 2
	ctx.rng.main.set_trace(true)
	var before: Dictionary = ctx.state.to_dict()
	var calendar: Dictionary = ctx.state.calendar.to_dict()
	result = await InfoMenuFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0, "无有效船时舰船、积载两项禁用，选中也直接回MENU26")
	# 中文25DE3..25DEC：无有效船槽时[A14C]|=33h，禁用0、1、4、5。
	var root: MenuSpec = ui.menus[0]
	for index: int in [0, 1, 4, 5]:
		assert_false(root.options[index].enabled, "第%d项禁用" % index)
	assert_true(root.options[2].enabled)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ctx.state.calendar.to_dict(), calendar)
	assert_eq(ctx.rng.main.trace().size(), 0)


## 海港地图（现代化改动，11-03 用户定）：港内城里选第 9 项发 world.harbor_map 并等关掉；不写状态、不推进时间、不抽随机。
func test_harbor_map_emits_event_and_waits_without_writes() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "fleet.information", "choose": 9},
			{"expect": "continue"},
			{"expect": "fleet.information", "cancelled": true}
		]
	)
	ctx.state.world.current_port_id = 0
	var map: CityMapDef = CityMapDef.new()
	map.tiles.resize(map.width * map.height)
	map.tiles.fill(0)
	map.collision_meta.assign([0, 1, 2, 3])
	map.doors.assign([{"building_id": 3, "x": 40, "y": 40}])
	ctx.services.city._walk = CityWalkRules.enter(map, 0)
	ctx.rng.main.set_trace(true)
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await InfoMenuFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	var seen: Array[Dictionary] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"world.harbor_map":
			seen.append(event.data)
	assert_eq(seen.size(), 1)
	var port_id: int = seen[0]["port_id"]
	assert_eq(port_id, 0)
	assert_eq(ctx.state.to_dict(), before, "只读")
	assert_eq(ctx.rng.main.trace().size(), 0, "不抽随机")
	# A2 城市 07：头一次照常落第一行；关掉海港地图重建情报菜单时焦点回到“海港地图”那一行。
	assert_eq(ui.menus[0].initial_focus, -1)
	assert_eq(ui.menus[1].initial_focus, InfoMenuFlow.HARBOR_MAP)


## UX-027：单次通知包含主线与委托，无目标时纯文本保持兼容。
func test_current_goal_combines_story_and_task() -> void:
	for with_story: bool in [true, false]:
		var expected: String = "ui:goal.info.story" if with_story else "ui:task.current.none"
		var ctx: FlowContext = _context(
			[
				{"expect": "fleet.information", "choose": InfoMenuFlow.CURRENT_TASK},
				{"expect": "show_text:" + expected},
				{"expect": "fleet.information", "cancelled": true}
			]
		)
		var phase: String = OpeningGoal.phase_text(ctx.state.story.personal_phase)
		StoryGoal.goals = {}
		if with_story:
			# 夹具在海上；“出航”一条在海上不显示（RC-399 复测），改用“进任意港”
			StoryGoal.goals = {ctx.state.player.hero_id: [{"phase": phase, "text": "any_port"}]}
		OpeningGoal.goals = {}
		await InfoMenuFlow.run(ctx)
		StoryGoal.goals = StoryGoal.GOALS
		OpeningGoal.goals = OpeningGoal.GOALS
		var ui: ScriptedInteraction = ctx.ui._interaction
		assert_eq(ui.texts.size(), 1)
		assert_eq(String(ui.texts[0].id), expected)
		if with_story:
			var summary: TextRef = ui.texts[0].args[1]
			assert_eq(summary.id, &"ui:task.current.none")
			var story: TextRef = ui.texts[0].args[0]
			assert_eq(story.id, &"ui:goal.story.any_port", "小卡写剧情下一站")


func test_person_switch_returns_to_last_viewed_row() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "fleet.information", "choose": 2},
			{"expect": "fleet.information.people", "choose": 0},
			{"expect": "fleet.information.person", "choose": InfoPanelSpec.NEXT},
			{"expect": "fleet.information.person", "cancelled": true},
			{"expect": "fleet.information.people", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true},
		]
	)
	ctx.state.party.person_ids.assign([1])
	await InfoMenuFlow.run(ctx)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	assert_true((ui.menus[2] as InfoPanelSpec).can_switch)
	assert_eq(ui.menus[4].initial_focus, 1)
