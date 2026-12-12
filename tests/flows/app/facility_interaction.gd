# 六设施测试：显示自动继续，选择显式队列；记录模板与金额，不模拟任何业务规则。
class_name FacilityInteraction
extends ScriptedInteraction

var choices: Array[Choice] = []
var questions: Array[TextRef] = []
var on_show: Callable
var cancel_text_id: StringName
var cancelled_displays: int = 0
var name_prompts: Array[TextRef] = []


func _init() -> void:
	super([], Callable())


func next() -> Choice:
	if not choices.is_empty():
		return choices.pop_front()
	var result: Choice = Choice.new()
	result.cancelled = true
	return result


func show_text(ref: TextRef) -> Choice:
	texts.append(ref)
	if on_show.is_valid():
		on_show.call()
	if ref.id == cancel_text_id:
		cancelled_displays += 1
		return Choice.cancel()
	return Choice.answer(1)


## 剧情 C7 与显示同样自动继续；页末文字命中 cancel_text_id 时按取消计。
func wait_continue(page: Array[TextRef]) -> Choice:
	pages.append(page.duplicate())
	if on_show.is_valid():
		on_show.call()
	var last: TextRef = null if page.is_empty() else page.back()
	if last != null and last.id == cancel_text_id:
		cancelled_displays += 1
		return Choice.cancel()
	return Choice.answer(1)


func choose(menu: MenuSpec) -> Choice:
	menus.append(menu)
	return next()


func confirm(ref: TextRef) -> Choice:
	questions.append(ref)
	return next()


func input_number(ref: TextRef, _minimum: int, _maximum: int) -> Choice:
	number_prompts.append(ref)
	return next()


func input_name(ref: TextRef, _maximum: int, initial: TextRef = null) -> Choice:
	name_prompts.append(ref)
	# 父类的 name_initials：每次命名框的预填（RC-353 核预填船型名）。
	name_initials.append(initial)
	return next()
