# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# PR80评审11d；合成夹具验证中文F5CE..F608撤离后原地转向。
extends GutTest


## ACC-M10-COMMAND-C41
func test_leaving_ai_still_turns_in_place_and_accumulates_charge() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	session.battle.map.tiles[AiScores.index(unit.position)] &= 0x1f
	unit.position = Vector2i(0, 24)
	unit.orders = 0x28
	unit.charge = 0
	session.state.person(unit.captain_id).seamanship = 100
	session.state.person(unit.captain_id).nav_level = 15
	session.battle.map.tiles[AiScores.index(unit.position)] = 0x21
	await AiTurnFlow.run(session, unit)
	assert_eq(unit.orders & 0x40, 0x40)
	assert_eq(unit.position, Vector2i(0, 24))
	assert_ne(unit.direction, 0)
	assert_gt(unit.charge, 0)
	assert_eq(session.battle.map.tiles[AiScores.index(unit.position)] & 0xe0, 0)


## ACC-M10-COMMAND-C41
func test_rush_keeps_locked_cannon_target_ahead_of_boarding_target() -> void:
	_assert_attack_order(0x22, Vector2i(22, 24), Vector2i(20, 23))


## ACC-M10-COMMAND-C41
func test_fire_keeps_locked_boarding_target_ahead_of_cannon_target() -> void:
	_assert_attack_order(0x32, Vector2i(20, 23), Vector2i(22, 24))


func _assert_attack_order(orders: int, first: Vector2i, second: Vector2i) -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var enemy: BattleUnit = session.battle.sides[1].units[0]
	enemy.position = first
	var later: BattleUnit = BattleUnit.new()
	later.ship_uid = 999
	later.position = second
	later.crew = 1
	later.durability = 1
	later.side = 3
	session.battle.sides[3].units.append(later)
	unit.orders = orders
	assert_true(AiRules.can_attack(unit, enemy))
	assert_true(AiRules.can_attack(unit, later))
	# 中文13CF6..13D14逐目标选：前敌队次要方式仍先于后敌队首要方式。
	assert_same(AiRules.choose_attack(session.battle, unit, 0x80), enemy)
	# 后敌队锁定目标只有次要方式，仍先于前敌队首要方式。
	enemy.position = second
	later.position = first
	unit.orders |= 0x80
	unit.target_uid = later.id()
	assert_same(AiRules.choose_attack(session.battle, unit, 0x80), later)
	later.crew = 0
	assert_same(AiRules.choose_attack(session.battle, unit, 0x80), enemy)
