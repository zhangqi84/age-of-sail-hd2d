# 需求：REQ-M05-NAV   验收：无（RC-286 海上点到船开不进的格先启航再报找不到航路，改为先判通路、到不了直接提示不启航）
extends GutTest

const UNREACHABLE: String = "show_text:ui:voyage.point_unreachable"


## 100×100：x ≥ 44 为陆地；(30..34, 30..34) 一圈陆地围出的小水塘 (31..33, 31..33)。船在 (40, 40)。
func _context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var tiles: PackedByteArray = PackedByteArray()
	for y: int in 100:
		for x: int in 100:
			var ring: bool = x >= 29 and x <= 35 and y >= 29 and y <= 35
			var pond: bool = x >= 31 and x <= 33 and y >= 31 and y <= 33
			tiles.append(0x40 if x >= 44 or (ring and not pond) else 0x00)
	data._world_map = WorldMapDef.new(100, 100, tiles)
	var graph: NpcGraph = NpcGraph.new()
	graph.nearest_last = 0
	graph.nodes = [
		{"x": 40, "y": 40, "neighbors": [65535, 65535, 65535, 65535], "costs": [0, 0, 0, 0]}
	]
	data._npc_graph = graph
	state.world.charted_nodes.fill(true)
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = 40
	fleet.world_y = 40
	return ctx


## 选点框里第 index 格（框左上为视窗原点）。
func _pick(target: Vector2i) -> int:
	var origin: Vector2i = SeaViewRules.initialize(Vector2i(40, 40))
	var local: Vector2i = target - origin
	assert_true(
		local.x >= 0 and local.x <= 22 and local.y >= 0 and local.y <= 22, "目标在选点框内 %s" % local
	)
	return local.y * 24 + local.x


func test_land_click_prompts_without_sailing() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "pick_on_map:voyage.destination", "choose": _pick(Vector2i(48, 40))},
			{"expect": UNREACHABLE}
		]
	)
	var fleet: Fleet = ctx.state.player_fleet()
	var before: Dictionary = fleet.to_dict()
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	assert_false(ctx.state.voyage.auto_navigation, "点离水 4 格的内陆：不启航")
	assert_true(ctx.state.voyage.anchored, "留在入口置锚")
	assert_eq(fleet.to_dict(), before, "舰队目标不变")


## 点岸边 2 格内的陆地：原版把目标挪到旁边的水格（PORT_OFFSETS），到得了，照旧启航。
func test_shore_land_click_still_sails_to_nearby_water() -> void:
	var ctx: FlowContext = _context(
		[{"expect": "pick_on_map:voyage.destination", "choose": _pick(Vector2i(44, 40))}]
	)
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	assert_true(ctx.state.voyage.auto_navigation)


func test_enclosed_pond_prompts_without_sailing() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "pick_on_map:voyage.destination", "choose": _pick(Vector2i(32, 32))},
			{"expect": UNREACHABLE}
		]
	)
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	assert_false(ctx.state.voyage.auto_navigation, "水塘与船不连通：不启航")


func test_open_water_click_still_sails() -> void:
	var ctx: FlowContext = _context(
		[{"expect": "pick_on_map:voyage.destination", "choose": _pick(Vector2i(41, 44))}]
	)
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	var fleet: Fleet = ctx.state.player_fleet()
	assert_true(ctx.state.voyage.auto_navigation, "到得了：照旧启航")
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), Vector2i(41, 44))
	assert_true(AutoPilotFlow.reachable(ctx, fleet, Vector2i(40, 40)), "已在目标格")
