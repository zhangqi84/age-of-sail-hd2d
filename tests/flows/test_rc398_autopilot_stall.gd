# 验收：无（RC-398，RCW-0234 RC18：多瑙河东向返航，船在弯前反复转向不前，时日食水白耗、无提示）
# 现代化差异（DEC-AUTOPILOT-FAIL-STOP 延伸）：自动航行整格连续不动超过预算，先从当前格重算一次局部航点；
# 重算后仍不动就停船提示。手动航行贴岸滑行不受影响；检测与重算都不取随机。
# 地图片段照搬 RCW-0234 槽 8 所在河段（真实数据 x 290～344、y 311～328，# 为陆地）；舰队字段照存档原值。
extends GutTest

const COAST_BLOCKED: String = "show_text:ui:voyage.coast_blocked"
const ORIGIN: Vector2i = Vector2i(290, 311)
const RIVER: Array[String] = [
	"#######################################################",
	"#####################################################.#",
	"####....###############################################",
	"####.............##......##############################",
	"######....................#############################",
	"###############......##...#############################",
	"########################...############################",
	"########################.....##########################",
	"#########################....##########################",
	"###########################..##########################",
	"#########################....##########################",
	"########################.....#####################.....",
	"########################...######################......",
	"########################..###################.......###",
	"########################..#######..................####",
	"########################.......................########",
	"########################...........####################",
	"#######################################################",
]
const LAND: int = 0x40


# 固定航速 20（存档里这条船当时的实际航速），其余走正式实现。
class FixedSpeedVoyage:
	extends VoyageService
	var speed_for_test: int = 20

	func get_actual_speed() -> int:
		return speed_for_test


func _context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	data.rows_for_test(&"ship_types")[0]["min_crew"] = 10
	state.world.current_port_id = -1
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var width: int = 720
	var height: int = 400
	var tiles: PackedByteArray = []
	tiles.resize(width * height)
	tiles.fill(LAND)
	for row: int in RIVER.size():
		for column: int in RIVER[row].length():
			if RIVER[row][column] == ".":
				tiles[(ORIGIN.y + row) * width + ORIGIN.x + column] = 0
	data._world_map = WorldMapDef.new(width, height, tiles)
	# 有航点时不查航路节点；给一张单节点图，只为过 prepare 的非空检查。
	var graph: NpcGraph = NpcGraph.new()
	graph.nearest_last = 0
	graph.nodes = [
		{"x": 315, "y": 321, "neighbors": [65535, 65535, 65535, 65535], "costs": [0, 0, 0, 0]}
	]
	data._npc_graph = graph
	state.world.charted_nodes.fill(true)
	state.voyage.current_speed = 0
	ctx.services.voyage = FixedSpeedVoyage.new(state, data, events)
	# RCW-0234 槽 8 存档原值。
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = 309
	fleet.world_y = 315
	fleet.fraction_x = 59
	fleet.fraction_y = 18
	fleet.heading = 2
	fleet.target_x = 315
	fleet.target_y = 321
	fleet.exact_target = true
	fleet.rebuild_route = true
	fleet.route_filled.fill(false)
	fleet.route_slot = 0
	fleet.step_error = -3
	fleet.waypoint_x = 317
	fleet.waypoint_y = 319
	fleet.waypoint_active = true
	state.voyage.auto_navigation = true
	state.voyage.anchored = false
	return ctx


## 存档局面：旧航点被弯角挡住、船贴岸滑行。几步内从当前格重算航点、过弯到达目标；不取随机。
func test_stalled_bend_replans_and_arrives() -> void:
	var ctx: FlowContext = _context()
	var fleet: Fleet = ctx.state.player_fleet()
	var seed: int = ctx.rng.main.seed_state
	var target: Vector2i = Vector2i(fleet.target_x, fleet.target_y)
	var steps: int = 0
	while NpcRules.position(fleet) != target and steps < 60:
		var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		print(
			"L7T ",
			steps,
			" ",
			NpcRules.position(fleet),
			" f=",
			fleet.fraction_x,
			",",
			fleet.fraction_y,
			" h=",
			fleet.heading,
			" wp=",
			fleet.waypoint_x,
			",",
			fleet.waypoint_y,
			" auto=",
			ctx.state.voyage.auto_navigation
		)
		steps += 1
	assert_ne(NpcRules.position(fleet), Vector2i(309, 315), "卡点没过：仍在弯前")
	assert_eq(NpcRules.position(fleet), target, "过弯到达目标（%d 步）" % steps)
	assert_lt(steps, 60)
	assert_true(ctx.state.voyage.auto_navigation, "能过就不停船")
	assert_false(ctx.state.voyage.anchored)
	assert_eq(ctx.rng.main.seed_state, seed, "检测与重算都不取随机")


## 重算后仍走不动（目标在不连通的水面）：几步内停船提示，不再白耗时日。
func test_unreachable_after_replan_stops_with_notice() -> void:
	var ctx: FlowContext = _context([{"expect": COAST_BLOCKED}])
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.ships[0].crew = 100  # 固定充足水手，隔离地形停滞。
	# 第 312 行东头孤立的单格水面：2×2 的船进不去，泛洪不通。
	fleet.target_x = 343
	fleet.target_y = 312
	fleet.waypoint_x = 343
	fleet.waypoint_y = 312
	var seed: int = ctx.rng.main.seed_state
	var steps: int = 0
	while ctx.state.voyage.auto_navigation and steps < 80:
		await ctx.services.voyage.run_auto_step(ctx)
		steps += 1
	assert_false(ctx.state.voyage.auto_navigation, "走不通时清自动航行")
	assert_true(ctx.state.voyage.anchored, "DEC-AUTOPILOT-FAIL-STOP：停船")
	assert_lt(steps, 60, "卡住后几步内就停，不白耗时日（%d 步）" % steps)
	assert_eq(ctx.rng.main.seed_state, seed, "不取随机")


## 手动航行：玩家自己顶着岸开，照旧贴岸滑行，不重算、不停船、不改航向。
func test_manual_sliding_untouched() -> void:
	var ctx: FlowContext = _context()
	var fleet: Fleet = ctx.state.player_fleet()
	ctx.state.voyage.auto_navigation = false
	fleet.heading = 2
	var seed: int = ctx.rng.main.seed_state
	for step: int in 30:
		ctx.services.voyage.move()
	assert_false(ctx.state.voyage.auto_navigation)
	assert_false(ctx.state.voyage.anchored, "手动不被停船")
	assert_eq(fleet.heading, 2, "航向是玩家定的，不改")
	assert_eq(Vector2i(fleet.waypoint_x, fleet.waypoint_y), Vector2i(317, 319), "不重算航点")
	assert_eq(ctx.rng.main.seed_state, seed)


func test_opposing_current_stops_with_propulsion_notice() -> void:
	var ctx: FlowContext = _context([{"expect": "show_text:ui:voyage.no_progress"}])
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.ships[0].crew = 100
	fleet.target_x = 311
	fleet.target_y = 315
	fleet.waypoint_x = 311
	fleet.waypoint_y = 315
	ctx.state.voyage.current_direction = 6
	ctx.state.voyage.current_speed = 2
	var service: FixedSpeedVoyage = ctx.services.voyage as FixedSpeedVoyage
	service.speed_for_test = 2
	for step: int in 200:
		if not ctx.state.voyage.auto_navigation:
			break
		await service.run_auto_step(ctx)
	assert_true(ctx.state.voyage.anchored)
	assert_false(ctx.state.voyage.auto_navigation)


func test_short_crew_stall_reports_propulsion_even_without_current() -> void:
	var ctx: FlowContext = _context([{"expect": "show_text:ui:voyage.no_progress"}])
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.ships[0].crew = 0
	fleet.target_x = 343
	fleet.target_y = 312
	fleet.waypoint_x = 343
	fleet.waypoint_y = 312
	for step: int in 80:
		if not ctx.state.voyage.auto_navigation:
			break
		await ctx.services.voyage.run_auto_step(ctx)
	assert_true(ctx.state.voyage.anchored)


func test_following_current_against_coast_is_not_head_current() -> void:
	var ctx: FlowContext = _context([{"expect": COAST_BLOCKED}])
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.ships[0].crew = 100
	fleet.target_x = 343
	fleet.target_y = 312
	fleet.waypoint_x = 343
	fleet.waypoint_y = 312
	ctx.state.voyage.current_direction = 2
	ctx.state.voyage.current_speed = 2
	var service: FixedSpeedVoyage = ctx.services.voyage as FixedSpeedVoyage
	service.speed_for_test = 2
	for step: int in 400:
		if not ctx.state.voyage.auto_navigation:
			break
		await service.run_auto_step(ctx)
	assert_eq(fleet.heading, 2)
	assert_true(ctx.state.voyage.anchored)
	assert_false(ctx.state.voyage.auto_navigation)
