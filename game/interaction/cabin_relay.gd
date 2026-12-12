# A3 ⑧ 改造舱室一屏的作答中继（定稿帧 12）：规则层照原版顺序问（收费时报价确认 274 → 船员舱 → 炮舱 →
# 拆炮说明 → 确认 260），界面在第一问时整屏显示 CabinView，玩家按“确定”后把两值记下，后面几问按原顺序直接作答；
# 按“取消”等于第一问取消（274 答“否”，或船员舱数量取消）。遇到不在这串里的问话就让出，照常问。
class_name CabinRelay
extends RefCounted

var spec: CabinSpec
var done: bool = false
var _shown: bool = false
var _crew: int = 0
var _guns: int = 0


func _init(cabins: CabinSpec) -> void:
	spec = cabins


## kind 取 &"confirm"、&"number"、&"text"。返回 null 表示这问不归它管（中继随即作废）。
func answer(kind: StringName, ref: TextRef, ui: GameUi) -> Choice:
	var result: Choice = null
	match kind:
		&"confirm":
			result = await _confirm(ref, ui)
		&"number":
			result = await _number(ref, ui)
		&"text":
			if ref.id == &"ui:shipyard.guns_removed" and _shown:
				result = Choice.answer()
	if result == null:
		done = true
	return result


func _confirm(ref: TextRef, ui: GameUi) -> Choice:
	var code: int = _code(ref)
	if code == 274 and not _shown:
		var first: Choice = await _show(ui)
		if first.cancelled:
			done = true
			return Choice.answer(0)
		return Choice.answer(1)
	if code == 260 and _shown:
		done = true
		return Choice.answer(1)
	return null


func _number(ref: TextRef, ui: GameUi) -> Choice:
	if ref.id == &"ui:shipyard.crew_capacity":
		if not _shown:
			var picked: Choice = await _show(ui)
			if picked.cancelled:
				done = true
				return picked
		return Choice.answer(_crew)
	if ref.id == &"ui:shipyard.gun_capacity" and _shown:
		return Choice.answer(_guns)
	return null


func _show(ui: GameUi) -> Choice:
	_shown = true
	var picked: Choice = await ui.choose(spec)
	if not picked.cancelled:
		_crew = picked.value
		_guns = picked.text.to_int() if picked.text.is_valid_int() else spec.guns
	return picked


static func _code(ref: TextRef) -> int:
	if ref == null or ref.id != &"ui:shipyard.confirm" or ref.args.is_empty():
		return -1
	var first: Variant = ref.args[0]
	return first if first is int else -1
