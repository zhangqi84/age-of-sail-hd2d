# 需求：REQ-M13-PRESENT   验收：无（RC-369 进退设施掉帧）
# 原因：设施画面让 HUD 让出、恢复各整层 _layout 一次，每次约 42 毫秒。条件没变时只切显隐；
# 另建一份照旧每次整层排版的 HUD 走同样步骤，核对恢复后逐控件相同；窗口、倍率、皮肤、文字变过时补排。
extends GutTest

var _hud: GameHud
var _twin: GameHud
var _factor: float = 1.0
var _size: Vector2i


func before_each() -> void:
	_factor = UiScale.factor
	_size = get_tree().root.size
	_hud = _build()
	_twin = _build()
	await wait_process_frames(2)


func after_each() -> void:
	UiScale.factor = _factor
	get_tree().root.size = _size


func _build() -> GameHud:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	hud.set_phase(GameFlow.Phase.PORT)
	hud.set_labels(["情报", "人事", "指令", "随身物", "系统"] as Array[String], true, "菜单")
	hud.set_status("里斯本", ["5月17日", "1,000 金币"] as Array[String])
	hud.set_goal(func(ref: TextRef) -> String: return str(ref.id), TextRef.ui("goal.caption"))
	hud._layout()
	return hud


func test_unchanged_round_trip_skips_layout() -> void:
	var laid: Array = _hud._laid_out
	_hud.set_suppressed(true)
	assert_false(_hud.visible)
	assert_same(_hud._laid_out, laid, "让出时不整层重排")
	_hud.set_suppressed(false)
	assert_true(_hud.visible)
	assert_same(_hud._laid_out, laid, "恢复时不整层重排")
	await _old_round_trip()
	_same_as_twin("条件没变")


func test_money_spent_inside_shows_without_layout() -> void:
	_hud.set_suppressed(true)
	_old_hide()
	var laid: Array = _hud._laid_out
	for hud: GameHud in [_hud, _twin]:
		hud.set_status("里斯本", ["5月17日", "900 金币"] as Array[String])
	_hud.set_suppressed(false)
	assert_same(_hud._laid_out, laid)
	_old_show()
	await wait_process_frames(2)
	_same_as_twin("隐藏期间花钱")


func test_scale_changed_while_hidden_lays_out_again() -> void:
	_hud.set_suppressed(true)
	_old_hide()
	UiScale.factor = _factor * 1.5
	await _assert_fresh("倍率（字号）")


func test_skin_changed_while_hidden_lays_out_again() -> void:
	_hud.set_suppressed(true)
	_old_hide()
	var art: ArtResolver = ArtResolver.new()
	_hud._art = art
	_twin._art = art
	await _assert_fresh("皮肤")


func test_labels_changed_while_hidden_lays_out_again() -> void:
	_hud.set_suppressed(true)
	_old_hide()
	for hud: GameHud in [_hud, _twin]:
		hud.set_labels(["情報", "人事", "指令", "隨身物", "系統"] as Array[String], true, "選單")
	await _assert_fresh("语言")


func test_window_resized_while_hidden_lays_out_again() -> void:
	_hud.set_suppressed(true)
	_old_hide()
	get_tree().root.size = _size + Vector2i(320, 180)
	await _assert_fresh("窗口尺寸")


## 命令列开着进设施：照旧整层排版并收起。
func test_open_menu_still_lays_out_closed() -> void:
	_hud.city_menu.open = true
	_hud._layout()
	var laid: Array = _hud._laid_out
	_hud.set_suppressed(true)
	assert_not_same(_hud._laid_out, laid)
	_hud.set_suppressed(false)
	assert_false(_hud.command_panel.visible)
	await _old_round_trip()
	_same_as_twin("命令列开着")


func _assert_fresh(what: String) -> void:
	var laid: Array = _hud._laid_out
	_hud.set_suppressed(false)
	assert_not_same(_hud._laid_out, laid, "%s变过要补排" % what)
	_old_show()
	await wait_process_frames(2)
	_same_as_twin(what)


## 改前的写法：让出、恢复都整层排版。
func _old_hide() -> void:
	_twin._suppressed = true
	_twin.set_phase(_twin._phase)


func _old_show() -> void:
	_twin._suppressed = false
	_twin.set_phase(_twin._phase)


func _old_round_trip() -> void:
	_old_hide()
	_old_show()
	await wait_process_frames(2)


func _same_as_twin(what: String) -> void:
	assert_gt(_shape(_hud).size(), 3, "有控件可比")
	assert_eq(_shape(_hud), _shape(_twin), "%s：与整层重排逐控件相同" % what)


## 看得见的控件一行一个：类名、矩形、文字（港内不显示的舰队栏等，进海 set_phase 会重排，不比）。
func _shape(hud: GameHud) -> PackedStringArray:
	var rows: PackedStringArray = []
	for node: Node in hud.find_children("*", "Control", true, false):
		var control: Control = node as Control
		if not control.is_visible_in_tree():
			continue
		var raw: Variant = control.get(&"text")
		var text: String = raw if raw is String else ""
		rows.append("%s %s %s" % [control.get_class(), control.get_global_rect(), text])
	return rows
