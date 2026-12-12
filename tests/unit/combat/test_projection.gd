# 需求：REQ-M10-INIT   验收：ACC-M10-INIT
# #72：真实模型投影与初始化抽样账本；人工夹具不冒称原版完整回合。
extends GutTest


## ACC-M10-INIT-C02、ACC-M10-INIT-C13、ACC-M10-INIT-C14、ACC-M10-INIT-C25
func test_initialization_uses_uid_copies_and_units_before_wind_and_deployment() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var player: Fleet = state.player_fleet()
	player.world_x = 100
	player.world_y = 100
	player.heading = 0
	player.ships[0].activity = 1
	player.ships[0].crew = 0  # 初始化不新增船员非零门。
	player.ships[0].durability = 70
	player.ships[0].max_durability = 80
	state.inventories[0].ammunition = 400
	state.inventories[0].secondary_crew_percent = 80
	state.inventories[0].sailing_crew_percent = 50
	var enemy: Fleet = Fleet.from_dict(player.to_dict())
	enemy.uid = 9000
	enemy.slot = 15
	enemy.admiral_id = 1
	enemy.world_x = 101
	var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
	ship.uid = 9001
	state.ships.append(ship)
	enemy.ships[0].uid = 9002
	enemy.ships[0].ship_uid = ship.uid
	state.fleets.append(enemy)
	state.person(1).fleet_link = Person.FleetLink.FLEET
	state.person(1).fleet_uid = enemy.uid
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = player.uid
	setup.defender_fleet_uid = enemy.uid
	setup.terrain_samples.resize(36)
	setup.terrain_samples.fill(0)
	var rng: GameRng = GameRng.create_main(42)
	rng.set_trace(true)
	var before: Dictionary = state.to_dict()
	var battle: BattleState = BattleInitializer.build(state, data, setup, rng)
	assert_not_null(battle)
	assert_eq(state.to_dict(), before)
	assert_eq(battle.sides.size(), 4)
	assert_eq(battle.sides[0].units[0].ship_uid, state.ships[0].uid)
	assert_eq(battle.sides[0].units[0].ammunition, 400)
	assert_eq(battle.sides[0].units[0].combat_share, 226)
	assert_eq(battle.sides[0].units[0].orders, 0x22)
	assert_eq(battle.sides[0].units[0].position, Vector2i(18, 24))
	assert_eq(battle.sides[1].units[0].position, Vector2i(26, 24))
	var tags: Array[StringName] = []
	for entry: RngTraceEntry in rng.trace():
		tags.append(entry.tag)
	assert_eq(
		tags,
		[
			&"combat.initial_order",
			&"combat.initial_ammunition",
			&"combat.initial_order",
			&"combat.wind_strength",
			&"combat.wind_direction"
		]
	)
	battle.sides[0].units[0].crew = 99
	assert_eq(player.ships[0].crew, 0)


## ACC-M10-INIT-C21
func test_dangling_unit_is_rejected_without_skipping_random_draws() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var player: Fleet = state.player_fleet()
	player.ships[0].activity = 1
	player.ships[0].ship_uid = 999999
	var enemy: Fleet = Fleet.new()
	enemy.uid = 8888
	state.fleets.append(enemy)
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = player.uid
	setup.defender_fleet_uid = enemy.uid
	setup.terrain_samples.resize(36)
	var rng: GameRng = GameRng.create_main(42)
	rng.set_trace(true)
	assert_null(BattleInitializer.build(state, data, setup, rng))
	assert_eq(rng.trace().size(), 0)
