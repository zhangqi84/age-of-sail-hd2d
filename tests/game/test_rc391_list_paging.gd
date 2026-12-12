# 验收：无（RC-391 同一帧多次翻页滚动没到位；RC-392 首末跳转与按住连翻接到长列表）
# 表格列表（ListPanel）与存读档列表（SaveSlotList）：同一帧连收几次滚轮、PageDown、RB，页号与滚动都到位；
# Home／End、手柄 LT／RT 跳首末；按住铆扣 0.4 秒后连续翻页，松手那一下不多翻。
extends HdReleaseTest

const COUNT: int = 60

var host: GameUi
var _text: TextService
var _answers: Array[Choice] = []


func before_each() -> void:
	await super.before_each()
	_text = TextService.load_from("res://content/text")
	_answers.clear()


func after_each() -> void:
	if is_instance_valid(host):
		host.release_for_quit()
		host.queue_free()
		await get_tree().process_frame
	await super.after_each()


func _open(menu: MenuSpec) -> void:
	if is_instance_valid(host):
		host.release_for_quit()
		host.queue_free()
		await wait_process_frames(2)
	# 关掉上一个宿主会以取消回答它的菜单；只看这一个菜单的回答。
	_answers.clear()
	host = GameUi.new()
	add_child(host)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, ArtResolver.new())
	host._root.theme = theme
	host.text_service = _text
	var run: Callable = func() -> void:
		var choice: Choice = await host.choose(menu)
		_answers.append(choice)
	run.call()
	await wait_process_frames(8)


func _table() -> TableMenuSpec:
	var table: TableMenuSpec = TableMenuSpec.new()
	table.id = &"fixture.rc391.table"
	table.title = TextRef.ui("common.confirm")
	table.cancellable = true
	table.columns = [TextRef.ui("common.confirm")]
	for index: int in COUNT:
		table.options.append(MenuOption.make(index, TextRef.ui("save.slot", [index + 1])))
		table.cells.append([TextRef.ui("save.slot", [index + 1])])
	return table


func _saves() -> SaveMenuSpec:
	var saves: SaveMenuSpec = SaveMenuSpec.new()
	saves.id = &"fixture.rc391.saves"
	saves.title = TextRef.ui("menu.app.load")
	saves.cancellable = true
	for index: int in COUNT:
		saves.options.append(MenuOption.make(index, TextRef.ui("save.slot", [index + 1])))
		saves.slots.append(SaveSlotStatus.new())
	return saves


func _list() -> Control:
	if is_instance_valid(host._slot_list):
		return host._slot_list
	return host._table_panel


func _rows_box() -> ScrollContainer:
	var box: ScrollContainer = _list().get("_row_scroll")
	return box


func _page() -> int:
	var page: int = _list().get("page")
	return page


func _last_page() -> int:
	var count: int = _list().call("page_count")
	return count - 1


func _controller() -> FrameScrollController:
	var found: FrameScrollController = _list().get("_frame_scroll")
	return found


## 页号对、滚动停在那一页的首行、焦点在那一页的第一行且整行露出。
func _assert_at(page: int, words: String) -> void:
	await wait_process_frames(6)
	assert_eq(_page(), page, words + "：页号")
	var rows: int = _list().get("rows_per_page")
	var pitch: int = _list().get("_pitch")
	var scroll: ScrollContainer = _rows_box()
	assert_eq(scroll.scroll_vertical, page * rows * pitch, words + "：滚动到位")
	var all: Array[Button] = _list().get("_all_buttons")
	var first: Button = all[page * rows]
	assert_same(get_viewport().gui_get_focus_owner(), first, words + "：焦点在该页第一行")
	assert_eq(first.modulate.a, 1.0, words + "：首行露出")
	assert_true(
		scroll.get_global_rect().grow(0.1).encloses(first.get_global_rect()), words + "：首行整行在框里"
	)


func _wheel(up: bool) -> void:
	var at: Vector2 = _rows_box().get_global_rect().get_center()
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		event.pressed = down
		event.position = at
		event.global_position = at
		get_viewport().push_input(event)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event)


func _shoulder(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		get_viewport().push_input(event)


func _trigger(axis: JoyAxis) -> void:
	for value: float in [0.3, 0.7, 1.0, 0.2, 0.0]:
		var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
		event.axis = axis
		event.axis_value = value
		get_viewport().push_input(event)


func test_several_page_turns_in_one_frame_land_on_the_page() -> void:
	var inputs: Dictionary[String, Callable] = {
		"滚轮": _wheel.bind(false),
		"PageDown": _key.bind(KEY_PAGEDOWN),
		"RB": _shoulder.bind(JOY_BUTTON_RIGHT_SHOULDER),
	}
	for menu: MenuSpec in [_table(), _saves()]:
		for words: String in inputs:
			for turns: int in [2, 3, 5]:
				await _open(menu)
				if words == "滚轮":
					await move(_rows_box().get_global_rect().get_center())
				assert_gt(_last_page(), 5, "页数够翻")
				for turn: int in turns:
					inputs[words].call()
				await _assert_at(turns, "%s %s 同帧 %d 次" % [menu.id, words, turns])


func test_home_end_and_triggers_jump_to_the_ends() -> void:
	for menu: MenuSpec in [_table(), _saves()]:
		await _open(menu)
		var last: int = _last_page()
		_key(KEY_END)
		await _assert_at(last, "%s End" % menu.id)
		_key(KEY_HOME)
		await _assert_at(0, "%s Home" % menu.id)
		_trigger(JOY_AXIS_TRIGGER_RIGHT)
		await _assert_at(last, "%s RT" % menu.id)
		_trigger(JOY_AXIS_TRIGGER_LEFT)
		await _assert_at(0, "%s LT" % menu.id)
		assert_true(_answers.is_empty(), "跳首末不回答菜单")


func test_long_plain_menu_jumps_to_the_ends() -> void:
	var menu: MenuSpec = MenuSpec.make(&"fixture.rc391.menu")
	for index: int in COUNT:
		menu.options.append(MenuOption.make(index, TextRef.ui("save.slot", [index + 1])))
	await _open(menu)
	_key(KEY_END)
	await wait_process_frames(6)
	assert_true(host._frame_scroll.down.disabled, "到底")
	assert_eq(host._buttons[COUNT - 1].modulate.a, 1.0, "末行露出")
	var focus: Button = get_viewport().gui_get_focus_owner() as Button
	assert_gt(host._buttons.find(focus), 0, "焦点跟到末屏")
	assert_eq(focus.modulate.a, 1.0, "焦点行露出")
	_key(KEY_HOME)
	await wait_process_frames(6)
	assert_same(get_viewport().gui_get_focus_owner(), host._buttons[0])
	assert_eq(host._scroll.scroll_vertical, 0)


## 按住下沿铆扣：先翻不动，0.4 秒后连翻；松手那一下不再多翻。短按照旧翻一页。
func test_holding_the_rivet_keeps_turning_pages() -> void:
	for menu: MenuSpec in [_table(), _saves()]:
		await _open(menu)
		var down: FacilityScrollHint = _controller().down
		var at: Vector2 = down.get_global_rect().get_center()
		await click(at)
		await _assert_at(1, "%s 短按一页" % menu.id)
		await move(at)
		_button(at, true)
		await get_tree().process_frame
		assert_eq(_page(), 1, "刚按下不翻")
		var start: int = Time.get_ticks_msec()
		while _page() < 4 and Time.get_ticks_msec() - start < 4000:
			await get_tree().process_frame
		assert_eq(_page(), 4, "%s 按住连翻" % menu.id)
		assert_gte(Time.get_ticks_msec() - start, 350, "先等 0.4 秒才连翻")
		_button(at, false)
		await _assert_at(4, "%s 松手不多翻" % menu.id)


func _button(at: Vector2, down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = at
	event.global_position = at
	get_viewport().push_input(event)
