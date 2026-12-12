# 验收：无（#273 旧城市流程测试的显式终止输入；不改变普通取消协议）。
# stop_walk只替换owner身份，保留原字段对象与三RNG；非法日期边界不能走严格存档反序列化。
extends ScriptedInteraction

var _context: WeakRef


func bind_context(ctx: FlowContext) -> void:
	_context = weakref(ctx)


func city_input() -> CityCommand:
	var answer: Dictionary = await _next("city_input")
	if answer.get("stop_walk", false):
		var ctx: FlowContext = _context.get_ref() if _context != null else null
		if ctx == null:
			_fail("stop_walk缺少有效FlowContext")
			return CityCommand.new()
		var owner: GameState = ctx.state
		var replacement: GameState = GameState.new()
		for property: Dictionary in owner.get_property_list():
			var usage: int = property.get("usage", 0)
			if usage & PROPERTY_USAGE_SCRIPT_VARIABLE != 0:
				var key: String = property.name
				replacement.set(key, owner.get(key))
		ctx.state = replacement
		return CityCommand.new()
	# 无stop_walk标记时，普通输入（含cancelled）完全保留ScriptedInteraction的应答语义。
	var result: CityCommand = CityCommand.new()
	var action: String = answer.get("action", "")
	result.action = StringName(action)
	result.value = answer.get("choose", 0)
	result.wait_units = answer.get("wait_units", 0)
	result.cancelled = answer.get("cancelled", false)
	return result
