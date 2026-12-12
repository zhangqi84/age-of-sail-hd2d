# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.discoveries[0].excluded = true
	state.discoveries[0].discovered = true
	state.discoveries[0].reported = false
	state.discoveries[0].rumor = false
	state.discoveries[0].content = 90
	state.party.item_ids.fill(-1)
	state.person(0).swordplay = 100
	state.person(0).battle_level = 25
	state.person(0).charm = 0
	state.person(0).luck = 1
	state.player_fleet().ships[0].crew = 10
	state.player_fleet().ships[0].durability = 49
	state.player_fleet().ships[0].max_durability = 50
	state.inventories[0].materials = 2
	state.rng.main.seed_state = 25
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func flow(ctx: FlowContext) -> LandingFlow:
	var world: WorldService = ctx.services.world
	return LandingFlow.new(ctx, world, 0, 1)


func show_answer() -> Dictionary:
	return {"expect": "show_text:ui:world.message"}


## ACC-M08-EXPLORE-C26
func test_treasure_without_map_still_sets_reported_and_duplicate_map_replaces_first() -> void:
	for has_map: bool in [false, true]:
		var ctx: FlowContext = context([show_answer()])
		if has_map:
			ctx.state.party.item_ids[0] = 80
			ctx.state.party.item_ids[1] = 80
		await LandingSupplyFlow.water(flow(ctx))
		assert_true(ctx.state.discoveries[0].reported)
		assert_eq(ctx.state.party.item_ids[0], 90 if has_map else -1)
		assert_eq(ctx.state.party.item_ids[1], 80 if has_map else -1)
		assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C27
func test_repair_zero_cancel_and_one_material_distinct_commit_boundaries() -> void:
	for amount: int in [-1, 0, 1]:
		var ctx: FlowContext = context(
			[
				{"expect": "world.repair.ship", "choose": 2000},
				{"expect": "world.repair.component", "choose": 0},
				{
					"expect": "input_number:ui:world.number",
					"choose": maxi(0, amount),
					"cancelled": amount < 0
				},
				{"expect": "world.repair.ship", "cancelled": true}
			]
		)
		await LandingSupplyFlow.repair(flow(ctx))
		assert_eq(ctx.state.player_fleet().ships[0].durability, 50 if amount == 1 else 49)
		assert_eq(ctx.state.player_fleet().ships[0].max_durability, 50)
		assert_eq(ctx.state.inventories[0].materials, 1 if amount == 1 else 2)
		assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C24
func test_plunder_cancel_zero_draws_and_accepted_two_draws_preserves_charm_wrap() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:world.confirm", "cancelled": true}])
	await flow(ctx).plunder()
	assert_eq(ctx.rng.main.trace().size(), 0)
	# 种子25的R5=1、R4=1，不进入伤亡提示；余量可明确放弃。
	ctx = context(
		[
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			show_answer(),
			{"expect": "world.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:world.confirm", "choose": 1}
		]
	)
	var landing: LandingFlow = flow(ctx)
	landing.friendship = 99
	await landing.plunder()
	assert_eq(ctx.rng.main.trace().size(), 2)
	assert_eq(ctx.rng.main.trace()[0].bound, 5)
	assert_eq(ctx.rng.main.trace()[1].bound, 4)
	assert_eq(ctx.state.person(0).charm, 254)
	assert_eq(ctx.state.person(0).luck, 0)
	assert_eq(landing.friendship, 0)
