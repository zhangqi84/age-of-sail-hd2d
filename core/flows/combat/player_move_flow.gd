# #73 / MOD10:INHERITED:BUDGET_UNDO；中文FA0A成功移动/转向后才更新视窗。
class_name PlayerMoveFlow
extends RefCounted


static func run(session: BattleSession, unit: BattleUnit) -> bool:
	var battle: BattleState = session.battle
	var stats: CombatStats = CombatStats.for_captain(session.state, unit.captain_id)
	if stats == null:
		session.warn_once(&"combat.captain_missing")
		session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return false
	var plan: MovePlan = MovePlan.new(
		unit, battle.map, battle.wind_strength, battle.wind_direction, stats
	)
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.unit_uid = unit.id()
	spec.id = &"combat.move"
	while session.owns():
		var reach: Array[Dictionary] = plan.reach_pair()  # RC-412：一次遍历出两张表。
		session.ctx.events.emit(
			&"combat.move_preview",
			{
				"point": plan.point,
				"direction": plan.direction,
				"budget": plan.remaining,
				"count": plan.count,
				"reach": reach[0],
				"reach_free": reach[1]
			}
		)
		if not session.owns():
			return false
		var command: BattleCommand = await session.ctx.ui.battle_input(spec)
		if not session.owns():
			return false
		if command.cancelled:
			break
		if command.action == &"step":
			plan.append(command.value)
		elif command.action == &"undo":
			plan.undo()
		elif command.action == &"commit":
			if plan.count == 0:
				break
			var answer: Choice = await session.ctx.ui.confirm(CombatText.message(768))
			if not session.owns():
				return false
			if answer.value == 0:
				plan = MovePlan.new(
					unit, battle.map, battle.wind_strength, battle.wind_direction, stats
				)
				continue
			var positions: Array[Vector2i] = PathRules.execute(
				unit,
				battle.map,
				plan.path,
				plan.point,
				MovementRules.turn_rate(unit.rudder, stats.seamanship, stats.nav_level)
			)
			battle.center_player()
			session.ctx.events.emit(
				&"combat.moved",
				{"id": unit.id(), "positions": positions, "direction": unit.direction}
			)
			return true
	# 中文FCAC..FDEF以相邻方向选择；options.value为地图方向，原提示MESSAGE769。
	# 两个方向候选共用提示，不编造原版左右文字菜单；不加50门、不消耗预算。
	spec.id = &"combat.turn"
	spec.options = [
		MenuOption.make((unit.direction + 5) % 6, CombatText.message(769)),
		MenuOption.make((unit.direction + 1) % 6, CombatText.message(769))
	]
	while session.owns():
		var command: BattleCommand = await session.ctx.ui.battle_input(spec)
		if not session.owns() or command.cancelled:
			return false
		if command.value not in [(unit.direction + 5) % 6, (unit.direction + 1) % 6]:
			continue
		unit.direction = command.value
		unit.charge = 0
		battle.center_player()
		return true
	return false
