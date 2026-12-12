# K13 AP-1：测试适配器；失败回调接 GutTest.fail_test，使顺序偏差成为测试失败。
class_name ScriptedInteraction
extends Interaction
# 只作终止屏障，永不发出；quit 生效前不能把取消继续交回忙循环。
signal aborted
var texts: Array[TextRef] = []
## 每次数额输入的提示（不记入 texts）。
var number_prompts: Array[TextRef] = []
## C8 追加的文字（同时记入 texts）；不消费应答。
var appended: Array[TextRef] = []
## 每次 C7 等待收到的页（自上次边界以来追加的文字）。
var pages: Array[Array] = []
var menus: Array[MenuSpec] = []
var number_limits: Array[Vector2i] = []
## 每次数额输入的预填值（-1 为从下限起，RC-064/RC-083）。
var number_initials: Array[int] = []
## 每次确认框的问句（含现代追加说明时为外层 TextRef）。
var confirm_questions: Array[TextRef] = []
## 每次确认框带的确认卡（没有为 null，RC-228）。
var confirm_cards: Array[ConfirmCardSpec] = []
## 每次数额输入的“现有”说明与随数量变化的一行（RC-228）。
var number_statuses: Array[TextRef] = []
## 每次数量输入的标题下两栏行（含 A3 船-14 警示行、船-15 进度行）。
var number_rows: Array[Array] = []
var number_results: Array[Callable] = []
var name_limits: Array[int] = []
## 每次姓名输入收到的预填值（null 为空框）。
var name_initials: Array[TextRef] = []
var mismatches: Array[String] = []
## ART-12：每次头像调用 [类别, 编号, 位置, 调用时已显示的正文条数]。
var portraits: Array[Array] = []
## [演出种类, 原版延时, 此前已显示的正文条数]。
var blackouts: Array[Array] = []
var _answers: Array[Dictionary] = []
var _failure: Callable
var _number_initial: int = -1


func _init(answers: Array[Dictionary], failure: Callable) -> void:
	_answers = answers.duplicate(true)
	_failure = failure


func remaining() -> int:
	return _answers.size()


func _next(expected: String) -> Dictionary:
	if _answers.is_empty():
		_fail("缺少应答：" + expected)
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		if tree != null:
			tree.quit(1)
		await aborted
		return {"cancelled": true}
	var response: Dictionary = _answers.pop_front()
	if response.get("expect", "") != expected:
		_fail("应答顺序不符：期望 %s，实际 %s" % [response.get("expect"), expected])
		return {"cancelled": true}
	return response


func _fail(message: String) -> void:
	mismatches.append(message)
	_failure.call(message)


func _choice(key: String) -> Choice:
	var answer: Dictionary = await _next(key)
	var selected: int = answer.get("choose", 0)
	var waits: int = answer.get("wait_units", 0)
	var result: Choice = Choice.answer(selected, waits)
	result.cancelled = answer.get("cancelled", false)
	result.text = answer.get("text", "")
	return result


func choose(menu: MenuSpec) -> Choice:
	menus.append(menu)
	return await _choice(String(menu.id))


func confirm(question: TextRef) -> Choice:
	confirm_questions.append(question)
	return await _choice("confirm:" + String(question.id))


func set_number_initial(value: int) -> void:
	_number_initial = value


func set_confirm_card(card: ConfirmCardSpec) -> void:
	confirm_cards.append(card)


func set_number_rows(rows: Array[Array]) -> void:
	number_rows.append(rows.duplicate())


func set_number_heading(_title: TextRef, status: TextRef, result_line: Callable) -> void:
	number_statuses.append(status)
	number_results.append(result_line)


func input_number(prompt: TextRef, min_v: int, max_v: int) -> Choice:
	number_initials.append(_number_initial)
	_number_initial = -1
	number_limits.append(Vector2i(min_v, max_v))
	number_prompts.append(prompt)
	var answer: Choice = await _choice("input_number:" + String(prompt.id))
	if not answer.cancelled and (answer.value < min_v or answer.value > max_v):
		_fail("数字应答超出规则提供的范围")
	return answer


func input_name(prompt: TextRef, max_cells: int, initial: TextRef = null) -> Choice:
	name_initials.append(initial)
	name_limits.append(max_cells)
	var answer: Choice = await _choice("input_name:" + String(prompt.id))
	# #121：格数契约；此处只拒绝不可能合法的负容量。
	if max_cells < 0:
		_fail("姓名容量为负")
	return answer


func show_portrait(kind: DialogPortrait.Kind, id: int, slot: DialogPortrait.Slot) -> void:
	portraits.append([kind, id, slot, texts.size()])


func blackout(kind: StringName, delay: int) -> void:
	blackouts.append([kind, delay, texts.size()])


func show_text(ref: TextRef) -> Choice:
	texts.append(ref)
	return await _choice("show_text:" + String(ref.id))


func append_text(ref: TextRef) -> void:
	texts.append(ref)
	appended.append(ref)


## C7 应答键：页内有文字时为“show_text:<页内最后一条 id>”，与旧录制的应答流兼容——
## 旧语义下每条 C8 等一次确认，原版 4198/4275 条 C8 紧接 C7，确认点一一对应；
## 不对应处（C8 后接 E9/条件/跳转，或连续 C8）会如实失配。空页为“continue”。
func wait_continue(page: Array[TextRef]) -> Choice:
	pages.append(page.duplicate())
	if page.is_empty():
		return await _choice("continue")
	var last: TextRef = page.back()
	return await _choice("show_text:" + String(last.id))


func pick_on_map(spec: MapPickSpec) -> Choice:
	return await _choice("pick_on_map:" + String(spec.id))


func city_input() -> CityCommand:
	var answer: Dictionary = await _next("city_input")
	var result: CityCommand = CityCommand.new()
	var action: String = answer.get("action", "")
	result.action = StringName(action)
	result.value = answer.get("choose", 0)
	result.wait_units = answer.get("wait_units", 0)
	result.cancelled = answer.get("cancelled", false)
	return result


func sea_input() -> SeaCommand:
	var answer: Dictionary = await _next("sea_input")
	var result: SeaCommand = SeaCommand.new()
	var action: String = answer.get("action", "")
	result.action = StringName(action)
	result.value = answer.get("choose", 0)
	result.wait_units = answer.get("wait_units", 0)
	result.cancelled = answer.get("cancelled", false)
	return result


func battle_input(spec: BattleInputSpec) -> BattleCommand:
	var answer: Dictionary = await _next("battle_input" + ":" + String(spec.id))
	var result: BattleCommand = BattleCommand.new()
	var action: String = answer.get("action", "")
	result.action = StringName(action)
	result.value = answer.get("choose", 0)
	result.wait_units = answer.get("wait_units", 0)
	result.cancelled = answer.get("cancelled", false)
	return result


func duel_input(spec: DuelInputSpec) -> DuelCommand:
	var answer: Dictionary = await _next("duel_input" + ":" + String(spec.id))
	var result: DuelCommand = DuelCommand.new()
	var action: String = answer.get("action", "")
	result.action = StringName(action)
	result.value = answer.get("choose", 0)
	result.wait_units = answer.get("wait_units", 0)
	result.cancelled = answer.get("cancelled", false)
	return result
