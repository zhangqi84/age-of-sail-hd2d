# 验收：无（RC-431，RC19diag：九州“？”港旁点靠港、开到堺的红锚都没有任何反应）
# 原版邻格里没有已知港时静默返回；长崎、堺在若昂剧本 SNR1 0x571 起被锁住（lookout_excluded、未知），要到 0x2CC1 才放开。
# 现代化差异（DEC-MODERNIZE 交互提示）：邻格里有未知港时说“这个港口情况不明，暂时靠不了港。”；
# 玩家点“靠港”而邻格里一个港都没有时说“附近没有港口。”。规则不变：未知港仍不能入港，不改 known，不取随机；
# 委任或任意点航行到达海面时不提示。航海父流程（SeaPhaseFlow）与靠港服务两层都核。
extends GutTest

const UNKNOWN: String = "show_text:ui:voyage.port_unknown"
const NOTHING: String = "show_text:ui:voyage.no_port_nearby"


class QuietWorld:
	extends WorldService

	func run_weather(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()

	func run_sea_step(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()

	func run_after_step(_ctx: FlowContext) -> FlowResult:
		return FlowResult.make()


## 港 1 在 (42,40)，船在 (40,40)（港在船的 (2,0) 邻格）；known 决定港是否已知。
func sea_session(answers: Array[Dictionary], known: bool) -> GameSession:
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
	tiles[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.data.rows_for_test(&"ports")[1]["world_x"] = 42
	ctx.data.rows_for_test(&"ports")[1]["world_y"] = 40
	for location: PortLocation in state.port_locations:
		location.known = false
	state.port_locations[1].known = known
	state.port_locations[1].lookout_excluded = not known
	var world: QuietWorld = QuietWorld.new(state, ctx.data, ctx.events)
	world.sea_origin = Vector2i(29, 29)
	ctx.services.world = world
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	session.from_port = -1
	return session


## “？”港旁点“靠港”：说靠不了，不入港、不改已知，回到海上照常输入。
func test_command_next_to_unknown_port_explains() -> void:
	var session: GameSession = sea_session(
		[
			{"expect": "sea_input", "action": "port_call"},
			{"expect": UNKNOWN},
			{"expect": "sea_input", "action": "return_title"}
		],
		false
	)
	var seed: int = session.ctx.rng.main.seed_state
	var result: FlowResult = await SeaPhaseFlow.run(session)
	var input: ScriptedInteraction = session.interaction
	assert_eq(input.remaining(), 0, "提示一次后回到海上输入")
	assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)
	assert_eq(session.ctx.state.world.current_port_id, -1, "未知港仍不能入港")
	assert_false(session.ctx.state.port_locations[1].known, "不改已知")
	assert_eq(session.ctx.rng.main.seed_state, seed, "不取随机")


## 周围没有港时点“靠港”：说附近没有港口。
func test_command_with_no_port_nearby_says_so() -> void:
	var session: GameSession = sea_session(
		[
			{"expect": "sea_input", "action": "port_call"},
			{"expect": NOTHING},
			{"expect": "sea_input", "action": "return_title"}
		],
		true
	)
	session.ctx.state.player_fleet().world_x = 20
	session.ctx.state.player_fleet().world_y = 20
	var result: FlowResult = await SeaPhaseFlow.run(session)
	var input: ScriptedInteraction = session.interaction
	assert_eq(input.remaining(), 0)
	assert_eq(result.kind, FlowResult.Kind.RETURN_TO_TITLE)


## 已知港旁点“靠港”：照旧问要不要靠港，不多说话。
func test_command_next_to_known_port_unchanged() -> void:
	var session: GameSession = sea_session(
		[
			{"expect": "sea_input", "action": "port_call"},
			{"expect": "confirm:ui:voyage.enter_port", "choose": 0},
			{"expect": "sea_input", "action": "return_title"}
		],
		true
	)
	await SeaPhaseFlow.run(session)
	var input: ScriptedInteraction = session.interaction
	assert_eq(input.remaining(), 0)
	assert_does_not_have(_texts(input), &"ui:voyage.port_unknown")
	assert_does_not_have(_texts(input), &"ui:voyage.no_port_nearby")


## 委任或任意点航行开到“？”港的红锚（到达时由服务尝试靠港）：同样说靠不了。
func test_arrival_next_to_unknown_port_explains() -> void:
	var session: GameSession = sea_session([{"expect": UNKNOWN}], false)
	var ctx: FlowContext = session.ctx
	assert_eq(await ctx.services.voyage.port_call(ctx), -1)
	var input: ScriptedInteraction = session.interaction
	assert_eq(input.remaining(), 0)


## 任意点航行到达一片海面（周围没港）：不提示，到达即结束照旧安静。
func test_arrival_at_open_sea_stays_quiet() -> void:
	var session: GameSession = sea_session([], true)
	var ctx: FlowContext = session.ctx
	ctx.state.player_fleet().world_x = 20
	ctx.state.player_fleet().world_y = 20
	assert_eq(await ctx.services.voyage.port_call(ctx), -1)
	var input: ScriptedInteraction = session.interaction
	assert_true(input.texts.is_empty(), "没有任何提示")


func _texts(input: ScriptedInteraction) -> Array[StringName]:
	var result: Array[StringName] = []
	for ref: TextRef in input.texts:
		result.append(ref.id)
	return result
