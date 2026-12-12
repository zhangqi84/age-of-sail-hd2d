# 需求：REQ-M10-COMMAND   验收：ACC-M10-COMMAND
# COMBAT-21 / #421：NPC船槽共用模板船记录（同ship_uid），海战单位按fleet_ship_uid区分。
extends GutTest


func _twin(session: BattleSession, base: BattleUnit, fleet_ship_uid: int) -> BattleUnit:
	var twin: BattleUnit = BattleUnit.new()
	twin.ship_uid = base.ship_uid
	twin.fleet_ship_uid = fleet_ship_uid
	twin.side = base.side
	twin.crew = 1
	twin.durability = 1
	session.battle.sides[base.side].units.append(twin)
	return twin


func test_locked_target_picks_the_locked_twin_not_the_first_same_ship_uid() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	var enemy: BattleUnit = session.battle.sides[1].units[0]
	var twin: BattleUnit = _twin(session, enemy, 900001)
	enemy.position = Vector2i(22, 24)
	twin.position = Vector2i(20, 23)
	unit.orders = 0x22 | 0x80
	unit.target_uid = twin.id()
	assert_ne(enemy.id(), twin.id())
	assert_true(AiRules.can_attack(unit, enemy))
	assert_true(AiRules.can_attack(unit, twin))
	assert_same(AiRules.choose_attack(session.battle, unit, 0x80), twin)


func test_clear_target_only_releases_locks_on_the_sunk_twin() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var shooter: BattleUnit = session.battle.sides[0].units[0]
	var enemy: BattleUnit = session.battle.sides[1].units[0]
	var twin: BattleUnit = _twin(session, enemy, 900002)
	var other: BattleUnit = BattleUnit.new()
	other.ship_uid = 4242
	other.side = 0
	session.battle.sides[0].units.append(other)
	shooter.orders = 0x80
	shooter.target_uid = enemy.id()
	other.orders = 0x80
	other.target_uid = twin.id()
	CommandRules.clear_target(session.battle, twin.id())
	assert_eq(shooter.target_uid, enemy.id())
	assert_eq(shooter.orders & 0x80, 0x80)
	assert_eq(other.target_uid, -1)
	assert_eq(other.orders & 0x80, 0)


func test_unit_id_falls_back_to_ship_uid_without_fleet_ship_uid() -> void:
	var unit: BattleUnit = BattleUnit.new()
	unit.ship_uid = 77
	assert_eq(unit.id(), 77)
	unit.fleet_ship_uid = 5
	assert_eq(unit.id(), 5)
