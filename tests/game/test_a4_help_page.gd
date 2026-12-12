# 需求：REQ-M13-HELP / A4 帮-1 A（local/ui-spec/A4-其余四项分镜.md 第 3 节）   验收：ACC-M13-HELP、ACC-X-DEVICE
# HD 皮肤帮助页：顶部六页签、操作页键位表按设备换、许可证页整屏翻、设置面板底部“帮助”钮。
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


func _page(pixels: Vector2i) -> HdHelpPage:
	var canvas: SubViewport = SubViewport.new()
	canvas.size = pixels
	add_child_autofree(canvas)
	UiScale.configure(1.0, 100, Vector2(pixels))
	var help: HdHelpPage = HdHelpPage.new()
	canvas.add_child(help)
	help.open(_text, &"modern")
	return help


func _key(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event


func _labels(node: Node, into: Array[Label]) -> void:
	if node is Label and (node as Label).is_visible_in_tree():
		into.append(node as Label)
	for child: Node in node.get_children():
		_labels(child, into)


func _caps(help: HdHelpPage, action: StringName) -> int:
	var row: Node = help._keys.get_node(NodePath(String(action)))
	return row.get_node("Caps").get_child_count()


## ACC-M13-HELP-C01
func test_controls_page_lists_current_device_bindings_at_both_sizes() -> void:
	for pixels: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var help: HdHelpPage = _page(pixels)
		await wait_process_frames(4)
		var k: float = pixels.x / 1920.0
		var paper: Control = help.find_child("Paper", true, false) as Control
		assert_almost_eq(paper.position.x, 260.0 * k, 1.0, "面板与按键设置页同位置")
		assert_almost_eq(paper.size.x, 1400.0 * k, 1.0)
		assert_eq(help._tabs.size(), ModernHelp.PAGES.size(), "六个页签")
		for tab: Button in help._tabs:
			assert_gte(tab.size.y, 44.0, "页签高不低于触点下限")
			var font: Font = tab.get_theme_font(&"font")
			var points: int = tab.get_theme_font_size(&"font_size")
			assert_lte(font.get_string_size(tab.text, 0, -1, points).x, tab.size.x, "页签字不折行")
		assert_eq(help.device, &"keyboard")
		for action: StringName in HdHelpPage.KEY_ROWS:
			assert_eq(_caps(help, action), help.row_caps(action).size(), "%s 键盘键位" % action)
			assert_gt(_caps(help, action), 0, "%s 默认有键盘键" % action)
		assert_eq(_caps(help, &"app_fullscreen"), 1, "全屏只列系统键，组合键不进帮助表")
		assert_true(help._keys.get_node("app_fullscreen").has_node("Fixed"), "全屏键挂“固定”纸签")
		if pixels.x >= 1920:
			assert_false(help._pager.overflowing(), "1920 档操作页一屏放下，不出铆扣")
			assert_false(help._pager.up.visible)
		help.set_device(&"controller")
		await wait_process_frames(2)
		for action: StringName in HdHelpPage.KEY_ROWS:
			assert_eq(_caps(help, action), help.row_caps(action).size(), "%s 手柄键位" % action)
		assert_true(help._keys.get_node("app_sidebar_1").has_node("Remark"), "肩键兼翻页有说明")
		assert_false(help._keys.get_node("app_fullscreen").has_node("Fixed"))
		help.set_device(&"mouse")
		await wait_process_frames(2)
		assert_eq(_caps(help, &"app_confirm"), 1, "鼠标左键确认")
		assert_eq(_caps(help, &"app_menu"), 0)
		for tab: Button in help._device_tabs:
			assert_gte(tab.size.y, 44.0, "设备小页签高不低于触点下限")
		var texts: Array[Label] = []
		_labels(help, texts)
		for label: Label in texts:
			assert_lt(
				label.get_theme_color(&"font_color").get_luminance(), 0.6, "纸上不用白字：%s" % label.text
			)
			assert_gte(label.get_theme_font_size(&"font_size"), 16, "字号不低于 16：%s" % label.text)
		assert_gte(help._done.size.y, 44.0)
		help.get_parent().queue_free()
		await wait_process_frames(2)


## ACC-M13-HELP-C06
func test_tabs_turn_pages_and_license_page_scrolls_by_whole_screen() -> void:
	var help: HdHelpPage = _page(Vector2i(1280, 720))
	await wait_process_frames(4)
	watch_signals(help)
	for index: int in ModernHelp.PAGES.size():
		assert_eq(help.page, index)
		assert_ne(help._body.text, "", "第 %d 页有内容" % index)
		assert_eq(help._body.visible, index != 0, "操作页用键位表，其余页用正文")
		assert_gte(help._body.get_theme_font_size(&"normal_font_size"), 16)
		if index < ModernHelp.PAGES.size() - 1:
			help._unhandled_input(_key(KEY_PAGEDOWN))
			await wait_process_frames(2)
	assert_eq(help.page, ModernHelp.PAGES.size() - 1)
	await wait_process_frames(4)
	assert_true(help._pager.can_on(), "许可证长文可滚")
	help._unhandled_input(_key(KEY_PAGEDOWN))
	await wait_process_frames(2)
	assert_eq(help.page, ModernHelp.PAGES.size() - 1, "许可证页翻页键是整屏翻，不换页")
	assert_gt(help._pager.first, 0)
	assert_true(help._pager.up.visible, "长文上下沿有翻页铆扣（RC-387）")
	help._unhandled_input(_key(KEY_LEFT))
	assert_eq(help.page, ModernHelp.PAGES.size() - 2, "左右换页")
	await RealInput.press(self, help._tabs[1])
	assert_eq(help.page, 1, "点页签换页")
	help._unhandled_input(_key(KEY_ESCAPE))
	assert_false(help.visible)
	assert_signal_emitted(help, "closed")


## ACC-M13-HELP-C06
func test_preferences_footer_has_help_button_named_help() -> void:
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
	watch_signals(preferences)
	var footer: Button = preferences.find_child("HelpFooter", true, false) as Button
	assert_not_null(footer, "底部按钮行有“帮助”钮")
	if footer == null:
		return
	assert_eq(footer.text, _text.plain(TextRef.ui("preferences.help")))
	assert_false(footer.text.contains("现代"), "名称由“现代帮助”改为“帮助”")
	assert_true(footer.is_visible_in_tree(), "第一页就点得到")
	assert_true(preferences.get_global_rect().encloses(footer.get_global_rect()), "按钮不出面板")
	preferences._show_page(1)
	await RealInput.press(self, footer)
	assert_signal_emitted(preferences, "help_requested")
	# 宿主关掉帮助后重新 open：回到原来那一页，焦点回到“帮助”钮。
	preferences.open(AppSettings.defaults(), _text)
	await wait_process_frames(2)
	assert_eq(preferences.page, 1)
	var again: Button = preferences.find_child("HelpFooter", true, false) as Button
	assert_true(again.has_focus())


## 门槛专项（只用鼠标通关）：真实点页签换页、点底部“返回”关闭。
func test_mouse_clicks_tabs_next_and_back() -> void:
	var help: HdHelpPage = _page(Vector2i(1280, 720))
	await wait_process_frames(4)
	watch_signals(help)
	assert_true(await RealInput.click_control(get_tree(), help._tabs[2]), "点得到第三页签")
	assert_eq(help.page, 2, "点页签换页")
	assert_true(await RealInput.click_control(get_tree(), help._tabs[0]), "点得到第一页签")
	assert_eq(help.page, 0)
	var back: Button = help.find_child("CloseHelp", true, false) as Button
	assert_true(await RealInput.click_control(get_tree(), back), "点得到“返回”")
	assert_false(help.visible)
	assert_signal_emitted(help, "closed")


## RC-470：指针按着时换设备推迟到松开后那一帧，按住期间只认最后一次请求（与提示条同一做法）。
func test_device_change_waits_for_pointer_release() -> void:
	var probe: Callable = UiScale.held_probe
	var focus: Callable = UiScale.focus_probe
	var held: Array[bool] = [true]
	UiScale.held_probe = func() -> bool: return held[0]
	UiScale.focus_probe = func() -> bool: return true
	var help: HdHelpPage = _page(Vector2i(1280, 720))
	await wait_process_frames(2)
	assert_eq(help.device, &"keyboard")
	help.set_device(&"mouse")
	help.set_device(&"controller")
	await wait_process_frames(2)
	assert_eq(help.device, &"keyboard", "按着不换，设备页签不被重建")
	held[0] = false
	await wait_process_frames(2)
	assert_eq(help.device, &"controller", "松开后换成最后一次请求的设备")
	UiScale.held_probe = probe
	UiScale.focus_probe = focus


## RC-470：键盘操作过后第一次用鼠标点设备小页签就生效；改前按下当帧换成鼠标版、整页重建，按中的页签被换掉。
func test_first_mouse_click_on_device_tab_after_keyboard() -> void:
	var probe: Callable = UiScale.held_probe
	var focus: Callable = UiScale.focus_probe
	var held: Array[bool] = [false]
	UiScale.held_probe = func() -> bool: return held[0]
	UiScale.focus_probe = func() -> bool: return true
	var help: HdHelpPage = _page(Vector2i(1280, 720))
	await wait_process_frames(4)
	assert_eq(help.device, &"keyboard")
	var tab: Control = help.find_child("Device_controller", true, false) as Control
	assert_not_null(tab)
	var viewport: Viewport = tab.get_viewport()
	var at: Vector2 = tab.get_global_rect().get_center()
	await RealInput.move(get_tree(), viewport, at)
	for down: bool in [true, false]:
		held[0] = down
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click)
		await get_tree().process_frame
	await wait_process_frames(3)
	assert_eq(help.device, &"controller", "第一次点就换到手柄页")
	UiScale.held_probe = probe
	UiScale.focus_probe = focus
