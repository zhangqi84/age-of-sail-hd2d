# 验收：无（RC-422 回归：正式装配下键盘打开按键设置页、再点鼠标，提示条限帧内换成鼠标键帽并重新居中，流程不卡）
# 出处：RC-422 本机开窗拍图时，改后版本在“键盘打开按键设置页后鼠标中键点一下”之后 900 秒无输出被超时杀掉。
# 本用例在正式装配（main.tscn＋发布配置，UiWalkTest 底座）下走同一串真实输入，每步都限帧等待并断言，卡住就判失败。
# 需要真实内容：服务器 rgut 设 NEWKOUKAI2_DATA；没有时记待定。
extends UiWalkTest

const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720)]
## 每一步最多等这么多帧。
const LIMIT: int = 60


func test_keyboard_open_then_mouse_click_recenters_without_hang() -> void:
	if not ready_to_walk():
		return
	session.phase = GameFlow.Phase.TITLE
	var saved: StringName = HdKeyHints.last_device
	for pixels: Vector2i in SIZES:
		get_window().size = pixels
		for frame: int in 10:
			await get_tree().process_frame
		await _walk(pixels)
	HdKeyHints.last_device = saved


func _walk(pixels: Vector2i) -> void:
	var tag: String = "%dx%d" % [pixels.x, pixels.y]
	var panel: PreferencesPanel = main.presentation.preferences_panel
	_key(KEY_F12, true)
	_key(KEY_F12, false)
	assert_true(await _until(func() -> bool: return panel.visible), "%s 设置页打开" % tag)
	var entry: Button = panel.find_child("InputBindings", true, false) as Button
	entry.grab_focus()
	await get_tree().process_frame
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	var shown: Callable = func() -> bool:
		var page: Control = panel.find_child("HdBindingPage", true, false) as Control
		return page != null and page.is_visible_in_tree()
	assert_true(await _until(shown), "%s 按键设置页打开" % tag)
	var page: HdBindingPage = panel.find_child("HdBindingPage", true, false) as HdBindingPage
	if page == null:
		return
	var bar: HdKeyHints = page._hints
	assert_eq(bar.device, &"keyboard", "%s 键盘打开就是键盘键帽" % tag)
	_middle_click(Vector2(pixels) * Vector2(0.5, 0.06))
	var mouse: Callable = func() -> bool: return bar.device == &"mouse"
	assert_true(await _until(mouse), "%s 点鼠标后 %d 帧内换成鼠标键帽（不卡住）" % [tag, LIMIT])
	var middle: float = bar.position.x + bar.size.x * 0.5
	assert_almost_eq(middle, bar._fit_safe.get_center().x, 1.0, "%s 换成鼠标后仍居中" % tag)
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	assert_true(await _until(func() -> bool: return not page.visible), "%s 按键设置页关上" % tag)
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	assert_true(await _until(func() -> bool: return not panel.visible), "%s 设置页关上" % tag)


## 每帧查一次，LIMIT 帧内成立返回真；超时返回假（由调用处断言）。
func _until(check: Callable) -> bool:
	for frame: int in LIMIT:
		await get_tree().process_frame
		if check.call():
			return true
	return false


func _key(code: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	get_viewport().push_input(event, true)


func _middle_click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_MIDDLE
		click.position = at
		click.global_position = at
		click.pressed = down
		get_viewport().push_input(click, true)
