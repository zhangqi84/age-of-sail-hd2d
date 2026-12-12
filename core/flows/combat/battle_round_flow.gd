# #73：每轮40序位（船序号外层、四方内层），空序位也交给TM4。
class_name BattleRoundFlow
extends RefCounted


static func run(session: BattleSession) -> int:
	if session.state.calendar.tick >= 63:
		return 1
	var code: int = ResultRules.check(session.battle)
	if code >= 0:
		return code
	session.battle.round_number += 1
	for ordinal: int in ShipRules.ACTIVE_CAPACITY:
		for side: BattleSide in session.battle.sides:
			session.battle.round_seq = ordinal * 4 + side.index
			if ordinal < side.units.size():
				var unit: BattleUnit = side.units[ordinal]
				if unit.can_act():
					if side.is_player and ordinal == 0:
						await PlayerTurnFlow.run(session, unit)
					else:
						await AiTurnFlow.run(session, unit)
				if not session.owns():
					return 8
				code = ResultRules.check(session.battle)
				if code >= 0:
					return code
			if session.services.calendar != null:
				session.services.calendar.battle_round(session.battle.round_seq)
			else:
				session.warn_once(&"combat.calendar_unwired")
				session.result = FlowResult.make(FlowResult.Kind.CANCELLED)
				return 8
			session.ctx.events.emit(&"combat.round", {"seq": session.battle.round_seq})
			if not session.owns():
				return 8
	return -1
