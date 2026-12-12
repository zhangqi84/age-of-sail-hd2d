# 验收：无（A2 海上定稿帧 19：补水表——规则层报各船淡水与空位，数量随选船一起交回；补水数值不变）
extends GutTest

var _rows: Array = []


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	_rows = []
	events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == SeaLandingCue.WATER:
				_rows = event.data.get("rows", [])
	)
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func flow_of(ctx: FlowContext) -> LandingFlow:
	var world: WorldService = ctx.services.world
	var flow: LandingFlow = LandingFlow.new(ctx, world, 0, 1)
	flow.spring = true
	return flow


## 数量放在选船回答的 text 里：不再另问数量，补水结果与原来逐船输数相同（19→(1+3)×10）。
func test_amount_given_with_the_ship_skips_the_number_prompt() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:world.message"},
			{"expect": "world.water.ship", "choose": 2000, "text": "3"},
			{"expect": "world.water.ship", "cancelled": true}
		]
	)
	ctx.state.inventories[0].water = 19
	await LandingSupplyFlow.water(flow_of(ctx))
	assert_eq(ctx.state.inventories[0].water, 40)
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)
	assert_eq(ctx.rng.main.trace().size(), 0, "不取随机")


## 选船前报各船现有淡水（按顶栏口径 ÷10）与空位。
func test_rows_report_water_and_space_before_choosing() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:world.message"},
			{"expect": "world.water.ship", "cancelled": true}
		]
	)
	ctx.state.inventories[0].water = 19
	await LandingSupplyFlow.water(flow_of(ctx))
	assert_gt(_rows.size(), 0)
	var first: Dictionary = _rows[0]
	var uid: int = first["uid"]
	var shown: int = first["water"]
	var space: int = first["space"]
	assert_eq(uid, 2000)
	assert_eq(shown, 1)
	var ship: Ship = ctx.state.ship(2000)
	assert_eq(space, IntOps.u16(ship.cargo_capacity - ctx.state.inventories[0].load_cache))


## 超出空位的数量不生效（界面按空位上限给，这里兜底）。
func test_amount_beyond_space_is_ignored() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:world.message"},
			{"expect": "world.water.ship", "choose": 2000, "text": "60000"},
			{"expect": "world.water.ship", "cancelled": true}
		]
	)
	ctx.state.inventories[0].water = 19
	await LandingSupplyFlow.water(flow_of(ctx))
	assert_eq(ctx.state.inventories[0].water, 19)


## “补水”指令（主导 11-21 批，便利功能）：搜索找到泉水后菜单多出“补水”（在“等待”之前），标题事件带 spring；
## 选“补水”直接开补水表，不再重弹 424–426，取水数值同搜索补水、不取随机。没找到泉水前没有这一项。
func test_refill_command_after_spring_found() -> void:
	var menus: Array = []
	var ctx: FlowContext = context(
		[
			{"expect": "world.land", "choose": 2},
			{"expect": "show_text:ui:world.message"},
			{"expect": "world.water.ship", "choose": 2000, "text": "2"},
			{"expect": "world.water.ship", "cancelled": true},
			{"expect": "world.land", "choose": 3},
			{"expect": "world.water.ship", "choose": 2000, "text": "1"},
			{"expect": "world.water.ship", "cancelled": true},
			{"expect": "world.land", "choose": 4}
		]
	)
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == SeaLandingCue.MENU:
				menus.append(event.data.get("spring", false))
	)
	ctx.state.inventories[0].water = 19
	var flow: LandingFlow = flow_of(ctx)
	await flow.menu(false)
	assert_eq(menus, [false, true, true], "找到泉水后标题事件带 spring")
	var interaction: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	assert_eq(interaction.remaining(), 0)
	var lands: Array[MenuSpec] = []
	for menu: MenuSpec in interaction.menus:
		if menu.id == &"world.land":
			lands.append(menu)
	assert_eq(_commands(lands[0]), [&"sail", &"repair", &"search", &"wait"] as Array[StringName])
	assert_eq(
		_commands(lands[1]),
		[&"sail", &"repair", &"search", &"water", &"wait"] as Array[StringName],
		"找到泉水后多出“补水”"
	)
	# 19 → 两次共补 3 桶：(1+2+1)×10。
	assert_eq(ctx.state.inventories[0].water, 40)
	assert_eq(ctx.rng.main.trace().size(), 0, "不取随机")
	assert_true(ctx.state.voyage.anchored, "最后选“等待”")


func _commands(menu: MenuSpec) -> Array[StringName]:
	var result: Array[StringName] = []
	for option: MenuOption in menu.options:
		var command: StringName = option.label.args[0]
		result.append(command)
	return result
