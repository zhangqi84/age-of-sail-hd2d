# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
extends GutTest

const ROUTE_NOT_FOUND: String = "show_text:ui:voyage.route_not_found"


func context(answers: Array[Dictionary] = []) -> FlowContext:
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
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	data._world_map = WorldMapDef.new(100, 100, tiles)
	state.player_fleet().world_x = 40
	state.player_fleet().world_y = 40
	state.party.person_ids[0] = state.player.hero_id
	var mate: Person = state.person(state.party.person_ids[0])
	mate.post = Person.Post.FIRST_MATE
	mate.skills = ["survey"]
	return ctx


## ACC-M05-NAV-C17
func test_auto_port_cancel_and_id_order_then_wholeword_commit_roundtrip() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "voyage.auto_port", "cancelled": true},
			{"expect": "voyage.auto_port", "choose": 0}
		]
	)
	NationDomain.location(ctx.state, 0).known = true
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.route_view_preserved = true
	fleet.route_reserved_a = true
	var before: Dictionary = ctx.state.to_dict()
	var seed_before: int = ctx.rng.main.seed_state
	await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
	assert_eq(ctx.state.to_dict(), before)
	await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
	assert_eq(fleet.target_x, ctx.data.port(0).world_x)
	assert_eq(fleet.target_y, ctx.data.port(0).world_y)
	assert_false(fleet.route_view_preserved)
	assert_false(fleet.route_reserved_a)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_eq(ctx.rng.main.seed_state, seed_before)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M05-NAV-C12、ACC-M05-SEAMS-C11
func test_destination_cancel_keeps_target_auto_but_retains_entry_anchor() -> void:
	var ctx: FlowContext = context(
		[{"expect": "pick_on_map:voyage.destination", "cancelled": true}]
	)
	ctx.state.voyage.auto_navigation = true
	var before: Dictionary = ctx.state.player_fleet().to_dict()
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	assert_eq(ctx.state.player_fleet().to_dict(), before)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_true(ctx.state.voyage.anchored)


## ACC-M05-NAV-C18
func test_destination_stride24_and_objective_preserved_first_mate_first_match() -> void:
	var ctx: FlowContext = context([{"expect": "pick_on_map:voyage.destination", "choose": 49}])
	ctx.state.player_fleet().objective = 7
	await AutoPilotFlow.destination(ctx, ctx.services.voyage)
	var origin: Vector2i = SeaViewRules.initialize(Vector2i(40, 40))
	assert_eq(
		Vector2i(ctx.state.player_fleet().target_x, ctx.state.player_fleet().target_y),
		origin + Vector2i(1, 2)
	)
	assert_eq(ctx.state.player_fleet().objective, 7)
	assert_true(ctx.state.player_fleet().exact_target)
	assert_false(ctx.state.voyage.anchored)
	var mate: Person = ctx.state.person(ctx.state.party.person_ids[0])
	mate.skills = ["cartography"]
	assert_false(AutoPilotFlow.qualified(ctx.state))
	mate.skills = ["survey"]
	assert_true(AutoPilotFlow.qualified(ctx.state))


class ReplacingInput:
	extends ScriptedInteraction
	var ctx: FlowContext
	var picks: int = 0

	func choose(_menu: MenuSpec) -> Choice:
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return Choice.answer(0)

	func pick_on_map(_spec: MapPickSpec) -> Choice:
		picks += 1
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return Choice.answer(49)

	func confirm(_ref: TextRef) -> Choice:
		ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
		return Choice.answer(0)


## ACC-M05-NAV-C21、ACC-M05-SEAMS-C14
func test_same_state_service_replacement_during_target_ui_stops_old_write() -> void:
	for port_menu: bool in [true, false]:
		var ctx: FlowContext = context()
		NationDomain.location(ctx.state, 0).known = true
		var input: ReplacingInput = ReplacingInput.new([], fail_test)
		input.ctx = ctx
		ctx.ui = UiPort.new(input, ctx.rng)
		var before: Dictionary = ctx.state.player_fleet().to_dict()
		var result: FlowResult
		if port_menu:
			result = await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
		else:
			result = await AutoPilotFlow.destination(ctx, ctx.services.voyage)
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_eq(ctx.state.player_fleet().to_dict(), before)
		assert_false(ctx.state.voyage.auto_navigation)
		input.ctx = null


## ACC-M05-NAV-C21
func test_auto_arrival_service_replacement_does_not_clear_auto_or_reopen_picker() -> void:
	var ctx: FlowContext = context()
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	tiles[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 42
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 40
	NationDomain.location(ctx.state, 0).known = true
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.target_x = fleet.world_x
	fleet.target_y = fleet.world_y
	ctx.state.voyage.auto_navigation = true
	var input: ReplacingInput = ReplacingInput.new([], fail_test)
	input.ctx = ctx
	ctx.ui = UiPort.new(input, ctx.rng)
	var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_eq(input.picks, 0)
	input.ctx = null


# 合成三节点海面，只替换推进速度；prepare/fill/resolve/local/heading/_move均走正式实现。
class FixedSpeedVoyage:
	extends VoyageService
	var last_effective_heading: int = -1

	func get_actual_speed() -> int:
		return 30

	func _move(effective_heading: int) -> bool:
		last_effective_heading = effective_heading
		return super._move(effective_heading)


func route_context(answers: Array[Dictionary] = []) -> FlowContext:
	var ctx: FlowContext = context(answers)
	var graph: NpcGraph = NpcGraph.new()
	graph.nearest_last = 2
	graph.nodes = [
		{"x": 40, "y": 40, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]},
		{"x": 44, "y": 40, "neighbors": [0, 2, 65535, 65535], "costs": [1, 1, 0, 0]},
		{"x": 48, "y": 40, "neighbors": [1, 65535, 65535, 65535], "costs": [1, 0, 0, 0]}
	]
	ctx.data._npc_graph = graph
	ctx.state.world.charted_nodes.fill(true)
	ctx.state.voyage.current_speed = 0
	ctx.services.voyage = FixedSpeedVoyage.new(ctx.state, ctx.data, ctx.events)
	AutoPilotRules.select_target(
		ctx.state.player_fleet(), ctx.state.voyage, Vector2i(48, 40), false
	)
	return ctx


## ACC-M05-NAV-C16、ACC-M05-SEAMS-C11
func test_multi_step_route_from_departure_through_cached_nodes_to_target() -> void:
	var ctx: FlowContext = route_context()
	var fleet: Fleet = ctx.state.player_fleet()
	var seed: int = ctx.rng.main.seed_state
	var positions: Array[Vector2i] = []
	for tick: int in 16:
		var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK)
		positions.append(NpcRules.position(fleet))
		assert_eq(fleet.world_y, 40)
		assert_eq(fleet.heading, 2)
		assert_eq(fleet.world_x, 40 + (tick + 1) / 2)
	assert_eq(NpcRules.position(fleet), Vector2i(48, 40))
	assert_true(positions.has(Vector2i(44, 40)))
	assert_true(fleet.route_reaches_destination)
	assert_eq(ctx.rng.main.seed_state, seed)


## ACC-M05-NAV-C14
func test_unknown_intermediate_node_stops_after_local_failure() -> void:
	var ctx: FlowContext = route_context([{"expect": ROUTE_NOT_FOUND}])
	ctx.state.world.charted_nodes[1] = false
	# 中文29352/29355：fill失败继续resolve；默认旧节点0为当前点，经local失败停船。
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.route_nodes.fill(0)  # 合成Schema记录取有符号下界，显式设置本例要求的旧节点0。
	var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_false(ctx.state.voyage.auto_navigation)
	assert_true(ctx.state.voyage.anchored, "DEC-AUTOPILOT-FAIL-STOP：失败停船")
	assert_false(fleet.route_filled.has(true))
	assert_eq(NpcRules.position(fleet), Vector2i(40, 40))


## ACC-M05-NAV-C14
func test_failed_fill_uses_reachable_old_node_then_stops_on_arrival() -> void:
	var ctx: FlowContext = route_context([{"expect": ROUTE_NOT_FOUND}])
	ctx.state.world.charted_nodes[1] = false
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.route_nodes[0] = 1  # 上段残留节点(44,40)，filled仍为false；不伪造本轮fill成功。
	var service: FixedSpeedVoyage = ctx.services.voyage
	for tick: int in 8:
		await service.run_auto_step(ctx)
		assert_true(ctx.state.voyage.auto_navigation)
		assert_false(fleet.route_filled.has(true))
		assert_eq(service.last_effective_heading, 2)
		assert_eq(fleet.world_x, 40 + (tick + 1) / 2)
	assert_eq(NpcRules.position(fleet), Vector2i(44, 40))
	await service.run_auto_step(ctx)
	assert_eq(service.last_effective_heading, 8)
	assert_false(ctx.state.voyage.auto_navigation)
	assert_eq(NpcRules.position(fleet), Vector2i(44, 40))
	assert_eq(fleet.heading, 2, "停船使用有效方向8，不覆盖已存航向")
	# DEC-AUTOPILOT-FAIL-STOP：原版此后按旧航向 2 继续开；改为锚位停船并提示，提示不取随机。
	assert_true(ctx.state.voyage.anchored)
	var seed: int = ctx.rng.main.seed_state
	service.move()
	assert_eq(NpcRules.position(fleet), Vector2i(44, 40), "停船后手动航行不再沿旧航向漂走")
	assert_eq(ctx.rng.main.seed_state, seed)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(String(ui.texts[-1].id), "ui:voyage.route_not_found")
	assert_eq(ui.remaining(), 0)


## ACC-M05-NAV-C15
func test_retry_success_and_failure_never_use_part_edge_or_clip() -> void:
	var ctx: FlowContext = route_context()
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.waypoint_active = true
	fleet.waypoint_x = 44
	fleet.waypoint_y = 40
	fleet.reset_step = false
	var detour_tiles: PackedByteArray = []
	detour_tiles.resize(10000)
	detour_tiles[40 * 100 + 42] = 0x34
	ctx.data._world_map = WorldMapDef.new(100, 100, detour_tiles)
	AutoPilotRules.retry(fleet, ctx.state.voyage, ctx.data.world_map())
	assert_true(ctx.state.voyage.auto_navigation)
	assert_false(fleet.reset_step, "成功只写航点，不重置0200")
	assert_ne(Vector2i(fleet.waypoint_x, fleet.waypoint_y), Vector2i(44, 40))
	assert_true(
		MoveRules.passable(ctx.data.world_map(), Vector2i(fleet.waypoint_x, fleet.waypoint_y))
	)
	# retry失败：中文29468..29473不检查返回、不清自动位，保留原目标及0200。
	fleet.world_x = 720
	fleet.waypoint_x = 718
	fleet.waypoint_y = 40
	fleet.reset_step = false
	var tiles: PackedByteArray = []
	tiles.resize(2160 * 1080)
	tiles.fill(0x34)
	var map: WorldMapDef = WorldMapDef.new(2160, 1080, tiles)
	AutoPilotRules.retry(fleet, ctx.state.voyage, map)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_false(fleet.reset_step, "不能借part_edge成功而重置0200")
	assert_eq(Vector2i(fleet.waypoint_x, fleet.waypoint_y), Vector2i(718, 40))


## ACC-M05-NAV-C19
## RC-417（用户 2026-11-27 定“改成到达即结束”）：原版拒绝入港后重开任意点选点；现在不再重开，下锚停在目标格。
func test_arrival_near_port_declined_then_ends_without_reopening_destination() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:voyage.enter_port", "choose": 0}])
	var tiles: PackedByteArray = []
	tiles.resize(10000)
	tiles[40 * 100 + 42] = 0x74
	ctx.data._world_map = WorldMapDef.new(100, 100, tiles)
	ctx.data.rows_for_test(&"ports")[0]["world_x"] = 42
	ctx.data.rows_for_test(&"ports")[0]["world_y"] = 40
	NationDomain.location(ctx.state, 0).known = true
	var fleet: Fleet = ctx.state.player_fleet()
	fleet.target_x = 40
	fleet.target_y = 40
	ctx.state.voyage.auto_navigation = true
	var result: FlowResult = await ctx.services.voyage.run_auto_step(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.world.current_port_id, -1)
	assert_false(ctx.state.voyage.auto_navigation)
	assert_true(ctx.state.voyage.anchored)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), Vector2i(40, 40))


## ACC-M05-NAV-C20
func test_auto_has_priority_over_anchor_from_cancelled_picker() -> void:
	var ctx: FlowContext = route_context()
	ctx.state.voyage.anchored = true
	await ctx.services.voyage.run_auto_step(ctx)
	await ctx.services.voyage.run_auto_step(ctx)
	assert_eq(NpcRules.position(ctx.state.player_fleet()), Vector2i(41, 40))
	assert_true(ctx.state.voyage.anchored, "中文368B4先查C0，不能借优先级清锚位")


## NAV-27：副官不会测量时，副官优先的说话者说 855/856（人物 +2F bit08 选句），不选港、不抽随机。
func test_auto_port_without_survey_mate_speaks_refusal_by_alternate_bit() -> void:
	for alternate: bool in [true, false]:
		var expected: String = (
			AutoPilotFlow.REFUSAL_ALTERNATE if alternate else AutoPilotFlow.REFUSAL
		)
		var ctx: FlowContext = context([{"expect": "show_text:" + expected}])
		var mate: Person = ctx.state.person(ctx.state.party.person_ids[0])
		mate.skills = []
		mate.alternate_speech = alternate
		var fleet_before: Dictionary = ctx.state.player_fleet().to_dict()
		var seed_before: int = ctx.rng.main.seed_state
		await AutoPilotFlow.auto_port(ctx, ctx.services.voyage)
		var ui: ScriptedInteraction = ctx.ui._interaction
		assert_eq(ui.texts.size(), 1)
		assert_eq(String(ui.texts[0].id), expected)
		var first: Array = ui.portraits[0]
		var last: Array = ui.portraits[-1]
		var speaker: int = first[1]
		var closed: int = last[0]
		assert_eq(speaker, mate.id)
		assert_eq(closed, DialogPortrait.Kind.NONE)
		assert_eq(ctx.state.player_fleet().to_dict(), fleet_before)
		assert_eq(ctx.rng.main.seed_state, seed_before)


func _clear_sites(dir: String, out: Dictionary) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_clear_sites(dir.path_join(sub), out)
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".gd"):
			continue
		var path: String = dir.path_join(file)
		var lines: PackedStringArray = PackFiles.read_text(path).split("\n")
		for line: String in lines:
			var code: String = line.strip_edges()
			if code.begins_with("#"):
				continue
			if "auto_navigation = false" in code or "AutoPilotRules.stop(" in code:
				var count: int = out.get(path, 0)
				out[path] = count + 1


## ACC-M05-NAV-C34
func test_only_original_sites_clear_auto_navigation() -> void:
	# 中文DS1005 bit80：261F0手动/停船、368E4到达、3691E寻路失败、39F3A/3A044登陆待机；
	# 遇敌、暴风、缺粮不清。新增清除点必须先有原版证据或已批准的产品差异：
	# voyage_service 第 2 处是 RC-398 贴岸滑行停船（DEC-AUTOPILOT-FAIL-STOP 延伸，主导 2026-11-26 批准）。
	var sites: Dictionary = {}
	_clear_sites("res://core", sites)
	assert_eq(
		sites,
		{
			"res://core/rules/navigation/control_rules.gd": 2,
			"res://core/rules/navigation/auto_pilot_rules.gd": 1,
			"res://core/flows/navigation/voyage_service.gd": 2,
			"res://core/flows/world/landing_flow.gd": 1,
		}
	)
