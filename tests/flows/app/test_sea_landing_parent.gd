# 需求：REQ-M05-NAV、REQ-M08-EXPLORE   验收：ACC-M05-SEAMS、ACC-M08-EXPLORE
# 中文3A2B7：登陆菜单39F54返回后直接回航海指令循环，没有独立陆上阶段。
# 旧实现在“等待”后返回CANCELLED，GameFlow按app.phase_unhandled_result踢回标题。
extends GutTest


class QuietWorld:
	extends WorldService

	func run_weather(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()

	func run_sea_step(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()

	func run_after_step(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()


func sea_session(answers: Array[Dictionary]) -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var input: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var session: GameSession = GameSession.new(data, input, EventBus.new())
	assert_true(session.reset_title())
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	state.world.current_port_id = -1
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	tiles[39 * 100 + 40] = 0x59
	tiles[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.data.rows_for_test(&"ports")[1]["world_x"] = 42
	ctx.data.rows_for_test(&"ports")[1]["world_y"] = 40
	state.port_locations[1].known = true
	var world: QuietWorld = QuietWorld.new(state, ctx.data, ctx.events)
	world.sea_origin = Vector2i(29, 29)
	ctx.services.world = world
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	session.from_port = -1
	return session


## ACC-M08-EXPLORE-C38
func test_landing_wait_continues_voyage_instead_of_returning_to_title() -> void:
	var session: GameSession = sea_session(
		[
			{"expect": "sea_input", "action": "menu"},
			{"expect": "sea.29", "choose": 3},
			{"expect": "pick_on_map:voyage.landing", "choose": 0},
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.land", "choose": 3},
			{"expect": "sea_input", "action": "port_call"},
			{"expect": "confirm:ui:voyage.enter_port", "choose": 1}
		]
	)
	Diagnostics.clear()
	var result: FlowResult = await SeaPhaseFlow.run(session)
	var input: ScriptedInteraction = session.interaction
	assert_eq(input.remaining(), 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	var phase: String = result.data.get("phase", "")
	assert_eq(phase, "port")
	assert_eq(session.ctx.state.world.current_port_id, 1)
	var codes: Array[StringName] = []
	for entry: Dictionary in Diagnostics.history():
		var code: StringName = entry["code"]
		codes.append(code)
	assert_does_not_have(codes, &"app.landing_parent_unwired")
