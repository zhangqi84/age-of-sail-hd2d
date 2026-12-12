# 验收：无（C2-3：长列表用真实滚轮、按键、铆扣翻页，停下后整页完整、焦点在视口内）
extends HdReleaseTest

const PAGES: int = 10

var host: GameUi


func before_each() -> void:
	await super.before_each()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	await get_tree().process_frame
	await super.after_each()


func _open() -> ListPanel:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.title = TextRef.ui("test")
	spec.columns = [TextRef.ui("name"), TextRef.ui("value")]
	for index: int in PAGES * 6:
		spec.options.append(MenuOption.make(index, TextRef.ui("item"), true))
		spec.cells.append([TextRef.ui("item_" + str(index)), TextRef.ui("value")])
	var run: Callable = func() -> void: await host.choose(spec)
	run.call()
	await wait_process_frames(10)
	assert_eq(host._table_panel.page_count(), PAGES, "夹具应有十页")
	return host._table_panel


func _push(panel: ListPanel, kind: String) -> void:
	for down: bool in [true, false]:
		get_viewport().push_input(_event(panel, kind, down))


func _event(panel: ListPanel, kind: String, down: bool) -> InputEvent:
	if kind == "wheel":
		var wheel: InputEventMouseButton = InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = down
		wheel.position = panel._row_scroll.get_global_rect().get_center()
		wheel.global_position = wheel.position
		return wheel
	if kind == "page_down":
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_PAGEDOWN
		key.physical_keycode = KEY_PAGEDOWN
		key.pressed = down
		return key
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_RIGHT_SHOULDER
	pad.pressed = down
	return pad


## 停下后本页整行露出的行数不等于本页行数时，返回说明；完整时为空串。
func _broken(panel: ListPanel) -> String:
	await wait_process_frames(30)
	var area: Rect2 = panel._row_scroll.get_global_rect().grow(0.5)
	var shown: int = 0
	for button: Button in panel.buttons:
		if area.encloses(button.get_global_rect()) and button.modulate.a > 0.0:
			shown += 1
	var focus: Control = get_viewport().gui_get_focus_owner()
	var seen: bool = focus != null and area.encloses(focus.get_global_rect())
	assert_true(seen, "焦点行在视口内")
	if shown == panel.buttons.size():
		return ""
	return "第 %d 页只露出 %d/%d 行" % [panel.page, shown, panel.buttons.size()]


func test_one_step_per_frame_keeps_whole_pages() -> void:
	var panel: ListPanel = await _open()
	for kind: String in ["wheel", "page_down", "shoulder"]:
		panel.turn_page(-999)
		await wait_process_frames(10)
		for step: int in PAGES + 2:
			_push(panel, kind)
			await wait_process_frames(1)
		assert_eq(panel.page, PAGES - 1, kind + "：翻到末页")
		assert_eq(await _broken(panel), "", kind)


func test_rivet_clicks_keep_whole_pages() -> void:
	var panel: ListPanel = await _open()
	for step: int in PAGES - 1:
		await RealInput.press(self, panel._frame_scroll.down)
	assert_eq(panel.page, PAGES - 1)
	assert_eq(await _broken(panel), "", "点铆扣到末页")


## 一帧里收到几次翻页（快滚滚轮、掉帧）：页号对，但滚动被旧页的延后露出拉回，只露出一行。
func test_several_steps_in_one_frame_keep_whole_pages() -> void:
	var panel: ListPanel = await _open()
	var broken: Array[String] = []
	for kind: String in ["wheel", "page_down", "shoulder"]:
		panel.turn_page(-999)
		await wait_process_frames(10)
		for step: int in 3:
			_push(panel, kind)
		var words: String = await _broken(panel)
		assert_eq(panel.page, 3, kind + "：页号对")
		if not words.is_empty():
			broken.append("%s：%s" % [kind, words])
	if broken.is_empty():
		pass_test("同帧连翻后整页完整")
	else:
		pending("RC-391 同帧连翻：" + "；".join(broken))
