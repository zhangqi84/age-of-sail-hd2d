# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


## ACC-M08-EXPLORE-C14
func test_original_rejection_pool_preserves_special_sites_and_all_unrelated_flags() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	for site: DiscoveryState in state.discoveries:
		site.content = 0
		site.rumor = true
	state.rng.main.seed_state = 25
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var world: WorldService = ctx.services.world
	var before98: Dictionary = state.discoveries[98].to_dict()
	var before99: Dictionary = state.discoveries[99].to_dict()
	assert_true(ExplorationInit.run(ctx, world))
	var ordinary: int = 0
	var maps: Array[int] = []
	for index: int in 98:
		var site: DiscoveryState = state.discoveries[index]
		assert_true(site.rumor)
		ordinary += 0 if site.excluded else 1
		if site.content >= 90:
			maps.append(site.id)
			assert_true(site.excluded)
			assert_eq(state.items[site.content - 10].rating_or_discovery, site.id)
	assert_eq(ordinary, 50)
	assert_eq(maps.size(), 10)
	assert_eq(state.discoveries[98].to_dict(), before98)
	assert_eq(state.discoveries[99].to_dict(), before99)
	assert_gt(ctx.rng.main.trace().size(), 60)
	for draw: RngTraceEntry in ctx.rng.main.trace():
		assert_eq(draw.bound, 98)


class ReversedPoolData:
	extends GameData

	func pool(table_name: StringName, owner: StringName) -> PackedInt32Array:
		var ids: PackedInt32Array = super.pool(table_name, owner)
		if table_name == &"discoveries":
			ids.reverse()
		return ids


## ACC-M08-EXPLORE-C15
func test_original_ordinals_not_registry_order_determine_random_sites() -> void:
	var original: GameData = GameData.load_from(SyntheticData.write_package())
	var reversed: ReversedPoolData = ReversedPoolData.new()
	# 使用同一完整注册表和静态表，只让公共pool返回逆序。
	reversed._keys = original._keys
	reversed._tables = original._tables
	var outputs: Array[Dictionary] = []
	for data: GameData in [original, reversed]:
		var state: GameState = GameState.from_dict(original.initial_state())
		for site: DiscoveryState in state.discoveries:
			site.content = 0
		state.rng.main.seed_state = 25
		var events: EventBus = EventBus.new()
		var ctx: FlowContext = FlowContext.new(
			state,
			data,
			ScriptedInteraction.new([], fail_test),
			events,
			Services.for_state(state, data, events)
		)
		assert_true(ExplorationInit.run(ctx, ctx.services.world as WorldService))
		outputs.append(state.to_dict())
	assert_eq(outputs[1], outputs[0])
