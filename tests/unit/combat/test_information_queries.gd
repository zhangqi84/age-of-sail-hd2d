# 需求：REQ-M10-COMMAND、REQ-M07-SUMMARY   验收：ACC-M10-COMMAND、ACC-X-STAGED-CANCEL
extends GutTest


## ACC-M10-COMMAND-C20
func test_information_enablement_uses_actor_successor_and_visible_qualified_enemy() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var service: CombatService = session.ctx.services.combat
	service._battle = session.battle
	var actor: BattleUnit = session.battle.sides[0].units[0]
	var enabled: bool = service.is_information_enabled(6, actor.id())
	assert_false(enabled)
	var next: BattleUnit = BattleUnit.new()
	next.ship_uid = 999
	next.crew = 1
	next.durability = 1
	session.battle.sides[0].units.append(next)
	enabled = service.is_information_enabled(6, actor.id())
	assert_true(enabled)
	enabled = service.is_information_enabled(6, next.id())
	assert_false(enabled)
	var enemy: BattleUnit = session.battle.sides[1].units[0]
	enemy.crew = 0
	enabled = service.is_information_enabled(5, actor.id())
	assert_false(enabled)
	var picks: Array = service.list_information_targets()
	assert_eq(picks.size(), 1)


## ACC-M10-COMMAND-C21
func test_information_fleet_list_does_not_filter_viewport() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var service: CombatService = session.ctx.services.combat
	service._battle = session.battle
	session.battle.sides[1].units[0].position = Vector2i(0, 0)
	var rows: Array = service.list_information_fleets()
	assert_eq(rows.size(), 1)
	var enemy: BattleSide = rows[0]
	assert_eq(enemy.fleet_uid, session.battle.sides[1].fleet_uid)


## RC-270：攻方援军与玩家同阵营（side.index % 2），不进敌舰队情报、不算视窗外敌舰，另列为友军。
func test_allied_reinforcement_counts_as_player_camp() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var service: CombatService = session.ctx.services.combat
	service._battle = session.battle
	var ally: BattleSide = BattleSide.new()
	ally.index = 2
	ally.fleet_uid = 4242
	var ship: BattleUnit = BattleUnit.new()
	ship.side = 2
	ship.durability = 10
	ship.crew = 5
	ship.position = session.battle.viewport.end + Vector2i(3, 3)
	ally.units.append(ship)
	session.battle.sides.append(ally)
	assert_true(service.is_player_camp(session.battle.sides[0]), "玩家一方")
	assert_true(service.is_player_camp(ally), "同为偶数边的援军是友军")
	assert_false(service.is_player_camp(session.battle.sides[1]), "奇数边是敌方")
	var enemies: Array[BattleSide] = service.list_information_fleets()
	assert_eq(enemies.size(), 1, "敌舰队情报不列友军")
	assert_eq(enemies[0], session.battle.sides[1])
	var allies: Array[BattleSide] = service.list_ally_fleets()
	assert_eq(allies.size(), 1)
	assert_eq(allies[0], ally)
	assert_false(ship.position in service.list_offscreen_enemy_cells(), "友军不出敌舰方位箭头")


## ACC-M10-COMMAND-C23
func test_operation_status_uses_order_priority_and_target_identity() -> void:
	var target: BattleUnit = BattleUnit.new()
	target.role = 0x80
	target.ordinal = 2
	var refs: Array[TextRef] = InformationPanelRules.status(
		{"flagship": false, "orders": 0x9f, "target": target}
	)
	var ids: Array[StringName] = []
	for ref: TextRef in refs:
		ids.append(ref.id)
	assert_eq(
		ids,
		[
			&"dos-zh:MAIN.EXE:byte:00046026",
			&"dos-zh:MAIN.EXE:byte:00046038",
			&"dos-zh:MAIN.EXE:byte:00046044",
			&"dos-zh:MAIN.EXE:byte:00046050",
			&"dos-zh:MAIN.EXE:byte:00046060",
			&"dos-zh:MAIN.EXE:byte:00046066"
		]
	)
	var serial: TextRef = refs[5].args[0]
	assert_eq(serial.id, &"dos-zh:MAIN.EXE:byte:0003D60C")


## ACC-M10-COMMAND-C25
func test_enemy_information_requires_viewport_and_filters_each_map_boundary() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var service: CombatService = session.services.combat
	service._battle = session.battle
	var actor: BattleUnit = session.battle.sides[0].units[0]
	var enemy: BattleUnit = session.battle.sides[1].units[0]
	var before: Dictionary = session.state.to_dict()
	for outside: Vector2i in [
		session.battle.viewport.position - Vector2i(1, 0),
		session.battle.viewport.end - Vector2i(0, 1),
		session.battle.viewport.end - Vector2i(1, 0)
	]:
		enemy.position = outside
		assert_false(service.is_information_enabled(5, actor.id()))
		assert_true(service.list_information_targets().is_empty())
	enemy.position = session.battle.viewport.position
	assert_true(service.is_information_enabled(5, actor.id()))
	assert_eq(service.list_information_targets(), [enemy], "可见己船不能成为他船候选")
	enemy.orders |= 0x40
	assert_false(service.is_information_enabled(5, actor.id()))
	assert_true(service.list_information_targets().is_empty())
	enemy.orders &= ~0x40
	enemy.durability = 0
	assert_false(service.is_information_enabled(5, actor.id()))
	assert_true(service.list_information_targets().is_empty())
	assert_eq(session.state.to_dict(), before)
