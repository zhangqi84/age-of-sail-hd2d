# #73 / 中文AI16分派45FE6；继承已核40A830，失败路径仍进入实际位置攻击。
class_name AiTurnFlow
extends RefCounted


static func run(session: BattleSession, unit: BattleUnit) -> void:
	if not unit.can_act() or not session.owns():
		return
	var battle: BattleState = session.battle
	var head: BattleUnit = battle.sides[unit.side].units[0]
	var ship: Ship = session.state.ship(head.ship_uid)
	if ship == null:
		session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return
	var stats: CombatStats = CombatStats.for_captain(session.state, unit.captain_id)
	if stats == null:
		session.warn_once(&"combat.captain_missing")
		session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return
	AiRules.morale(battle, unit, ship.crew_capacity)
	var scores: AiScores = AiScores.new()
	scores.calculate(battle, unit, stats)
	var goal: Vector2i = AiDestination.select(battle, unit, scores)
	if (
		goal == unit.position
		and (unit.orders & 15) >= 8
		and CombatGeometry.edge(goal)
		and (battle.map.tiles[AiScores.index(goal)] & 0x80) == 0
	):
		# 中文F009撤离后，F5F9仍调用1374F建路径、F5FD调用F4D5原地转向。
		CommandRules.leave(battle, unit)
	var path: PackedByteArray
	if goal == unit.position:
		var facing: Vector2i = goal
		var enemies: Array[BattleUnit] = AiScores.opponents(battle, unit.side)
		if not enemies.is_empty():
			facing = enemies[0].position
		for enemy: BattleUnit in enemies:
			if (unit.orders & 0x80) and enemy.id() == unit.target_uid:
				facing = enemy.position
				break
		path = PackedByteArray(
			[AiRules.stationary_direction(unit, facing, scores.flags[AiScores.index(goal)])]
		)
	else:
		path = PathRules.new().find(
			unit,
			battle.map,
			goal,
			scores.flags[AiScores.index(goal)] & 15,
			battle.wind_strength,
			battle.wind_direction,
			stats
		)
	var positions: Array[Vector2i] = PathRules.execute(
		unit,
		battle.map,
		path,
		goal,
		MovementRules.turn_rate(unit.rudder, stats.seamanship, stats.nav_level)
	)
	session.ctx.events.emit(
		&"combat.moved", {"id": unit.id(), "positions": positions, "direction": unit.direction}
	)
	# AI不重置逻辑视窗；攻击取执行后的实际格，空路径不提前退出。
	var target: BattleUnit = AiRules.choose_attack(
		battle, unit, scores.flags[AiScores.index(unit.position)]
	)
	if target != null:
		await AttackFlow.run(session, unit, target)
