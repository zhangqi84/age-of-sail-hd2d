# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE
# 缺口 #4：设施进门问候还原原版（buildings.md “Executable entry-message mapping”）。
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func _fame(ctx: FlowContext) -> HeroFame:
	for fame: HeroFame in ctx.state.hero_fame:
		if fame.id == ctx.state.player.hero_id:
			return fame
	return null


## RC-244：完工待领才换提示；在造（天数 > 0）和没有订单（255）仍是原版问候。
func test_shipyard_greeting_tells_when_order_is_ready() -> void:
	var ctx: FlowContext = context()
	var port_id: int = ctx.state.ports[0].id
	var port: PortState = ctx.state.port(port_id)
	port.order_days = 0
	assert_eq(FacilityGreeting.of(ctx, &"shipyard", port_id).id, &"ui:shipyard.order_ready")
	assert_ne(FacilityGreeting.of(ctx, &"market", port_id).id, &"ui:shipyard.order_ready")
	for days: int in [3, 255]:
		port.order_days = days
		assert_eq(FacilityGreeting.of(ctx, &"shipyard", port_id).id, FacilityGreeting.IDS[77])


func test_fixed_greetings_follow_original_indices() -> void:
	var ctx: FlowContext = context()
	var expected: Dictionary[StringName, int] = {
		&"shipyard": 77,
		&"harbor": 56,
		&"supply_port": 56,
		&"lodge": 66,
		&"guild": 85,
		&"fortune": 298,
	}
	for facility: StringName in expected:
		assert_eq(FacilityGreeting.code(ctx, facility, 0), expected[facility], facility)
	assert_eq(FacilityGreeting.code(ctx, &"scholar", 0), -1, "收藏家、制图学者另有流程")


func test_market_switches_to_full_name_at_1000_trade_fame() -> void:
	var ctx: FlowContext = context()
	var fame: HeroFame = _fame(ctx)
	fame.trade = 999
	assert_eq(FacilityGreeting.code(ctx, &"market", 0), 0)
	fame.trade = 1000
	var greeting: TextRef = FacilityGreeting.of(ctx, &"market", 0)
	assert_eq(greeting.id, FacilityGreeting.IDS[1])
	assert_eq(greeting.args.size(), 2, "名、姓")


func test_palace_titled_or_invited_commoner() -> void:
	var ctx: FlowContext = context()
	var fame: HeroFame = _fame(ctx)
	fame.rank = 0
	assert_eq(FacilityGreeting.code(ctx, &"palace", 0), 576)
	fame.rank = 2
	var greeting: TextRef = FacilityGreeting.of(ctx, &"palace", 0)
	assert_eq(greeting.id, FacilityGreeting.IDS[444])
	assert_eq(greeting.args.size(), 2, "爵位、姓")


func test_item_shop_secret_hour_and_church_mosque() -> void:
	var ctx: FlowContext = context()
	for tick: int in [5, 6, 8, 9, 30]:
		ctx.state.calendar.tick = tick
		var expected: int = 764 if tick >= 6 and tick < 9 else 235
		assert_eq(FacilityGreeting.code(ctx, &"item_shop", 0), expected, "tick %d" % tick)
	ctx.data.rows_for_test(&"ports")[0]["tileset_id"] = 0
	assert_eq(FacilityGreeting.code(ctx, &"church", 0), 91)
	ctx.data.rows_for_test(&"ports")[0]["tileset_id"] = 2
	assert_eq(FacilityGreeting.code(ctx, &"church", 0), 803)


func test_pub_uses_carlotta_line_only_for_flagged_waitress() -> void:
	var ctx: FlowContext = context()
	for npc: PubNpc in ctx.state.pub_npcs:
		npc.excluded = false
	assert_eq(FacilityGreeting.code(ctx, &"pub", 0), 18)
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.port_id = 0
	npc.eligible = true
	npc.excluded = true
	assert_eq(FacilityGreeting.code(ctx, &"pub", 0), 17)


func test_bank_headquarters_is_original_port_13() -> void:
	var ctx: FlowContext = context()
	var headquarters: int = ctx.data.id_of(&"original:port:13")
	if headquarters >= 0:
		assert_eq(FacilityGreeting.code(ctx, &"bank", headquarters), 97)
	var branch: TextRef = FacilityGreeting.of(ctx, &"bank", ctx.data.id_of(&"original:port:7"))
	assert_eq(branch.id, FacilityGreeting.IDS[98])
	assert_eq(branch.args.size(), 1, "分行带港名")


func test_menu_keeps_greeting_above_and_palace_shows_it_first() -> void:
	var ctx: FlowContext = context()
	await FacilityMenuFlow.run(ctx, &"guild", 0)
	assert_eq(ui.appended.size(), 1, "问候留在菜单上方，不等按键")
	var appended: TextRef = ui.appended[0]
	assert_eq(appended.id, FacilityGreeting.IDS[85])
	assert_eq(ui.menus.size(), 1)
	ctx = context()
	_fame(ctx).rank = 1
	await FacilityMenuFlow.run(ctx, &"palace", 0)
	assert_eq(ui.appended.size(), 0)
	var shown: TextRef = ui.texts[0]
	assert_eq(shown.id, FacilityGreeting.IDS[444], "王宫先说问候再出菜单")
	assert_eq(ui.menus.size(), 1)


func test_harbor_restores_greeting_on_each_menu_but_others_greet_once() -> void:
	var ctx: FlowContext = context()
	ui.choices = [Choice.answer(1), Choice.cancel()]
	await FacilityMenuFlow.run(ctx, &"harbor", 0)
	assert_eq(_count_menus(&"facility.harbor"), 2)
	assert_eq(_count_appended(FacilityGreeting.IDS[56]), 2, "港务所回到菜单时恢复问候")
	ctx = context()
	ui.choices = [Choice.answer(1), Choice.cancel()]
	await FacilityMenuFlow.run(ctx, &"guild", 0)
	assert_eq(_count_menus(&"facility.guild"), 2)
	assert_eq(_count_appended(FacilityGreeting.IDS[85]), 1, "其余设施只在进门时问候")


func _count_menus(id: StringName) -> int:
	var result: int = 0
	for menu: MenuSpec in ui.menus:
		if menu.id == id:
			result += 1
	return result


func _count_appended(id: StringName) -> int:
	var result: int = 0
	for ref: TextRef in ui.appended:
		if ref.id == id:
			result += 1
	return result
