# 验收：ACC-M09-VM（#322 中文38A4E：D1在40h未置时按DS:C2EA调度槽所在编组判定）
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)
	# 编组1（槽10..19）全部建出；默认都置10h，使38A4E计数为0。
	for slot: int in range(10, 20):
		var fleet: Fleet = Fleet.from_dict(state.fleets[0].to_dict())
		fleet.uid = state.alloc_uid()
		fleet.slot = slot
		fleet.ships.clear()
		fleet.status_condition_4 = true
		state.fleets.append(fleet)
	return ctx


func at(ctx: FlowContext, slot: int) -> Fleet:
	for fleet: Fleet in ctx.state.fleets:
		if fleet.slot == slot:
			return fleet
	return null


func run_order(ctx: FlowContext, slot: int) -> FlowResult:
	StoryVars.new(ctx.state.story, "public").write("v3", slot)
	return await EventRunner.new().run(
		ctx,
		{
			"nodes":
			{
				"a":
				{
					"op": "native",
					"command": "d1",
					"args": {"entity": {"kind": "variable", "name": "v3"}},
					"successors": []
				}
			}
		},
		{"id": "d1", "scope": "public", "start": "a"}
	)


## ACC-M09-VM
func test_group_counts_follow_cursor_remainder_not_subject() -> void:
	var ctx: FlowContext = context()
	var state: GameState = ctx.state
	assert_eq(StoryFleetOrder.dispatch_blocked(state, 10), 0)
	at(ctx, 16).status_condition_4 = false
	assert_eq(StoryFleetOrder.dispatch_blocked(state, 10), 1, "余0数5..6号，>=1成立")
	assert_eq(StoryFleetOrder.dispatch_blocked(state, 15), 1)
	assert_eq(StoryFleetOrder.dispatch_blocked(state, 17), 0, "余7..9只数7..9号")
	at(ctx, 12).status_condition_4 = false
	assert_eq(StoryFleetOrder.dispatch_blocked(state, 13), 0, "余1..4需>=2")
	at(ctx, 14).status_condition_4 = false
	assert_eq(StoryFleetOrder.dispatch_blocked(state, 13), 1)
	at(ctx, 14).status_condition_0 = false
	assert_eq(StoryFleetOrder.dispatch_blocked(state, 13), 1, "不看活动位")


## ACC-M09-VM
func test_unknown_or_out_of_domain_cursor_is_unknown() -> void:
	var ctx: FlowContext = context()
	assert_eq(StoryFleetOrder.dispatch_blocked(ctx.state, -1), -1)
	assert_eq(StoryFleetOrder.dispatch_blocked(ctx.state, 70), -1, "扫完为70，原版越界读75..76")
	assert_eq(StoryFleetOrder.dispatch_blocked(ctx.state, 25), -1, "编组2未建出")


## ACC-M09-VM
func test_blocked_cursor_sends_fleet_home_without_route_reset() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = at(ctx, 10)
	fleet.status_condition_6 = false
	fleet.objective = 0
	fleet.objective_argument = 1
	fleet.home_port_id = 0
	fleet.port_wait_days = 0
	fleet.rebuild_route = false
	fleet.target_x = 77
	fleet.target_y = 66
	at(ctx, 15).status_condition_4 = false
	var world: WorldService = ctx.services.world
	world.dispatch_slot = 10
	var result: FlowResult = await run_order(ctx, 10)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq([fleet.objective, fleet.objective_argument, fleet.port_wait_days], [0, 0, 5])
	assert_false(fleet.rebuild_route, "38B62回退后直接返回，不写0Ch")
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), Vector2i(77, 66))


## ACC-M09-VM
func test_clear_cursor_group_continues_to_port_target() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = at(ctx, 10)
	fleet.status_condition_6 = false
	fleet.status_condition_4 = false
	fleet.objective = 0
	fleet.objective_argument = 1
	fleet.home_port_id = 0
	var world: WorldService = ctx.services.world
	world.dispatch_slot = 10
	var result: FlowResult = await run_order(ctx, 10)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(fleet.objective_argument, 1)
	assert_true(fleet.rebuild_route)
	assert_eq(
		Vector2i(fleet.target_x, fleet.target_y),
		Vector2i(ctx.data.port(1).world_x, ctx.data.port(1).world_y)
	)


## ACC-M09-VM
func test_near_scan_leaves_unknown_cursor_after_completion() -> void:
	var ctx: FlowContext = context()
	ctx.state.world.current_port_id = -1
	var world: WorldService = ctx.services.world
	world.dispatch_slot = 13
	await NpcFlow.near(ctx, world)
	assert_eq(world.dispatch_slot, -1, "正常扫完为70，按未知处理")
	await NpcFlow.daily(ctx, world, at(ctx, 17))
	assert_eq(world.dispatch_slot, 17, "20529/20582先写候选槽")
