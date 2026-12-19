# 验收：无（DEC-CREW-RATIO-SLIDER、DEC-FLEET-MENU-SPLIT，玩家反馈第 3 批核心规则与流程回归）
# 1. 水手比例直设（CrewRules.preview_set_ratio / set_ratio）与逐格 adjust_ratio 严格等价且三项和恒为 100%；
# 2. FleetService.set_crew_ratio、CrewAssignFlow.decode_ratio_set / run
#    以及 CrewAssignSpec.ratio_set_answer 与 PubCrewDistributionFlow 直设作答闭环；
# 3. FleetMenuFlow / OrganizationMenuFlow / CommandMenuFlow 拆分后选项、掩码与面板标题保持契约。
extends GutTest

var data: GameData


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())


func _ctx(state: GameState, answers: Array[Dictionary]) -> FlowContext:
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func test_preview_and_set_ratio_match_stepwise_adjust_ratio() -> void:
	var starts: Array = [
		[50, 25, 25],
		[100, 0, 0],
		[0, 100, 0],
		[0, 0, 100],
		[33, 33, 34],
	]
	var targets: Array[int] = [-10, 0, 1, 25, 37, 50, 75, 100, 120]
	for start_raw: Array in starts:
		var start: Array[int] = []
		start.assign(start_raw)
		for selected: int in 3:
			for target: int in targets:
				var ref_inv: ShipInventory = ShipInventory.new()
				ref_inv.sailing_crew_percent = start[0]
				ref_inv.secondary_crew_percent = start[1]
				var clamped: int = clampi(target, 0, 100)
				var delta: int = clamped - start[selected]
				var step_dir: int = 1 if delta > 0 else -1
				for _step: int in absi(delta):
					CrewRules.adjust_ratio(ref_inv, selected, step_dir)
				var expected: Array[int] = CrewRules.ratios(ref_inv)
				var preview: Array[int] = CrewRules.preview_set_ratio(start, selected, target)
				assert_eq(
					preview, expected, "start=%s selected=%d target=%d" % [start, selected, target]
				)
				assert_eq(preview[0] + preview[1] + preview[2], 100, "总和恒为 100%")
				var inv: ShipInventory = ShipInventory.new()
				inv.sailing_crew_percent = start[0]
				inv.secondary_crew_percent = start[1]
				CrewRules.set_ratio(inv, selected, target)
				assert_eq(CrewRules.ratios(inv), expected, "set_ratio 与 preview_set_ratio 一致")


func test_fleet_service_and_crew_assign_flow_direct_ratio_set() -> void:
	var state: GameState = GameState.from_dict(data.initial_state())
	var inv: ShipInventory = ShipRules.inventory(state, 2000)
	inv.sailing_crew_percent = 50
	inv.secondary_crew_percent = 25
	var desc: FleetShip = ShipRules.descriptor(state, 2000)
	var panel: InfoPanelSpec = CrewAssignFlow.ratio_panel(state, desc, [])
	assert_eq(panel.fields.size(), 3)
	for i: int in 3:
		var ratio_base: int = panel.fields[i].get("ratio_set", -1)
		assert_eq(ratio_base, CrewAssignFlow.RATIO_SET_BASE[i])
		assert_false(panel.fields[i].has("set"), "不污染通用 InfoWindow 的 set 字段")
	assert_eq(CrewAssignFlow.decode_ratio_set(CrewAssignFlow.RATIO_SET_BASE[0] + 80), [0, 80])
	assert_eq(CrewAssignFlow.decode_ratio_set(CrewAssignFlow.RATIO_SET_BASE[2] + 0), [2, 0])
	assert_eq(CrewAssignFlow.decode_ratio_set(CrewAssignFlow.RATIO_SET_BASE[1] + 100), [1, 100])
	assert_true(CrewAssignFlow.decode_ratio_set(CrewAssignFlow.RATIO_SET_BASE[0] + 101).is_empty())
	assert_true(CrewAssignFlow.decode_ratio_set(5).is_empty())
	var ctx: FlowContext = _ctx(
		state,
		[
			{"expect": "fleet.crew.ratio", "choose": CrewAssignFlow.RATIO_SET_BASE[0] + 80},
			{"expect": "fleet.crew.ratio", "choose": CrewAssignFlow.RATIO_SET_BASE[2] + 40},
			{"expect": "fleet.crew.ratio", "choose": CrewAssignFlow.RATIO_SET_BASE[1] + 105},
			{"expect": "fleet.crew.ratio", "cancelled": true},
		]
	)
	var fired: Array[StringName] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"fleet.crew_changed":
				fired.append(event.type)
	)
	var res: FlowResult = await CrewAssignFlow.run(ctx, ctx.services.fleet, 2000)
	assert_eq(res.kind, FlowResult.Kind.CANCELLED)
	assert_eq(fired.size(), 2, "两次有效直设各发一次事件，越界值忽略")
	var expected: Array[int] = CrewRules.preview_set_ratio([50, 25, 25], 0, 80)
	expected = CrewRules.preview_set_ratio(expected, 2, 40)
	var after: Array[int] = CrewRules.ratios(inv)
	assert_eq(after, expected)
	assert_eq(after[0] + after[1] + after[2], 100)


func test_pub_crew_distribution_direct_ratio_set_answer() -> void:
	for row: int in 3:
		for percent: int in [0, 35, 100]:
			var code: int = CrewAssignSpec.ratio_set_answer(row, percent)
			assert_eq(CrewAssignSpec.ratio_set_of(code), [row, percent] as Array[int])
			assert_true(CrewAssignSpec.ratio_of(code).is_empty(), "与旧微调编码互斥")
	assert_true(CrewAssignSpec.ratio_set_of(0).is_empty())
	assert_true(CrewAssignSpec.ratio_set_of(-2).is_empty())
	assert_true(CrewAssignSpec.ratio_set_of(-7).is_empty())
	var state: GameState = GameState.from_dict(data.initial_state())
	var desc: FleetShip = ShipRules.descriptor(state, 2000)
	var inv: ShipInventory = ShipRules.inventory(state, 2000)
	desc.crew = 20
	inv.sailing_crew_percent = 50
	inv.secondary_crew_percent = 25
	var ctx: FlowContext = _ctx(
		state,
		[
			{"expect": "pub.crew.assign", "choose": CrewAssignSpec.ratio_set_answer(1, 70)},
			{"expect": "pub.crew.assign", "choose": 25},
		]
	)
	var pool: CrewRules = CrewRules.new(10)
	var ship: Ship = state.ship(2000)
	ship.crew_capacity = 60
	var ship_name: Variant = InformationText.ship_name(ship)
	await PubCrewDistributionFlow._assign(ctx, desc, ship, ship_name, 30, pool)
	var after: Array[int] = CrewRules.ratios(inv)
	assert_eq(after[1], 70)
	assert_eq(after[0] + after[1] + after[2], 100)
	assert_eq(desc.crew, 25, "比例滑条直设后仍可继续确认总人数")
	assert_eq(pool.people, 5)


func test_fleet_menu_split_options_masks_and_panel_headings() -> void:
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = 0
	var ctx: FlowContext = _ctx(state, [])
	var org: MenuSpec = OrganizationMenuFlow.menu(ctx, &"city.sidebar.menu27")
	assert_eq(org.options.size(), 2, "人事仅留船长变更、人事变更")
	assert_eq([org.options[0].value, org.options[1].value], [0, 1])
	var fleet: MenuSpec = FleetMenuFlow.menu(ctx, &"city.sidebar.fleet")
	assert_eq(fleet.options.size(), 5, "舰队收拢五项船只与水手操作")
	for i: int in 5:
		assert_eq(fleet.options[i].value, i)
		assert_true(fleet.options[i].enabled)
	var cmd_port: MenuSpec = CommandMenuFlow.menu(ctx, &"city.sidebar.menu28")
	var port_vals: Array[int] = []
	for opt: MenuOption in cmd_port.options:
		port_vals.append(opt.value)
	assert_eq(port_vals, [4, 5] as Array[int], "港内指令不再含队形变更(3)")
	state.world.current_port_id = -1
	var cmd_sea: MenuSpec = CommandMenuFlow.menu(ctx, &"sea.menu28")
	var sea_vals: Array[int] = []
	for opt: MenuOption in cmd_sea.options:
		sea_vals.append(opt.value)
	assert_eq(sea_vals, [0, 1, 2, 4, 5] as Array[int], "海上指令保留 0..2、4、5，不含 3")
	# 无活动船时舰队菜单五项全灰显。
	for ship_desc: FleetShip in state.player_fleet().ships:
		ship_desc.activity = 0
	var empty_fleet: MenuSpec = FleetMenuFlow.menu(ctx, &"sea.fleet")
	for opt: MenuOption in empty_fleet.options:
		assert_false(opt.enabled, "无活动船时舰队项禁用")
	# 经 FleetMenuFlow 真实入口进队形与水手编组：面板分区名为“舰队”，标题仍取原 0x429 / 0x3ee。
	state.world.current_port_id = 0
	state.player_fleet().ships[0].activity = 1
	var extra_uid: int = ShipRules.acquire(state, data, 0)
	ShipRules.descriptor(state, extra_uid).activity = 1
	var form_ctx: FlowContext = _ctx(
		state,
		[
			{"expect": "city.sidebar.fleet", "choose": FleetMenuFlow.FORMATION},
			{"expect": "city.sidebar.formation.ship", "cancelled": true},
			{"expect": "city.sidebar.fleet", "choose": FleetMenuFlow.CREW},
			{"expect": "fleet.crew.ship", "cancelled": true},
			{"expect": "city.sidebar.fleet", "cancelled": true},
		]
	)
	await FleetMenuFlow.run(form_ctx, &"city.sidebar.fleet")
	var menus: Array[MenuSpec] = (form_ctx.ui._interaction as ScriptedInteraction).menus
	var form_panel: FleetPanelSpec = menus[1] as FleetPanelSpec
	assert_not_null(form_panel)
	assert_eq(form_panel.section.id, &"ui:menu.city.sidebar.fleet")
	assert_eq(form_panel.heading.id, InformationText.menu(0x429).id)
	var crew_panel: FleetPanelSpec = menus[3] as FleetPanelSpec
	assert_not_null(crew_panel)
	assert_eq(crew_panel.section.id, &"ui:menu.city.sidebar.fleet")
	assert_eq(crew_panel.heading.id, InformationText.menu(0x3ee).id)


func test_pub_ratio_slider_wait_rng_matches_arrow() -> void:
	var spec: CrewAssignSpec = CrewAssignSpec.make_assign(TextRef.ui("shipyard.detail_cargo"))
	var results: Array[int] = []
	for answer_val: int in [
		CrewAssignSpec.ratio_answer(0, 1),
		CrewAssignSpec.ratio_set_answer(0, 51),
		20,
	]:
		var rng: RngSet = RngSet.new()
		rng.main = GameRng.create_main(7)
		var scripted: ScriptedInteraction = ScriptedInteraction.new(
			[{"expect": "pub.crew.assign", "choose": answer_val, "wait_units": 3}], fail_test
		)
		var port: UiPort = UiPort.new(scripted, rng)
		await port.choose(spec)
		results.append(rng.main.roll(100, &"test.ratio_wait"))
	assert_eq(results[1], results[0], "滑条直设与微调箭头按同一 panel_polled 合同消费等待随机")
	assert_ne(results[1], results[2], "总人数输入保持免抽，与比例操作分离")


func test_crew_ratio_station_labels_unified_with_pub_assign() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var desc: FleetShip = state.player_fleet().ships[0]
	var panel: InfoPanelSpec = CrewAssignFlow.ratio_panel(state, desc, [])
	var got: Array[String] = []
	for field: Dictionary in panel.fields:
		var label_ref: TextRef = field["label"]
		got.append(text.plain(label_ref))
	var expected: Array[String] = [
		text.plain(TextRef.ui("pub.crew.panel.drive")),
		text.plain(TextRef.ui("pub.crew.panel.lookout")),
		text.plain(TextRef.ui("pub.crew.panel.deck")),
	]
	assert_eq(got, ["驾驶", "瞭望", "甲板"] as Array[String], "舰队水手比例统一为驾驶/瞭望/甲板")
	assert_eq(got, expected, "与酒馆招募右卡三岗位键一致")
	for i: int in 3:
		var arrow_ref: TextRef = ModernUiRefs.resolve(
			TextRef.ui("fleet.ratio_arrow", [i, 1]), state, data
		)
		var station_ref: TextRef = arrow_ref.args[0]
		assert_eq(text.plain(station_ref), expected[i], "比例箭头文案同步使用统一三岗位名")
