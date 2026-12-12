# #74：中文10B0E调用0F55E，继承主队先0后1结束判定；结果0本身不表示仍在战斗。
class_name ResultRules
extends RefCounted


static func check(battle: BattleState) -> int:
	# 中文F55E首门保留已有非零结果；CB5未来给出6/7时不能被旗舰判定覆盖。
	if battle.result_code != 0:
		return battle.result_code
	for index: int in 2:
		var side: BattleSide = battle.sides[index]
		if side.units.is_empty():
			Diagnostics.warn(&"combat.empty_primary")
			return 8
		var head: BattleUnit = side.units[0]
		if not head.can_act():
			var code: int = 5 if side.is_player else 4
			return code - (2 if head.orders & 0x40 else 0)
	return -1
