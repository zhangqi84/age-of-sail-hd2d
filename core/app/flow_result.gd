# GAME_OVER.value为中文MAIN1C84F参数：0..5主线、0F爵位到顶、10退休、
# 18暴风沉船、19船员耗尽、1A海战失利；原因等补充数据放data。
class_name FlowResult
extends RefCounted
enum Kind { OK, CANCELLED, GAME_OVER, RETURN_TO_TITLE, LOAD_REQUESTED }
var kind: Kind = Kind.OK
var value: int = 0
var data: Dictionary = {}


static func make(result_kind: Kind = Kind.OK, result_value: int = 0) -> FlowResult:
	var result: FlowResult = FlowResult.new()
	result.kind = result_kind
	result.value = result_value
	return result
