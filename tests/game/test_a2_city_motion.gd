# 验收：无（A2 城市 05、12 定稿帧：命令列展开动画、配给按住连发与改动行闪金边）
extends HdReleaseTest

var host: GameUi
var saved: Array = []


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	saved = [HdMenuLayout.art, HdMenuLayout.anchor, HdMenuLayout.bottom_align]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = Rect2(1200, 128, 360, 800)
	HdMenuLayout.bottom_align = true
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	_release()
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	await super.after_each()


## 帧 05：唤出时纸面板和命令钮自下向上展开、淡入，约 0.15 秒后完全复原；收起立即隐藏。
func test_command_column_unfolds_from_bottom() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	await wait_process_frames(2)
	hud.set_menu_open(true)
	await wait_process_frames(1)
	assert_true(hud.command_panel.visible)
	assert_lt(hud.command_panel.scale.y, 1.0, "刚唤出时还在展开")
	assert_lt(hud.command_panel.modulate.a, 1.0, "刚唤出时在淡入")
	var panel: Rect2 = hud.command_panel.get_global_rect()
	assert_almost_eq(hud.command_panel.pivot_offset.y, hud.command_panel.size.y, 0.5, "以面板底边为轴")
	await wait_seconds(CityMenu.UNFOLD_SECONDS + 0.15)
	assert_eq(hud.command_panel.scale, Vector2.ONE, "展开完毕复原")
	assert_eq(hud.command_panel.modulate.a, 1.0)
	for button: Button in hud.command_buttons:
		if button.visible:
			assert_eq(button.scale, Vector2.ONE, "命令钮同步复原")
			assert_eq(button.modulate.a, 1.0)
	assert_gt(hud.command_panel.get_global_rect().size.y, panel.size.y, "展开后比刚唤出时高")
	hud.set_menu_open(false)
	assert_false(hud.command_panel.visible, "收起立即隐藏")
	hud.set_menu_open(true)
	hud.set_menu_open(false)
	assert_eq(hud.command_panel.scale, Vector2.ONE, "展开中收起也立即复原")


## 帧 05（#1824 复验 FFC 回归）：逐帧采样真实展开，面板与每个命令钮都以面板底边为轴原位展开，
## 钮始终不越过面板底边，满足首帧探针的入场补间判据。
func test_unfold_track_stays_inside_panel() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	await wait_process_frames(2)
	hud.set_menu_open(true)
	var parts: Array[Control] = [hud.command_panel]
	for command: Button in hud.command_buttons:
		if command.visible:
			parts.append(command)
	var tracks: Array[Array] = []
	for part: Control in parts:
		tracks.append([] as Array[Rect2])
	for frame: int in FirstFrameCensus.SPAN + 1:
		await get_tree().process_frame
		var floor_y: float = hud.command_panel.get_global_rect().end.y
		for index: int in parts.size():
			var rect: Rect2 = parts[index].get_global_rect()
			tracks[index].append(rect)
			assert_lte(rect.end.y, floor_y + 0.5, "第 %d 帧 %s 不越过面板底边" % [frame, parts[index]])
	await wait_seconds(CityMenu.UNFOLD_SECONDS)
	var axis: float = hud.command_panel.get_global_rect().end.y
	for index: int in parts.size():
		var rects: Array[Rect2] = []
		rects.assign(tracks[index])
		rects.append(parts[index].get_global_rect())
		rects.append(parts[index].get_global_rect())
		assert_true(FirstFrameCensus.entrance_track_ok(rects, axis), "%s 原位展开" % parts[index])
		var entrance: Dictionary = parts[index].get_meta(FirstFrameCensus.ENTRANCE_META, {})
		assert_true(FirstFrameCensus.entrance_ok(entrance, rects), "登记齐全")


## 帧 12：鼠标按住“＋”连发；每回答一次面板整窗重建，新窗同名钮接着连发，松开即停。
func test_hold_plus_repeats_across_rebuilds() -> void:
	var answers: Array[int] = []
	var running: Array[bool] = [true]
	var loop: Callable = func() -> void:
		while running[0]:
			var choice: Choice = await host.choose(_rations())
			if choice.cancelled:
				return
			answers.append(choice.value)
	loop.call()
	await wait_process_frames(4)
	var plus: Button = _window().find_child("plus_1", true, false) as Button
	assert_not_null(plus)
	if plus == null:
		return
	var at: Vector2 = plus.get_global_rect().get_center()
	await RealInput.move(get_tree(), get_viewport(), at)
	_mouse(at, true)
	await wait_seconds(GameInputActions.REPEAT_DELAY + GameInputActions.REPEAT_INTERVAL * 4.5)
	assert_gte(answers.size(), 3, "按住后连发多次：%s" % [answers])
	for value: int in answers:
		assert_eq(value, 1, "都回答淡水“＋”")
	_mouse(at, false)
	await wait_process_frames(3)
	var count: int = answers.size()
	await wait_seconds(GameInputActions.REPEAT_INTERVAL * 4.0)
	assert_eq(answers.size(), count, "松开即停，也不多回答一次")
	assert_eq(HdHoldRepeat.holding(), &"")
	running[0] = false
	host.cancel()


## 帧 12：改动的那一行闪一次金边，别的行不闪；淡出后清掉。
func test_changed_row_flashes_gold() -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(_rations())
		if not choice.cancelled:
			await host.choose(_rations())
	task.call()
	await wait_process_frames(4)
	await RealInput.press(self, _window().find_child("plus_3", true, false) as Button)
	await wait_process_frames(2)
	var food: Control = _window().find_child("Stepper_%d" % RationFlow.SET_FOOD, true, false)
	var water: Control = _window().find_child("Stepper_%d" % RationFlow.SET_WATER, true, false)
	var lit: float = food.get_parent().get_meta(&"flash", 0.0)
	assert_gt(lit, 0.0, "粮食行闪金边")
	assert_false(water.get_parent().has_meta(&"flash"), "淡水行不闪")
	await wait_seconds(HdRationRow.FLASH_SECONDS + 0.15)
	var faded: float = food.get_parent().get_meta(&"flash", 0.0)
	assert_eq(faded, 0.0, "淡出后清掉")
	host.cancel()


func _window() -> HdArchiveSheet:
	return A3Screens.of(host).duty.sheet


func _mouse(at: Vector2, down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = at
	event.global_position = at
	Input.parse_input_event(event)


func _release() -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_mouse(Vector2.ZERO, false)


func _rations() -> InfoPanelSpec:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"city.sidebar.rations"
	spec.title = TextRef.ui("common.yes")
	var fields: Array[Dictionary] = []
	for base: int in [RationFlow.SET_WATER, RationFlow.SET_FOOD]:
		var step: int = 0 if base == RationFlow.SET_WATER else 2
		var field: Dictionary = {
			"label": TextRef.ui("common.yes"),
			"value": TextRef.ui("common.yes"),
			"minus": step,
			"plus": step + 1,
			"set": base,
			"current": 50,
			"presets": RationFlow.PRESETS,
		}
		fields.append(field)
	spec.fields.assign(fields)
	for value: int in 4:
		spec.options.append(MenuOption.make(value, TextRef.ui("common.yes")))
	return spec


## 帧 17：港内命令列开着时弹系统确认框，命令列与命令钮整体不显示、不收鼠标，街景改用确认卡那一档；
## 答“否”后原样恢复，重开的子菜单焦点在原行；答“是”照常回答 1，同样恢复。
func test_system_confirm_hides_command_column() -> void:
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	await wait_process_frames(2)
	hud.city_menu.covered = CityMenu.screen_open.bind(host)
	hud.set_menu_open(true)
	await wait_seconds(CityMenu.UNFOLD_SECONDS + 0.1)
	for yes: bool in [false, true]:
		var picked: Array[Choice] = []
		var open_sub: Callable = func() -> void: picked.append(await host.choose(_saves()))
		open_sub.call()
		await wait_process_frames(3)
		await RealInput.press(self, host._slot_list._all_buttons[2])
		await wait_process_frames(2)
		assert_eq(picked.size(), 1)
		var answers: Array[Choice] = []
		var ask: Callable = func() -> void:
			answers.append(await host.confirm(TextRef.ui("common.yes")))
		ask.call()
		await wait_process_frames(4)
		var tag: String = "答是" if yes else "答否"
		assert_eq(hud.command_panel.modulate.a, 0.0, tag + "：命令列不显示")
		assert_eq(hud.command_buttons[0].modulate.a, 0.0, tag + "：命令钮不显示")
		assert_eq(hud.command_buttons[0].mouse_filter, Control.MOUSE_FILTER_IGNORE, "不收鼠标")
		assert_almost_eq(hud.city_menu.dim.color.a, CityMenu.CARD_DIM, 0.001, "街景同用确认卡那一档")
		if yes:
			host.submit(Choice.answer(1))
		else:
			host.cancel()
		await wait_process_frames(4)
		assert_eq(answers.size(), 1)
		if answers.size() == 1:
			assert_eq(answers[0].value, 1 if yes else 0, tag + "：回答照原流程")
		assert_eq(hud.command_panel.modulate.a, 1.0, tag + "：命令列恢复")
		assert_eq(hud.command_buttons[0].modulate.a, 1.0)
		assert_eq(hud.command_buttons[0].mouse_filter, Control.MOUSE_FILTER_STOP, "恢复收鼠标")
		assert_almost_eq(hud.city_menu.dim.color.a, CityMenu.DIM, 0.001)
		if not yes:
			# 流程照原样回到存档列表：焦点回原来那一档。
			var again: Callable = func() -> void: await host.choose(_saves())
			again.call()
			await wait_process_frames(4)
			var row: Button = host._slot_list._all_buttons[2]
			assert_same(get_viewport().gui_get_focus_owner(), row, "焦点回原行")
			host.cancel()
			await wait_process_frames(2)


func _saves() -> SaveMenuSpec:
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	menu.id = &"app.save"
	for index: int in 3:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.slot = "slot_%02d" % (index + 1)
		menu.slots.append(status)
		menu.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	return menu
