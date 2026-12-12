# #74 / M10-B-RESULT：结果8为局部取消，不能直接终止清算的FlowResult。
class_name BattleOutcome
extends RefCounted

enum Kind { VICTORY, NIGHT, FLED, DEFEAT, CANCELLED, SURRENDER }
var result_code: int = 0
var kind: Kind = Kind.VICTORY
var flow_result: FlowResult = FlowResult.make()
var pre_result: int = -1


static func make(code: int, flow: FlowResult = null) -> BattleOutcome:
	var result: BattleOutcome = BattleOutcome.new()
	result.result_code = code
	match code:
		1:
			result.kind = Kind.NIGHT
		3:
			result.kind = Kind.FLED
		5, 7:
			result.kind = Kind.DEFEAT
		8:
			result.kind = Kind.CANCELLED
		9:
			result.kind = Kind.SURRENDER
	if flow != null:
		result.flow_result = flow
	return result
