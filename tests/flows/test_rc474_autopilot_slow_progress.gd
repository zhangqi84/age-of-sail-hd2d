# 验收：无（RC-474：RC-398/RC-430 卡住检测把贴岸慢行误判成卡住，里斯本→塞维利亚河口无故停船）
# sail_joao（main 20dd81962）第 16 步复现：船在 136,378 东侧贴岸，横向分数钉在 59，RC-398 已重算过一次、航点换成 137,376；
# 之后航向 0/1 交替，格内纵向分数每两步净靠近航点 8（43→33→35→25→27→17），再三步就出格，
# 但整格离航点的格距 6 步没缩短就被停船（1531/5/12 tick 71）；停船后重新寻路倒回 131,382 绕行。
# 地图片段照搬真实数据 x 124～149、y 368～387（# 为陆地）；航速按当时各航向实测值，流向 5、流速 2 照当时状态。
extends GutTest

const ORIGIN: Vector2i = Vector2i(124, 368)
const COAST: Array[String] = [
	"######..##################",
	"##########################",
	"##########################",
	"######..##################",
	"#######################.##",
	"####################..#.##",
	"##############........####",
	"..####......##.......#####",
	"................##########",
	"................##########",
	"..............############",
	"................#########.",
	".................######...",
	"..................###.....",
	"..........................",
	"..........................",
	"..................####....",
	"..................####....",
	".................######...",
	".................########.",
]
const LAND: int = 0x40
const TARGET: Vector2i = Vector2i(142, 374)
## 卡住检测重算后的局部航点（场景日志原值）。
const WAYPOINT: Vector2i = Vector2i(137, 376)


# 当时风向 4、风速 5 下各航向的实际航速（场景日志实测）；其余走正式实现。
class MeasuredSpeedVoyage:
	extends VoyageService

	func get_actual_speed() -> int:
		var fleet: Fleet = _state.player_fleet()
		match fleet.heading:
			0:
				return 12
			1:
				return 17
		return 19


func _context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	var width: int = 720
	var height: int = 400
	var tiles: PackedByteArray = []
	tiles.resize(width * height)
	tiles.fill(LAND)
	for row: int in COAST.size():
		for column: int in COAST[row].length():
			if COAST[row][column] == ".":
				tiles[(ORIGIN.y + row) * width + ORIGIN.x + column] = 0
	data._world_map = WorldMapDef.new(width, height, tiles)
	var graph: NpcGraph = NpcGraph.new()
	graph.nearest_last = 0
	graph.nodes = [
		{
			"x": TARGET.x,
			"y": TARGET.y,
			"neighbors": [65535, 65535, 65535, 65535],
			"costs": [0, 0, 0, 0]
		}
	]
	data._npc_graph = graph
	state.world.charted_nodes.fill(true)
	state.voyage.current_direction = 5
	state.voyage.current_speed = 2
	ctx.services.voyage = MeasuredSpeedVoyage.new(state, data, events)
	# 场景日志 1531/5/12 tick 64 原值：卡住检测刚重算过一次（航点 137,376），格内分数 59,39。
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = 136
	fleet.world_y = 378
	fleet.fraction_x = 59
	fleet.fraction_y = 39
	fleet.heading = 1
	fleet.reset_step = true
	fleet.target_x = TARGET.x
	fleet.target_y = TARGET.y
	fleet.exact_target = true
	fleet.rebuild_route = false
	fleet.route_filled.fill(false)
	fleet.route_slot = 0
	fleet.waypoint_x = WAYPOINT.x
	fleet.waypoint_y = WAYPOINT.y
	fleet.waypoint_active = true
	state.voyage.auto_navigation = true
	state.voyage.anchored = false
	# 现场已用掉 RC-398 的一次重算：再判卡住就直接停船。
	ctx.services.voyage._stall_retried = true
	return ctx


## 重算过一次后贴岸慢行，格内分数一直在靠近航点：不停船，过岬角到达目标；不取随机。
func test_slow_coastal_progress_keeps_sailing() -> void:
	var ctx: FlowContext = _context()
	var fleet: Fleet = ctx.state.player_fleet()
	var seed: int = ctx.rng.main.seed_state
	var steps: int = 0
	var trail: Array[String] = []
	while NpcRules.position(fleet) != TARGET and steps < 80:
		var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		trail.append(
			(
				"%s f=%d,%d h=%d"
				% [NpcRules.position(fleet), fleet.fraction_x, fleet.fraction_y, fleet.heading]
			)
		)
		steps += 1
		if not ctx.state.voyage.auto_navigation:
			break
	gut.p("RC474 " + " | ".join(trail))
	assert_true(ctx.state.voyage.auto_navigation, "一直在靠近航点就不停船（第 %d 步被停）" % steps)
	assert_eq(NpcRules.position(fleet), TARGET, "过岬角到达目标（%d 步）" % steps)
	assert_eq(ctx.rng.main.seed_state, seed, "检测不取随机")
