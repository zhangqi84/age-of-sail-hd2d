# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
# 中文 2fd9:333A（文件 282CA）：按已揭海图格重算已探明航路节点，只 OR 不清；
# 原版在新游戏 1BA12、入港 20FF1、进入海上航行例程 39ED7 三处调用（RC-143/144）。
extends GutTest

const CHARTED_CELL: int = 1 * 96 + 2  # 节点 (48,40) 所在海图格 (2,1)


func voyage_context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var raw: PackedByteArray = []
	raw.resize(10000)
	raw[40 * 100 + 42] = 0x74
	data._world_map = WorldMapDef.new(100, 100, raw)
	data.rows_for_test(&"ports")[1]["world_x"] = 42
	data.rows_for_test(&"ports")[1]["world_y"] = 40
	state.port_locations[1].known = true
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.world.current_port_id = -1
	state.party.person_ids.fill(-1)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var graph: NpcGraph = NpcGraph.new()
	graph.nodes = [
		{"x": 40, "y": 40, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]},
		{"x": 4, "y": 4, "neighbors": [0, 2, 65535, 65535], "costs": [1, 1, 0, 0]},
		{"x": 48, "y": 40, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]}
	]
	ctx.data._npc_graph = graph
	var world: WorldService = ctx.services.world
	world.npc_graph = graph
	state.world.charted_cells.fill(false)
	state.world.charted_nodes.fill(false)
	return ctx


func test_refresh_marks_nodes_in_charted_cells_and_never_clears() -> void:
	var ctx: FlowContext = voyage_context([])
	var world: WorldService = ctx.services.world
	ctx.state.world.charted_nodes[1] = true  # 节点 1 所在格 (0,0) 未揭，仍保留（只 OR 不清）
	ctx.state.world.charted_cells[CHARTED_CELL] = true
	world.refresh_charted_nodes()
	assert_false(ctx.state.world.charted_nodes[0], "节点 0 所在格 (1,1) 未揭")
	assert_true(ctx.state.world.charted_nodes[1])
	assert_true(ctx.state.world.charted_nodes[2])


func test_accepted_arrival_refreshes_charted_nodes() -> void:
	var ctx: FlowContext = voyage_context([{"expect": "confirm:ui:voyage.enter_port", "choose": 1}])
	ctx.state.world.charted_cells[CHARTED_CELL] = true
	assert_eq(await ctx.services.voyage.port_call(ctx), 1)
	assert_true(ctx.state.world.charted_nodes[2], "20FF1 入港后重算")
	# A2 海上 14：靠港确认带纯问句卡，默认选“是”。
	var card: ConfirmCardSpec = (ctx.ui._interaction as ScriptedInteraction).confirm_cards[0]
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(card.ask.id, &"ui:sea.dock.ask")
	assert_false(card.default_no)


func test_declined_arrival_does_not_refresh() -> void:
	var ctx: FlowContext = voyage_context([{"expect": "confirm:ui:voyage.enter_port", "choose": 0}])
	ctx.state.world.charted_cells[CHARTED_CELL] = true
	assert_eq(await ctx.services.voyage.port_call(ctx), -1)
	assert_false(ctx.state.world.charted_nodes[2])


func test_voyage_entry_refreshes_before_departure_checks() -> void:
	var ctx: FlowContext = voyage_context([])
	ctx.state.world.charted_cells[CHARTED_CELL] = true
	# 出发港对不上时立即中断；39ED7 在例程入口已先重算。
	var ending: VoyageEnd = await ctx.services.voyage.run_voyage(ctx, 1)
	assert_eq(ending.kind, VoyageEnd.Kind.INTERRUPTED)
	assert_true(ctx.state.world.charted_nodes[2], "39ED7 进入海上航行例程先重算")
