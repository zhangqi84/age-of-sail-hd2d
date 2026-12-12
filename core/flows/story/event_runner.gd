# gdlint: disable=max-returns
# K11 ST-3：图执行器；节点图是项目格式，不解释原版字节码或地址。
class_name EventRunner
extends RefCounted
var current_port: int = -1
## RC-231：这次是设施里的店员对白，不发剧情开始、结束事件，画面留在设施里。
var in_facility: bool = false
## RC-464：正在执行的剧情层数（含设施内店员对白、不发开始事件的那种）。表现层据此把“返回标题”置灰；
## 只读查询，不参与规则。
var running: int = 0
var text_service: TextService
var text_entries: Dictionary = {}
var text_context: StoryTextContext = StoryTextContext.new()
## C4：每句台词的说话人、头像、名牌统一解析（由 StoryService 注入，StoryCatalog 装入说话人表）。
## 不在这里 new：EventRunner 与 StageResolver 经 DialogPortrait、Services 互相引用，类体初始化会打断解析。
var stage: StageResolver
var last_ending_state: GameState
var last_ending_node: String = ""
## 格式缓冲 4702C8 的会话内副本（save-ownership-contract：不在存档主体）。只存内存，
## 归属的 GameState 换掉（新游戏、读档）即失效，不从存档恢复、不猜读档后的残留内容。
var last_formatted_ref: TextRef
## 对话窗口栈跨事件保留（原版事件入口不重置窗口）；与格式缓冲同样只存内存、换状态即重建。
var windows: StoryWindowStack = StoryWindowStack.new()
var _formatted_owner: GameState
var _windows_owner: GameState
var _warned: Dictionary[String, bool] = {}


## RC-049：城内活动触发的剧情（town_activity_N）发生在第 N 号建筑里；演出层据此垫室内背景。
## 奥托开场就在伦敦王宫里开始，没有进门事件。不是城内活动时返回 -1。
static func trigger_building(entry: Dictionary) -> int:
	var trigger: Dictionary = entry.get("trigger", {})
	if trigger.get("kind", "") != "town_context":
		return -1
	var params: Dictionary = trigger.get("params", {})
	var activity: String = str(params.get("activity", ""))
	if not activity.begins_with("town_activity_"):
		return -1
	var number: String = activity.trim_prefix("town_activity_")
	return number.to_int() if number.is_valid_int() else -1


func run(ctx: FlowContext, script: Dictionary, entry: Dictionary, scope: String = "") -> FlowResult:
	if TaskNativeFlow.debt_debtor_missing(ctx, entry):
		var skipped: FlowResult = FlowResult.make()
		skipped.data["path"] = [] as Array[String]
		skipped.data["normal_return"] = true
		return skipped
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var bank_scope: String = (
		scope if not scope.is_empty() else StoryProjection._text(entry["scope"])
	)
	var bank: StoryVars = StoryVars.new(ctx.state.story, bank_scope)
	bank.enter()
	var fields: StoryProjection = StoryProjection.new(ctx, bank)
	fields.current_port = current_port
	fields.text_context = text_context
	fields.reference_addresses = script.get("reference_addresses", {})
	var exits: ExitRequests = ExitRequests.new()
	var native: StoryNativeFlow = StoryNativeFlow.new(ctx, bank, fields, exits, _warned)
	native.text_service = text_service
	native.text_entries = text_entries
	native.random_source = ctx.rng.ext if bank_scope.contains(":") else ctx.rng.story
	native.formatted_ref = last_formatted_ref if _formatted_owner == owner else null
	if _windows_owner != owner:
		windows = StoryWindowStack.new()
		_windows_owner = owner
	native.windows = windows
	native.stage = stage
	native.event_key = StageResolver.event_key(str(entry.get("id", "")))
	var nodes: Dictionary = script["nodes"]
	var cursor: String = entry["start"]
	var path: Array[String] = []
	var result: FlowResult = FlowResult.make()
	running += 1
	if not in_facility:
		var started: Dictionary = {"entry": entry["id"]}
		var building: int = trigger_building(entry)
		if building >= 0:
			started["building_id"] = building
		ctx.events.emit(&"story.event_started", started)
	while not cursor.is_empty():
		if ctx.state != owner or ctx.services != services:
			result = FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			break
		if not nodes.has(cursor):
			fields.fail_reference(&"story.node_missing")
			break
		# 损坏/人工无限循环的资源守卫，不用于修改正常规则或随机消费。
		if path.size() >= 1000000:
			fields.fail_reference(&"story.execution_limit")
			break
		path.append(cursor)
		var node: Dictionary = nodes[cursor]
		fields.warn_pending(node)
		var successors: Array = node["successors"]
		var branch: int = 0
		match node["op"]:
			"end":
				break
			"jump":
				pass
			"assign", "assign_text":
				var value: Variant = fields.evaluate(StoryProjection._record(node["value"]))
				if node["op"] == "assign" and value is int:
					var width: int = node.get("value_width_bits", 16)
					value = (
						IntOps.u8(StoryProjection._integer(value))
						if width == 8
						else IntOps.u16(StoryProjection._integer(value))
					)
				if fields.valid:
					fields.write(StoryProjection._record(node["target"]), value)
			"arithmetic":
				_arithmetic(node, fields)
			"if":
				branch = 0 if _condition(StoryProjection._record(node["condition"]), fields) else 1
			"capture_array_index", "select_array_element":
				_array_select(node, fields, bank)
			"say":
				var answer: Choice = await ctx.ui.show_text(
					native.text_ref(StoryProjection._text(node["text_id"]))
				)
				if answer.cancelled:
					result = FlowResult.make(FlowResult.Kind.CANCELLED)
			"choose":
				var options: Array[MenuOption] = []
				for option: Dictionary in node["options"]:
					options.append(
						MenuOption.make(
							StoryProjection._integer(option["value"]),
							native.text_ref(StoryProjection._text(option["text_id"]))
						)
					)
				var menu: MenuSpec = MenuSpec.make(&"story.choice", options)
				if owner.player != null:
					menu.context["person_id"] = owner.player.hero_id
				var answer: Choice = await ctx.ui.choose(menu)
				if ctx.state != owner or ctx.services != services:
					running = maxi(0, running - 1)
					return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
				if answer.cancelled:
					result = FlowResult.make(FlowResult.Kind.CANCELLED)
				else:
					fields.write(StoryProjection._record(node["target"]), answer.value)
			"call_service":
				_call_service(ctx, node, fields)
			"native":
				result = await native.run(node)
				# 缓冲写入不随事件取消回滚；换状态后由归属检查使其失效。
				last_formatted_ref = native.formatted_ref
				_formatted_owner = owner
				if result.data.get("reason", "") == "ending":
					last_ending_state = owner
					last_ending_node = cursor
			_:
				fields.fail_reference(&"story.op_unknown")
		# DEC-MODERNIZE 现代插句表：在指定节点（等键）执行完之后插一句；只等键，不取随机、不改状态。
		if fields.valid and result.kind == FlowResult.Kind.OK:
			var entry_id: String = entry["id"]
			for row: Dictionary in StoryModernInserts.after(entry_id, cursor):
				# 只插在等键（C7）之后，否则会和原版还没收尾的一页拼在一起。
				if node["op"] != "native" or node.get("command", "") != "c7":
					Diagnostics.warn(
						&"story.modern_insert_not_after_wait", {"event": entry_id, "after": cursor}
					)
					continue
				result = await native.modern_insert(row)
				if result.kind != FlowResult.Kind.OK:
					break
		if ctx.state != owner or ctx.services != services:
			result = FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if not fields.valid or result.kind != FlowResult.Kind.OK:
			break
		cursor = successors[branch] if successors.size() > branch else ""
	if not fields.valid:
		result = FlowResult.make(FlowResult.Kind.CANCELLED)
		result.data["reason"] = "diagnostic_error"
	# F4不返回原解释器尾部；中断不擅自提交未完成的延后推进。
	if result.kind == FlowResult.Kind.OK:
		exits.apply(ctx.state.story, bank_scope)
	result.data["path"] = path
	result.data["normal_return"] = exits.normal_return
	running = maxi(0, running - 1)
	if not in_facility:
		ctx.events.emit(&"story.event_finished", {"entry": entry["id"], "kind": result.kind})
	return result


func _arithmetic(node: Dictionary, fields: StoryProjection) -> void:
	var target: Dictionary = node["target"]
	var left: Variant = fields.evaluate(target)
	var right: Variant = fields.evaluate(StoryProjection._record(node["value"]))
	if not right is int:
		fields.fail_reference(&"story.arithmetic_operand")
		return
	if left is Dictionary:
		var reference: Dictionary = left
		var view: Dictionary = reference["view"]
		var names: Array[String] = []
		for part: Dictionary in view["parts"]:
			names.append(part["field"])
		names.sort()
		var cases: Array = node.get("reference_cases", [])
		for candidate: Dictionary in cases:
			if names == candidate["when_fields"] and right == candidate["operand"]:
				var selected: Dictionary = candidate["select_view"]
				reference["view"] = selected.duplicate(true)
				fields.write(target, reference)
				return
		# #322：无匹配分支时原版只是对变量里的地址做16位运算；按地址表换成数值后继续。
		var address: int = fields.reference_address(reference)
		if address < 0:
			fields.fail_reference(&"story.reference_shift_unmatched")
			return
		left = address
	if not left is int:
		fields.fail_reference(&"story.arithmetic_operand")
		return
	var a: int = left
	var b: int = right
	var number: int = 0
	match node["operator"]:
		"add":
			number = a + b
		"subtract":
			number = a - b
		"multiply":
			number = a * b
		"divide":
			if b == 0:
				# TODO(needs-research): 65535哨兵是异常数据保守策略，缺原DOS除零续行证据。
				Diagnostics.warn(&"story.division_zero_policy_pending")
				Diagnostics.error(&"story.division_by_zero")
				number = 65535
			else:
				number = IntOps.div_trunc(a, b)
		"bit_or":
			number = a | b
		"bit_and":
			number = a & b
		_:
			fields.fail_reference(&"story.operator_unknown")
			return
	fields.write(target, IntOps.u16(number))


func _condition(condition: Dictionary, fields: StoryProjection) -> bool:
	var left: Variant = fields.evaluate(StoryProjection._record(condition["left"]))
	var right: Variant = fields.evaluate(StoryProjection._record(condition["right"]))
	if left is Dictionary or right is Dictionary:
		return fields.compare_references(left, right, StoryProjection._text(condition["operator"]))
	if not left is int or not right is int:
		fields.fail_reference(&"story.condition_not_numeric")
		return false
	var a: int = left
	var b: int = right
	a = IntOps.u8(a) if condition.get("left_width_bits", 16) == 8 else IntOps.u16(a)
	b = IntOps.u8(b) if condition.get("right_width_bits", 16) == 8 else IntOps.u16(b)
	match condition["operator"]:
		"equal":
			return a == b
		"not_equal":
			return a != b
		"greater_or_equal":
			return a >= b
		"less_or_equal":
			return a <= b
	fields.fail_reference(&"story.comparison_unknown")
	return false


func _array_select(node: Dictionary, fields: StoryProjection, bank: StoryVars) -> void:
	var target: Dictionary = node["target"]
	var original: Variant = fields.evaluate(target)
	var index_value: Variant = fields.evaluate(StoryProjection._record(node["index"]))
	if not original is Dictionary or not index_value is int:
		fields.fail_reference(&"story.array_input")
		return
	var reference: Dictionary = original
	if node["op"] == "capture_array_index":
		reference["captured_index"] = index_value
		reference["capture_key"] = node["capture_key"]
	else:
		if node.get("paired", false):
			if reference.get("capture_key") != node.get("capture_key"):
				fields.fail_reference(&"story.array_capture_missing")
				return
			index_value = reference["captured_index"]
		var raw_index: int = index_value
		var modulus: int = node["index_modulus"]
		var start: int = node["initial_index"]
		reference["selected_index"] = start + IntOps.mod_trunc(raw_index, modulus)
		var array: String = node["array"]
		var view: Dictionary = reference["view"]
		var parts: Array = view["parts"]
		if parts.size() != 1:
			fields.fail_reference(&"story.array_view")
			return
		parts[0]["field"] = array + "[selected_index]"
		fields.validate_cursor(reference)
	if fields.valid:
		var name: String = target["name"]
		bank.write(name, reference)


func _call_service(ctx: FlowContext, node: Dictionary, fields: StoryProjection) -> void:
	# 内容包编译白名单唯一已核人工调用；绝不任意反射服务或引擎方法。
	if node["service"] == "EconomyService" and node["method"] == "add_money":
		if ctx.services.economy != null:
			var args: Dictionary = node["args"]
			var delta: int = args["delta"]
			var source: String = args["source"]
			ctx.services.economy.add_money(delta, StringName(source))
		else:
			Diagnostics.warn(&"story.economy_unwired")
	else:
		fields.fail_reference(&"story.service_not_registered")
