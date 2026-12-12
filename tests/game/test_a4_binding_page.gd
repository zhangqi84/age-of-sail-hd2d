# 需求：DEC-REBIND / A4 键-1 A（local/ui-spec/A4-其余四项分镜.md 第 4 节）   验收：ACC-M13-INPUT、ACC-X-DEVICE
# HD 皮肤按键设置页：三列一张表、键帽全列出、等待按键、冲突与错设备提示、恢复默认先问（默认“否”）。
extends HdReleaseTest

var _snapshot: Dictionary = {}
var _text: TextService


func before_all() -> void:
	_text = TextService.load_from("res://content/text")


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	for action: StringName in InputMap.get_actions():
		_snapshot[action] = InputMap.action_get_events(action)
	GameInputBindings.reset()


func after_each() -> void:
	for action: StringName in _snapshot:
		InputMap.action_erase_events(action)
		for event: InputEvent in _snapshot[action]:
			InputMap.action_add_event(action, event)
	await super.after_each()


func _page(pixels: Vector2i) -> HdBindingPage:
	var canvas: SubViewport = SubViewport.new()
	canvas.size = pixels
	add_child_autofree(canvas)
	UiScale.configure(1.0, 100, Vector2(pixels))
	var page: HdBindingPage = HdBindingPage.new()
	canvas.add_child(page)
	page.open({}, _text, Rect2(Vector2.ZERO, Vector2(pixels)))
	return page


func _key(page: HdBindingPage, code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		page.get_viewport().push_input(event, true)
		await wait_process_frames(2)


func _pad(page: HdBindingPage, button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		page.get_viewport().push_input(event, true)
		await wait_process_frames(2)


## 行在列表可视区外时，像玩家一样滚轮滚到它，再真实点它。
func _press(page: HdBindingPage, cell: HdKeyCell) -> void:
	var middle: Vector2 = page.get_global_rect().get_center()
	for step: int in 40:
		var at: Vector2 = cell.get_global_rect().get_center()
		if await RealInput.hovered(get_tree(), page.get_viewport(), at) == cell:
			break
		await RealInput.wheel(get_tree(), page.get_viewport(), middle, at.y < middle.y)
	await RealInput.press(self, cell)


func _labels(node: Node, into: Array[Label]) -> void:
	if node is Label and (node as Label).is_visible_in_tree():
		into.append(node as Label)
	for child: Node in node.get_children():
		_labels(child, into)


## ACC-M13-INPUT-C04
func test_table_lists_every_action_and_every_binding_at_both_sizes() -> void:
	for pixels: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var page: HdBindingPage = _page(pixels)
		await wait_process_frames(4)
		var k: float = pixels.x / 1920.0
		var paper: Control = page.get_node("Paper") as Control
		assert_almost_eq(paper.position.x, 260.0 * k, 1.0, "面板左缘按定稿 260")
		assert_almost_eq(paper.size.x, 1400.0 * k, 1.0)
		assert_almost_eq(paper.size.y, 860.0 * k, 1.0)
		assert_eq(page._order.size(), GameInputBindings.actions().size(), "动作表里的动作都要有一行")
		var view: Rect2 = (page.get_node("Table") as Control).get_global_rect()
		for action: StringName in GameInputBindings.actions():
			for device: String in ["keyboard", "gamepad"]:
				var cell: HdKeyCell = page.cell(action, device)
				assert_not_null(cell, "%s/%s" % [action, device])
				var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
					action, device, _text
				)
				assert_eq(cell.cap_count(), caps.size(), "%s/%s 全部键位都列出" % [action, device])
				assert_eq(
					cell.get_node("Caps").has_node("Unassigned"), caps.is_empty(), "没有键位写“未分配”"
				)
				assert_gte(cell.size.y, 44.0 * minf(1.0, k * 1.5) - 14.0, "格高")
				assert_gte(cell.get_global_rect().position.x, view.position.x)
				assert_lte(cell.get_global_rect().end.x, view.end.x + 0.5, "格子不伸出表区")
				for cap: Node in cell.get_node("Caps").get_children():
					if cap is HdKeycap:
						var cap_rect: Rect2 = (cap as HdKeycap).get_global_rect()
						assert_lte(cap_rect.end.x, cell.get_global_rect().end.x, "键帽折行后不出格")
						if (cap as HdKeycap).font_size() > 0:
							assert_gte((cap as HdKeycap).font_size(), 16, "键帽字不低于 16")
			var row: Control = page.cell(action, "keyboard").get_parent() as Control
			assert_gte(row.size.y, 44.0, "行高不低于触点下限")
		# 最长的格：侧栏三键盘默认 + - 两套加 F3、Shift+=，全部列出（折行）。
		assert_gte(page.cell(&"app_sidebar_2", "keyboard").cap_count(), 5)
		var texts: Array[Label] = []
		_labels(page, texts)
		for label: Label in texts:
			var ink: Color = label.get_theme_color(&"font_color")
			assert_lt(ink.get_luminance(), 0.6, "纸上不用白字：%s" % label.text)
			assert_gte(label.get_theme_font_size(&"font_size"), 16, "字号不低于 16：%s" % label.text)
		page.get_parent().queue_free()
		await wait_process_frames(2)


## ACC-M13-INPUT-C04
func test_capture_rejects_conflict_and_wrong_device_then_accepts_free_key() -> void:
	var page: HdBindingPage = _page(Vector2i(1920, 1080))
	await wait_process_frames(4)
	watch_signals(page)
	var stop: HdKeyCell = page.cell(&"app_stop", "keyboard")
	await _press(page, stop)
	await wait_process_frames(2)
	assert_eq(page.waiting_action(), &"app_stop")
	assert_true(stop.waiting)
	assert_true(page._cancel.visible, "等待时页脚多出“取消改键”")
	assert_true(page._reset.disabled)
	assert_true(page._back.disabled)
	assert_true(page.cell(&"app_menu", "keyboard").disabled, "其余格不可点")
	assert_true(page._note.text.contains(_text.plain(TextRef.ui("bindings.app_stop"))))
	await _key(page, KEY_TAB)
	assert_eq(page.waiting_action(), &"app_stop", "冲突后仍在等待")
	assert_true(page._warn.visible)
	assert_true(page._warn_text.text.contains(_text.plain(TextRef.ui("bindings.app_menu"))))
	assert_true(page.values.is_empty(), "冲突不改键位")
	await _pad(page, JOY_BUTTON_X)
	assert_eq(page._warn_text.text, _text.plain(TextRef.ui("bindings.note.need_keyboard")))
	assert_eq(page.waiting_action(), &"app_stop")
	assert_signal_not_emitted(page, "changed")
	await _key(page, KEY_H)
	assert_eq(page.waiting_action(), &"")
	assert_signal_emitted(page, "changed")
	assert_eq(page.cell(&"app_stop", "keyboard").cap_labels(), PackedStringArray(["H"]))
	assert_true(page.cell(&"app_stop", "keyboard").has_focus(), "焦点回到改过的格")
	assert_false(page._warn.visible)
	assert_false(page._reset.disabled)


## ACC-M13-INPUT-C04
func test_fixed_cancel_keys_leave_capture_and_linked_rows_change_together() -> void:
	var page: HdBindingPage = _page(Vector2i(1280, 720))
	await wait_process_frames(4)
	for device: String in ["keyboard", "gamepad"]:
		await _press(page, page.cell(&"app_confirm", device))
		await wait_process_frames(2)
		assert_eq(page.waiting_action(), &"app_confirm")
		if device == "keyboard":
			await _key(page, KEY_ESCAPE)
		else:
			await _pad(page, JOY_BUTTON_B)
		assert_eq(page.waiting_action(), &"")
	assert_true(page.values.is_empty())
	assert_true(page.cell(&"app_up", "keyboard").get_parent().has_node("Chain"), "共用行画链环")
	assert_false(page.cell(&"app_stop", "keyboard").get_parent().has_node("Chain"))
	await _press(page, page.cell(&"app_up", "keyboard"))
	await wait_process_frames(2)
	await _key(page, KEY_I)
	assert_eq(page.cell(&"app_up", "keyboard").cap_labels(), PackedStringArray(["I"]))
	assert_true("I" in page.cell(&"app_dir_0", "keyboard").cap_labels(), "共用组两行同变")


## ACC-M13-INPUT-C04
func test_reset_asks_first_with_focus_on_no() -> void:
	var page: HdBindingPage = _page(Vector2i(1920, 1080))
	await wait_process_frames(4)
	await _press(page, page.cell(&"app_stop", "keyboard"))
	await wait_process_frames(2)
	await _key(page, KEY_H)
	assert_false(page.values.is_empty())
	watch_signals(page)
	await RealInput.press(self, page._reset)
	await wait_process_frames(2)
	assert_true(page.is_asking())
	assert_true(page._no.has_focus(), "默认焦点在“否”")
	var words: Array[Label] = []
	_labels(page._ask, words)
	assert_eq(words.size(), 1, "确认框只有一句问句")
	assert_eq(words[0].text, _text.plain(TextRef.ui("bindings.reset_confirm")))
	await _key(page, KEY_ENTER)
	assert_false(page.is_asking())
	assert_false(page.values.is_empty(), "答“否”不恢复")
	assert_signal_not_emitted(page, "changed")
	await RealInput.press(self, page._reset)
	await wait_process_frames(2)
	await _key(page, KEY_LEFT)
	assert_true(page._yes.has_focus())
	await _key(page, KEY_ENTER)
	assert_false(page.is_asking())
	assert_true(page.values.is_empty(), "答“是”恢复全部默认")
	assert_signal_emitted(page, "changed")
	assert_eq(page.cell(&"app_stop", "keyboard").cap_labels(), PackedStringArray(["S"]))
	assert_true(page._reset.has_focus())


## ACC-X-DEVICE
func test_keyboard_walks_table_into_footer_and_mouse_right_closes() -> void:
	var page: HdBindingPage = _page(Vector2i(1280, 720))
	await wait_process_frames(4)
	watch_signals(page)
	assert_true(page.cell(&"app_confirm", "keyboard").has_focus(), "打开时焦点在第一行键盘格")
	await _key(page, KEY_RIGHT)
	assert_true(page.cell(&"app_confirm", "gamepad").has_focus())
	await _key(page, KEY_UP)
	assert_true(page._back.has_focus(), "第一行再往上接到页脚")
	await _key(page, KEY_UP)
	var last: StringName = page._order[page._order.size() - 1]
	assert_true(page.cell(last, "gamepad").has_focus())
	var view: Rect2 = (page.get_node("Table") as Control).get_global_rect()
	assert_true(view.encloses(page.cell(last, "gamepad").get_global_rect()), "表跟着焦点滚")
	await _key(page, KEY_PAGEUP)
	assert_true(page._pager.can_on(), "整屏翻回")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = Vector2(100, 100)
	page.get_viewport().push_input(click, true)
	await wait_process_frames(2)
	assert_false(page.visible)
	assert_signal_emitted(page, "closed")


## ACC-X-DEVICE
func test_preferences_opens_hd_page_and_returns_focus() -> void:
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(1280, 720)
	add_child_autofree(canvas)
	UiScale.configure(1.0, 100, Vector2(canvas.size))
	var preferences: PreferencesPanel = PreferencesPanel.new()
	preferences.platform = DesktopPlatformServices.new()
	canvas.add_child(preferences)
	preferences.open(AppSettings.defaults(), _text)
	preferences.fit_area(Rect2(Vector2.ZERO, Vector2(canvas.size)))
	await wait_process_frames(4)
	preferences._open_bindings()
	await wait_process_frames(4)
	var page: HdBindingPage = preferences._hd_bindings
	assert_not_null(page)
	if page == null:
		return
	assert_true(page.is_visible_in_tree())
	assert_almost_eq(page.size.x, 1280.0, 0.5, "按键页铺满整屏")
	assert_false(preferences._body.visible)
	assert_almost_eq(preferences.self_modulate.a, 0.0, 0.01, "设置面板的深色框体收起")
	await RealInput.press(self, page._back)
	await wait_process_frames(2)
	assert_false(page.visible)
	assert_true(preferences._body.visible)
	assert_almost_eq(preferences.self_modulate.a, 1.0, 0.01)
	assert_true(preferences._bindings_button.has_focus(), "焦点回到“按键设置”行")


## ACC-X-DEVICE（C1 第二步由 test_r6_review1_input 迁来）：键帽是玩家可读的本地化键名，不露引擎调试名。
func test_caps_use_readable_names_without_engine_debug_labels() -> void:
	var page: HdBindingPage = _page(Vector2i(1920, 1080))
	await wait_process_frames(4)
	for action: StringName in GameInputBindings.actions():
		for device: String in ["keyboard", "gamepad"]:
			for shown: String in page.cell(action, device).cap_labels():
				assert_false(shown.contains("Joypad"), "手柄名必须是玩家可读文案：%s" % shown)
				assert_false(shown.contains("Physical"), "物理键实现信息不出现在界面：%s" % shown)
				assert_false(shown.contains("Kp "), "小键盘使用本地化显示名：%s" % shown)


## ACC-M13-INPUT-C04（C1 第二步由 test_r6_review2_binding_page 迁来）：
## 外层直接收起再 open，旧的等待按键要作废，之后的按键不得写进偏好。
func test_reopen_after_outer_hide_clears_stale_capture_without_writing_preferences() -> void:
	var page: HdBindingPage = _page(Vector2i(1280, 720))
	await wait_process_frames(4)
	await _press(page, page.cell(&"app_confirm", "keyboard"))
	await wait_process_frames(2)
	assert_eq(page.waiting_action(), &"app_confirm")
	watch_signals(page)
	page.hide()
	page.open({}, _text, Rect2(Vector2.ZERO, Vector2(1280, 720)))
	await wait_process_frames(4)
	assert_true(page.is_visible_in_tree())
	assert_eq(page.waiting_action(), &"", "重新打开必须建立新的非采集会话")
	assert_false(page._cancel.visible, "不在等待时页脚没有“取消改键”")
	await _key(page, KEY_W)
	assert_true(page.values.is_empty(), "旧采集目标不得把新会话输入误写入偏好")
	assert_signal_not_emitted(page, "changed")
