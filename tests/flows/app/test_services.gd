# 需求：REQ-M11-APP   验收：ACC-M11-APP
extends GutTest


func test_services_rebind_after_load_does_not_mutate_old_session() -> void:
	var old_state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var new_state: GameState = old_state.duplicate_state()
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var events: EventBus = EventBus.new()
	var services: Services = Services.for_state(new_state, data, events)
	assert_not_null(services.calendar)
	assert_not_null(services.city)
	assert_not_null(services.fleet)
	assert_true(services.world is WorldService)
	var world: WorldService = services.world
	assert_same(world.state, new_state)
	assert_same(world.data, data)
	assert_null(services.story)
	assert_true(services.combat is CombatService)
	services.economy.add_money(5, &"test")
	assert_eq(new_state.player.money, old_state.player.money + 5)
	var ctx: FlowContext = FlowContext.new(
		new_state, data, ScriptedInteraction.new([], fail_test), events, services
	)
	await services.calendar.run_advance(ctx, ActionCost.make(ActionCost.Kind.CUSTOM, 2, &"test"))
	assert_eq(new_state.calendar.tick, 2)
	assert_eq(old_state.calendar.tick, 0)
