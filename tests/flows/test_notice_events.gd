# 验收：无（通知卡片，11-03 用户定；界面由线 4 做，事件清单见 docs/architecture/notice-events.md）
# 核心层只补事件载荷，不改原版对话文字与流程、不碰随机。
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _events(ctx: FlowContext, type: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: GameEvent in ctx.events.history():
		if event.type == type:
			result.append(event.data)
	return result


func _fame(ctx: FlowContext) -> HeroFame:
	return NationDomain.fame(ctx.state)


func test_level_up_carries_new_level_and_raised_abilities() -> void:
	var ctx: FlowContext = context()
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	hero.nav_level = 1
	hero.nav_exp = 0
	var before: Dictionary = GrowthRules.snapshot(hero)
	ctx.services.fleet.add_experience(hero.id, &"navigation", 5000)
	var seen: Array[Dictionary] = _events(ctx, &"fleet.level_up")
	assert_eq(seen.size(), 1)
	var payload: Dictionary = seen[0]
	var level: int = payload["level"]
	var levels: int = payload["levels"]
	assert_eq(level, hero.nav_level)
	assert_eq(levels, hero.nav_level - 1)
	var abilities: Dictionary = payload["abilities"]
	assert_eq(abilities, GrowthRules.raised_since(hero, before), "各属性增量与实际一致")
	for attribute: StringName in abilities:
		var delta: int = abilities[attribute]
		assert_ne(delta, 0, "只列涨了的属性")


func test_fame_changes_carry_delta_and_source() -> void:
	var ctx: FlowContext = context()
	var world: WorldService = ctx.services.world as WorldService
	var fame: HeroFame = _fame(ctx)
	fame.adventure = 100
	world.add_fame(&"adventure", 30, &"world.lookout")
	world.add_fame(&"adventure", 0, &"world.lookout")
	var seen: Array[Dictionary] = _events(ctx, &"world.fame_changed")
	assert_eq(seen.size(), 1, "值没变不发")
	assert_eq(
		seen[0], {"kind": &"adventure", "delta": 30, "value": 130, "source": &"world.lookout"}
	)
	fame.rank = 3
	fame.piracy = 200
	assert_true(world.commit_battle_fame({"rank": 0, "piracy": 150}))
	var demoted: Array[Dictionary] = _events(ctx, &"fame.rank_changed")
	assert_eq(demoted, [{"old": 3, "new": 0, "source": &"combat"}] as Array[Dictionary])
	var piracy: Array[Dictionary] = _events(ctx, &"world.fame_changed").slice(1)
	assert_eq(piracy.size(), 1)
	var delta: int = piracy[0]["delta"]
	assert_eq(delta, -50)


func test_story_rank_write_emits_rank_changed() -> void:
	var ctx: FlowContext = context()
	var fame: HeroFame = _fame(ctx)
	fame.rank = 4
	FameEvents.emit(ctx.events, &"rank", 4, 5, &"story")
	var seen: Array[Dictionary] = _events(ctx, &"fame.rank_changed")
	assert_eq(seen, [{"old": 4, "new": 5, "source": &"story"}] as Array[Dictionary])


func test_port_owner_change_carries_previous_and_ally() -> void:
	var ctx: FlowContext = context()
	var world: WorldService = ctx.services.world as WorldService
	var port: int = ctx.state.port_locations[0].id
	var previous: int = ctx.state.port_locations[0].nation_id
	var home: int = NationDomain.hero_nation(ctx.state)
	var other: int = (home + 1) % 6
	if previous == other:
		other = (home + 2) % 6
	world.set_port_owner(port, other, &"test")
	world.set_port_owner(port, home, &"test")
	var seen: Array[Dictionary] = _events(ctx, &"world.port_owner_changed")
	assert_eq(seen.size(), 2)
	var first_previous: int = seen[0]["previous"]
	var first_ally: bool = seen[0]["ally"]
	var second_ally: bool = seen[1]["ally"]
	assert_eq(first_previous, previous)
	assert_false(first_ally)
	assert_true(second_ally, "转入主角国即同盟港")


func test_supplies_low_once_when_crossing_threshold_and_once_when_empty() -> void:
	var ctx: FlowContext = context()
	ctx.state.world.current_port_id = -1
	var inventory: ShipInventory = ctx.state.inventories[0]
	var desc: FleetShip = ctx.state.player_fleet().ships[0]
	desc.crew = 10
	ctx.state.party.food_percent = 100
	ctx.state.party.water_percent = 100
	inventory.crew_health = 100
	# 每日消耗 10×100/100+1 = 11：粮 55 → 4 天，淡水充足。
	inventory.food = 55
	inventory.water = 1000
	ctx.services.fleet.daily_consumption(ctx.rng.main)
	assert_eq(_events(ctx, &"fleet.supplies_low").size(), 0, "还剩 4 天不报")
	ctx.services.fleet.daily_consumption(ctx.rng.main)
	var low: Array[Dictionary] = _events(ctx, &"fleet.supplies_low")
	assert_eq(low, [{"kind": &"food", "days": 3, "empty": false}] as Array[Dictionary])
	ctx.services.fleet.daily_consumption(ctx.rng.main)
	assert_eq(_events(ctx, &"fleet.supplies_low").size(), 1, "已在门槛下不重复报")
	for day: int in 3:
		ctx.services.fleet.daily_consumption(ctx.rng.main)
	var all: Array[Dictionary] = _events(ctx, &"fleet.supplies_low")
	assert_eq(all.size(), 2)
	assert_eq(all[1], {"kind": &"food", "days": 0, "empty": true})


func test_persist_saved_marks_kind_and_auto_slot() -> void:
	var ctx: FlowContext = context()
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), null, ctx.events)
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	assert_eq(store.save("slot_01", SaveData.capture(state, 1, &"manual")), OK)
	assert_eq(store.save("auto_1", SaveData.capture(state, 2, &"auto")), OK)
	var seen: Array[Dictionary] = _events(ctx, &"persist.saved")
	assert_eq(
		seen,
		(
			[
				{"slot": "slot_01", "kind": "manual", "auto": false},
				{"slot": "auto_1", "kind": "auto", "auto": true}
			]
			as Array[Dictionary]
		)
	)
