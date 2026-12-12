# 需求：REQ-M10-INIT   验收：ACC-M10-INIT
# #82：独立Python公式转录的合成全链，期望不由被测GDScript生成。
extends GutTest


## ACC-M10-INIT-C11、ACC-M10-INIT-C16
func test_mixed_terrain_and_occupied_target_preserve_entire_initial_trace() -> void:
	var fixture: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/combat/mixed_initial_trace.json")
	)
	var session: BattleSession = CombatFixture.session([], fail_test)
	var state: GameState = session.state
	var player: Fleet = state.player_fleet()
	var enemy: Fleet = state.fleet(session.battle.sides[1].fleet_uid)
	for fleet: Fleet in [player, enemy]:
		fleet.world_x = 100
		fleet.world_y = 100
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = player.uid
	setup.defender_fleet_uid = enemy.uid
	var samples: Array = fixture["samples"]
	setup.terrain_samples = PackedByteArray(samples)
	var initial: int = fixture["initial_seed"]
	var rng: GameRng = GameRng.create_main(initial)
	rng.set_trace(true)
	var battle: BattleState = BattleInitializer.build(state, session.ctx.data, setup, rng, [-1, -1])
	assert_not_null(battle)
	var expected: Array = fixture["trace"]
	assert_eq(rng.trace().size(), expected.size())
	for index: int in mini(rng.trace().size(), expected.size()):
		var actual: RngTraceEntry = rng.trace()[index]
		var row: Dictionary = expected[index]
		var tag: String = row["tag"]
		assert_eq(String(actual.tag), tag)
		var bound: int = row["bound"]
		assert_eq(actual.bound, bound)
		var value: int = row["value"]
		assert_eq(actual.value, value)
		var before: int = row["before"]
		assert_eq(actual.before_state, before)
		var after: int = row["after"]
		assert_eq(actual.after_state, after)
	for side: int in 2:
		var point: Array = fixture["positions"][side]
		var x: int = point[0]
		var y: int = point[1]
		assert_eq(battle.sides[side].units[0].position, Vector2i(x, y))
	var finish: int = fixture["seed_after"]
	assert_eq(rng.seed_state, finish)
