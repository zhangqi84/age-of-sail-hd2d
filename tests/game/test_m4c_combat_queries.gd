# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
extends GutTest


func test_visible_units_respects_live_viewport_and_sinking() -> void:
	var service: CombatService = CombatService.new()
	assert_eq(service.list_visible_units().size(), 0)
	var battle: BattleState = BattleState.new()
	service._battle = battle
	var inside: BattleUnit = BattleUnit.new()
	inside.durability = 10
	inside.position = Vector2i(12, 11)
	var outside: BattleUnit = BattleUnit.new()
	outside.durability = 10
	outside.position = Vector2i(13, 11)
	var sunk: BattleUnit = BattleUnit.new()
	sunk.position = Vector2i(1, 1)
	battle.sides[0].units.assign([inside, outside, sunk])
	assert_eq(service.list_visible_units(), [inside])
	battle.viewport.position.x = 1
	assert_eq(service.list_visible_units(), [inside, outside])
	assert_eq(inside.durability, 10)


func test_duel_lifecycle_payload_and_rng_match_existing_contract() -> void:
	for naval: bool in [false, true]:
		var answers: Array[Dictionary] = []
		for turn: int in 20:
			answers.append(
				{
					"expect":
					"duel_input:duel.attack" if turn % 2 == 0 else "duel_input:duel.defend",
					"choose": 0
				}
			)
		var session: BattleSession = CombatFixture.classic(answers, fail_test)
		var hero: Person = session.state.person(session.state.player.hero_id)
		hero.swordplay = 0
		hero.battle_level = 20
		session.state.person(1).swordplay = 0
		session.state.person(1).battle_level = 0
		var setup: DuelSetup = DuelSetup.new()
		setup.naval = naval
		setup.player_id = hero.id
		setup.opponent_id = 1
		setup.battle = session.battle
		setup.target = session.battle.sides[1].units[0]
		session.ctx.rng.main.set_trace(true)
		var outcome: DuelOutcome = await (session.services.combat as CombatService).run_duel(
			session.ctx, setup
		)
		var started: Array[GameEvent] = []
		var ended: Array[GameEvent] = []
		for event: GameEvent in session.ctx.events.history():
			if event.type == &"combat.duel_started":
				started.append(event)
			if event.type == &"combat.duel_ended":
				ended.append(event)
		assert_eq(started.size(), 1)
		assert_eq(ended.size(), 1)
		if started.size() == 1:
			assert_eq(
				started[0].data,
				{
					"player_id": hero.id,
					"opponent_id": 1,
					"naval": naval,
					"mode": 1,
					"player_side": 0
				}
			)
		if ended.size() == 1:
			assert_eq(
				ended[0].data, {"balance": outcome.balance, "result_code": outcome.result_code}
			)
		assert_eq(session.ctx.rng.main.trace().size(), 62 if naval else 60)


func test_rejected_duel_emits_no_lifecycle_or_random() -> void:
	var session: BattleSession = CombatFixture.classic([], fail_test)
	var setup: DuelSetup = DuelSetup.new()
	setup.mode = 2
	var before: int = session.ctx.rng.main.seed_state
	await (session.services.combat as CombatService).run_duel(session.ctx, setup)
	assert_eq(session.ctx.rng.main.seed_state, before)
	for event: GameEvent in session.ctx.events.history():
		assert_false(event.type in [&"combat.duel_started", &"combat.duel_ended"])


func test_unit_query_handles_missing_live_and_no_session() -> void:
	var service: CombatService = CombatService.new()
	assert_null(service.get_battle_unit(501))
	service._battle = BattleState.new()
	var unit: BattleUnit = BattleUnit.new()
	unit.ship_uid = 501
	service._battle.sides[1].units.append(unit)
	assert_same(service.get_battle_unit(501), unit)
	assert_null(service.get_battle_unit(-1))
	assert_null(service.get_battle_unit(502))


func test_terrain_query_strips_all_occupancy_and_abandoned_flags() -> void:
	var service: CombatService = CombatService.new()
	assert_eq(service.get_terrain_class(Vector2i.ZERO), CombatService.TerrainClass.WATER)
	service._battle = BattleState.new()
	service._battle.map = BattleMap.new()
	assert_eq(service.get_terrain_class(Vector2i(-1, 0)), CombatService.TerrainClass.WATER)
	assert_eq(service.get_terrain_class(Vector2i(52, 0)), CombatService.TerrainClass.WATER)
	for flags: int in range(0, 256, 32):
		for terrain: int in range(13):
			service._battle.map.tiles[0] = terrain | flags
			var expected: CombatService.TerrainClass = CombatService.TerrainClass.WATER
			if terrain == 4:
				expected = CombatService.TerrainClass.LAND
			elif terrain >= 5:
				expected = CombatService.TerrainClass.COAST
			assert_eq(service.get_terrain_class(Vector2i.ZERO), expected)
			assert_eq(int(service._battle.map.tiles[0]), terrain | flags)


func test_enemy_initiated_duel_announces_player_side_one() -> void:
	var answers: Array[Dictionary] = []
	for turn: int in DuelFlow.MAX_EXCHANGES:
		answers.append(
			{
				"expect": "duel_input:duel.defend" if turn % 2 == 0 else "duel_input:duel.attack",
				"choose": 0
			}
		)
	var session: BattleSession = CombatFixture.classic(answers, fail_test)
	session.state.person(session.state.player.hero_id).swordplay = 0
	session.state.person(session.state.player.hero_id).battle_level = 0
	session.state.person(1).swordplay = 0
	session.state.person(1).battle_level = 0
	var setup: DuelSetup = DuelSetup.new()
	setup.mode = 0
	setup.opponent_id = 1
	var outcome: DuelOutcome = await (session.services.combat as CombatService).run_duel(
		session.ctx, setup
	)
	assert_eq(outcome.exchanges, DuelFlow.MAX_EXCHANGES)
	var starts: int = 0
	for event: GameEvent in session.ctx.events.history():
		if event.type == &"combat.duel_started":
			starts += 1
			var player_side: int = event.data["player_side"]
			assert_eq(player_side, 1)
	assert_eq(starts, 1)
