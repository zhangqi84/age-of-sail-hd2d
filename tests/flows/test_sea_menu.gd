# 需求：REQ-M05-NAV   验收：ACC-M05-NAV、ACC-M08-EXPLORE、ACC-X-TIME-SEAM、ACC-M04-RETURN、ACC-M05-SEAMS
extends GutTest

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


## ACC-M04-COST-C15、ACC-M05-NAV-C25
func test_six_chinese_commands_live_gates_and_anchor_toggle() -> void:
	var ctx: FlowContext = context([{"expect": "sea.29", "choose": 1}])
	assert_eq(SeaMenuFlow.options(ctx).size(), 6)
	await SeaMenuFlow.run(ctx, ctx.services.voyage)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(ctx.state.calendar.tick, 0)
	ctx.state.voyage.landing_kind = 1
	var options: Array[MenuOption] = SeaMenuFlow.options(ctx)
	for index: int in 3:
		assert_false(options[index].enabled)
	assert_true(options[3].enabled)
	assert_false(options[4].enabled)
	ctx.state.world.current_port_id = 0
	assert_false(SeaMenuFlow.options(ctx)[3].enabled)


## ACC-M04-RETURN-C09、ACC-X-TIME-SEAM-C11
func test_items_cancel_reopens_menu_then_options_load_skips_tick() -> void:
	var ctx: FlowContext = context(
		[{"expect": "sea.29", "choose": 4}, {"expect": "sea.29", "choose": 5}]
	)
	ctx.state.party.item_ids[0] = 1
	var handlers: Dictionary[StringName,Callable] = {
		&"items":
		func(_ctx: FlowContext) -> FlowResult: return FlowResult.make(FlowResult.Kind.CANCELLED),
		&"options": _load_requested
	}
	var result: FlowResult = await SeaMenuFlow.run(ctx, ctx.services.voyage, handlers)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ctx.state.calendar.tick, 0)
	assert_eq(scripted.remaining(), 0)


## ACC-M05-NAV-C17
func test_auto_port_without_first_mate_does_not_mutate_state_or_rng() -> void:
	# NAV-27：说话者（这里回退到主角，+2F bit08 清）说 856 后返回，不改状态、不抽随机。
	var ctx: FlowContext = context(
		[
			{"expect": "sea.29", "choose": 0},
			{"expect": "show_text:" + AutoPilotFlow.REFUSAL},
		]
	)
	var before: Dictionary = ctx.state.to_dict()
	await SeaMenuFlow.run(ctx, ctx.services.voyage)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)


class QuietWorld:
	extends WorldService

	func run_weather(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()

	func run_sea_step(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()

	func run_after_step(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()


## ACC-X-TIME-SEAM-C10、ACC-M05-SEAMS-C08
func test_landing_wait_returns_landed_after_one_tick_and_reopen_skips_entry_confirm() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "sea_input", "action": "menu"},
			{"expect": "sea.29", "choose": 3},
			{"expect": "pick_on_map:voyage.landing", "choose": 0},
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.land", "choose": 3},
			{"expect": "world.land", "choose": 3}
		]
	)
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	tiles[39 * 100 + 40] = 0x59
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.state.player_fleet().world_x = 40
	ctx.state.player_fleet().world_y = 40
	var world: QuietWorld = QuietWorld.new(ctx.state, ctx.data, ctx.events)
	world.sea_origin = Vector2i(29, 29)
	ctx.services.world = world
	var end: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(end.kind, VoyageEnd.Kind.LANDED)
	assert_eq(ctx.state.calendar.tick, 1)
	assert_eq(ctx.state.voyage.landing_kind, 2)
	assert_true(ctx.state.voyage.anchored)
	await SeaLandingFlow.run(ctx, ctx.services.voyage)
	assert_eq(ctx.state.calendar.tick, 1)
	assert_eq(scripted.remaining(), 0)


## ACC-X-TIME-SEAM-C12、ACC-M05-SEAMS-C08、ACC-M05-SEAMS-C16
func test_landing_picker_cancel_does_not_write_or_take_business_random() -> void:
	var ctx: FlowContext = context([{"expect": "pick_on_map:voyage.landing", "cancelled": true}])
	ctx.data._world_map = WorldMapDef.new(100, 100, [])
	var before: Dictionary = ctx.state.to_dict()
	await SeaLandingFlow.run(ctx, ctx.services.voyage)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(scripted.remaining(), 0)


## A2 海上定稿帧 15（现代化）：选到海面说“从那无法登陆。”后留在选格重选，不推进时钟、不取随机。
func test_landing_on_sea_keeps_picking() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "pick_on_map:voyage.landing", "choose": 0},
			{"expect": "show_text:ui:world.message"},
			{"expect": "pick_on_map:voyage.landing", "cancelled": true}
		]
	)
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.state.player_fleet().world_x = 40
	ctx.state.player_fleet().world_y = 40
	var world: QuietWorld = QuietWorld.new(ctx.state, ctx.data, ctx.events)
	world.sea_origin = Vector2i(29, 29)
	ctx.services.world = world
	var before: Dictionary = ctx.state.to_dict()
	await SeaLandingFlow.run(ctx, ctx.services.voyage)
	assert_eq(ctx.state.to_dict(), before, "不写状态、不推进时钟")
	assert_eq(scripted.remaining(), 0, "说完又回到选格")


func _load_requested(_ctx: FlowContext) -> FlowResult:
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## ACC-M04-RETURN-C08
func test_options_return_to_title_ends_voyage_before_player_step_and_tick() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "sea_input", "action": "menu"},
			{"expect": "sea.29", "choose": 5},
			{"expect": "app.sea_options", "choose": 3},
			{"expect": "confirm:ui:title.return_confirm", "choose": 1}
		],
		fail_test
	)
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = -1
	ctx.state.calendar.tick = 5
	ctx.services.calendar = CalendarService.new(ctx.state)
	var sea: PackedByteArray = []
	sea.resize(10000)
	session.data._world_map = WorldMapDef.new(100, 100, sea)
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.world_x = 40
	fleet.world_y = 40
	var before: Dictionary = fleet.to_dict()
	var end: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, -1)
	assert_eq(end.kind, VoyageEnd.Kind.INTERRUPTED)
	assert_eq(end.flow_result.kind, FlowResult.Kind.RETURN_TO_TITLE)
	assert_eq(end.flow_result.value, 0x88, "中文Options结束沿用G88返回协议")
	assert_eq(ctx.state.calendar.tick, 5, "G非零跳过玩家与父层INC")
	assert_eq(fleet.to_dict(), before)
	assert_eq(input.remaining(), 0)
