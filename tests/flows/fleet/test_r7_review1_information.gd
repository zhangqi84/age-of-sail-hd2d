# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY、ACC-X-RNG-BOUND
# #325 第一轮评审：情报查看只读，选货必须走到会计建议面板。
extends GutTest


## ACC-M07-SUMMARY-C10：查阅卡片不能触发登陆事件或泄漏宝图content。
func test_discovery_lookup_keeps_events_and_state_unchanged() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	state.discoveries[99].rumor = true
	state.discoveries[99].discovered = true
	state.discoveries[99].content = 4321
	var ui: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.information", "choose": 6},
			{"expect": "fleet.information.discoveries", "choose": 99},
			{"expect": "fleet.information.discovery", "choose": 0},
			{"expect": "fleet.information.discoveries", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true}
		],
		fail_test
	)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var before: Dictionary = state.to_dict()
	await InfoMenuFlow.run(ctx)
	assert_eq(ui.remaining(), 0)
	assert_eq(ui.menus.size(), 5)
	assert_eq(events.history().size(), 0, "只读情报不发送登陆发现事件")
	assert_eq(state.to_dict(), before)
	if ui.menus.size() != 5:
		return
	var card: InfoPanelSpec = ui.menus[2] as InfoPanelSpec
	assert_not_null(card)
	if card == null:
		return
	assert_eq(card.discovery_content, -1, "未使用的宝图content不进入情报卡")
	assert_eq(card.title.id, &"ui:world.discovery_name_unbound")
	assert_eq(card.title.args, [99])
	assert_eq(ui.menus[1].options[0].label.id, card.title.id)
	assert_eq(ui.menus[1].options[0].label.args, card.title.args)


## 选货后按名册发出每名会计建议，面板正文/参数和返回链均核验。
func test_goods_selection_reaches_accountant_advice_panel() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	state.inventories[0].cargo_goods_ids[0] = 0
	state.inventories[0].cargo_amounts[0] = 9
	state.person(0).skills.clear()
	state.party.person_ids.fill(-1)
	state.party.person_ids[0] = 7
	state.party.person_ids[1] = 3
	state.person(7).post = Person.Post.ACCOUNTANT
	state.person(7).skills.clear()
	state.person(7).custom_first_name = "fixture:first-accountant"
	state.person(7).custom_last_name = "fixture:last"
	state.person(3).post = Person.Post.ACCOUNTANT
	state.person(3).skills.assign(["accounting"])
	state.person(3).custom_first_name = "fixture:second-accountant"
	state.person(3).custom_last_name = "fixture:last"
	# 固定合成报价为正，确保唯一访问港3严格胜过初始报价0。
	for port: PortState in state.ports:
		port.specialty_goods_id = -1
		port.trade_region_id = 0
		port.market_rates.fill(50)
	for location: PortLocation in state.port_locations:
		location.visited = false
	state.port_locations[3].visited = true
	state.port_locations[3].custom_name = "fixture:best-port"
	var ui: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.information", "choose": 5},
			{"expect": "fleet.information.goods", "choose": 0},
			{"expect": "fleet.information.advice", "choose": 0, "wait_units": 8},
			{"expect": "fleet.information.advice", "choose": 0},
			{"expect": "fleet.information", "cancelled": true}
		],
		fail_test
	)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var before: Dictionary = state.to_dict()
	var result: FlowResult = await InfoMenuFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ui.remaining(), 0)
	assert_eq(ui.menus.size(), 5)
	assert_eq(state.to_dict(), before, "查看会计建议不取随机、不推进日历或写库存")
	if ui.menus.size() != 5:
		return
	var goods_row: TextRef = ui.menus[1].options[0].label
	assert_eq(goods_row.id, InformationText.message(0x395).id)
	assert_eq(goods_row.args.size(), 2)
	if goods_row.args.size() == 2:
		var goods_name: TextRef = goods_row.args[0]
		assert_not_null(goods_name)
		if goods_name != null:
			assert_eq(goods_name.id, data.goods(0).name.id)
			assert_eq(goods_name.args, [])
		var quantity: int = goods_row.args[1]
		assert_eq(quantity, 9)
	for index: int in 2:
		var panel: InfoPanelSpec = ui.menus[2 + index] as InfoPanelSpec
		assert_not_null(panel)
		if panel == null:
			continue
		assert_eq(panel.title.id, InformationText.message(0x381).id)
		assert_eq(
			panel.title.args,
			[
				"fixture:first-accountant" if index == 0 else "fixture:second-accountant",
				"fixture:last"
			]
		)
		assert_eq(panel.fields.size(), 1)
		if panel.fields.size() != 1:
			continue
		var advice: TextRef = panel.fields[0]["value"]
		var expected: TextRef = InformationText.message(850 if index == 0 else 849)
		assert_eq(advice.id, expected.id)
		assert_eq(advice.args.size(), 1 if index == 0 else 2)
		if advice.args.is_empty():
			continue
		var name: TextRef = advice.args[0]
		assert_not_null(name)
		if name != null:
			assert_eq(name.id, data.goods(0).name.id)
			assert_eq(name.args, [])
		if index == 1 and advice.args.size() == 2:
			var port_name: String = advice.args[1]
			assert_eq(port_name, "fixture:best-port")
