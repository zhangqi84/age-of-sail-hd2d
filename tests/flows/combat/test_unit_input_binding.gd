# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
extends GutTest


class RecordingInput:
	extends ScriptedInteraction
	var specs: Array[BattleInputSpec] = []

	func battle_input(spec: BattleInputSpec) -> BattleCommand:
		specs.append(spec)
		return await super.battle_input(spec)


## ACC-M10-COMMAND-C45
func test_spec_default_is_unbound() -> void:
	assert_eq(BattleInputSpec.new().unit_uid, -1)


## ACC-M10-COMMAND-C45
func test_player_turn_binds_each_command_to_its_unit_without_rng_changes() -> void:
	var battle: BattleSession = CombatFixture.session([], fail_test)
	var answers: Array[Dictionary] = []
	for index: int in 2:
		answers.append({"expect": "battle_input:combat.command", "action": "wait"})
		answers.append({"expect": "confirm:dos-zh:MESSAGE.DAT:byte:0000578E", "choose": 1})
	var input: RecordingInput = RecordingInput.new(answers, fail_test)
	battle.ctx.ui = UiPort.new(input, battle.ctx.rng)
	battle.ctx.rng.main.set_trace(true)
	var before: int = battle.ctx.rng.main.seed_state
	var first: BattleUnit = battle.battle.sides[0].units[0]
	var second: BattleUnit = BattleUnit.new()
	second.ship_uid = 87654
	second.crew = 20
	second.durability = 30
	await PlayerTurnFlow.run(battle, first)
	await PlayerTurnFlow.run(battle, second)
	assert_eq(input.specs.size(), 2)
	assert_eq(input.specs[0].unit_uid, first.id())
	assert_eq(input.specs[1].unit_uid, second.id())
	assert_eq(battle.ctx.rng.main.seed_state, before)
	assert_eq(battle.ctx.rng.main.trace().size(), 0)


## ACC-M10-COMMAND-C45
func test_move_and_turn_specs_keep_unit_binding_without_rng_changes() -> void:
	var battle: BattleSession = CombatFixture.session([], fail_test)
	var answers: Array[Dictionary] = []
	for index: int in 2:
		answers.append({"expect": "battle_input:combat.move", "cancelled": true})
		answers.append({"expect": "battle_input:combat.turn", "cancelled": true})
	var input: RecordingInput = RecordingInput.new(answers, fail_test)
	battle.ctx.ui = UiPort.new(input, battle.ctx.rng)
	battle.ctx.rng.main.set_trace(true)
	var before: int = battle.ctx.rng.main.seed_state
	var first: BattleUnit = battle.battle.sides[0].units[0]
	var second: BattleUnit = BattleUnit.new()
	second.ship_uid = 87654
	second.captain_id = first.captain_id
	await PlayerMoveFlow.run(battle, first)
	await PlayerMoveFlow.run(battle, second)
	assert_eq(input.specs.size(), 4)
	for index: int in input.specs.size():
		assert_eq(input.specs[index].unit_uid, first.id() if index < 2 else second.id())
	assert_eq(battle.ctx.rng.main.seed_state, before)
	assert_eq(battle.ctx.rng.main.trace().size(), 0)
