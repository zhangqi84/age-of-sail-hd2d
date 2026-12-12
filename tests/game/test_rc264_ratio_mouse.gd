# 验收：无（RC-264：水手比例页没有加减控件，只用鼠标调不了比例；交付门槛 2“只用鼠标能玩通”）
# 比例面板三行都带 minus / plus（答案值同原来的六个选项），HD 信息窗画成“标签 ◁ 数值 ▷”，
# 鼠标点箭头即回答对应的选项值；六个同名选项不再另列一排按钮。
extends HdReleaseTest

var original_size: Vector2i


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame
	await super.after_each()


func _context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func _panel(ctx: FlowContext) -> InfoPanelSpec:
	var inventory: ShipInventory = ctx.state.inventories[0]
	var desc: FleetShip = ctx.services.fleet.descriptor(inventory.ship_uid)
	var options: Array[MenuOption] = []
	for value: int in 6:
		options.append(MenuOption.make(value, TextRef.ui("common.yes")))
	var spec: InfoPanelSpec = CrewAssignFlow.ratio_panel(ctx.state, desc, options)
	spec.cancellable = true
	return spec


func test_ratio_rows_carry_steps_matching_options() -> void:
	var spec: InfoPanelSpec = _panel(_context())
	assert_eq(spec.fields.size(), 3)
	for group: int in 3:
		var field: Dictionary = spec.fields[group]
		var plus: int = field.get("plus", -1)
		var minus: int = field.get("minus", -1)
		assert_eq(plus, 2 * group, "第 %d 组增加同选项 2×组" % group)
		assert_eq(minus, 2 * group + 1, "第 %d 组减少同选项 2×组+1" % group)
	assert_true(InfoWindow.buttons_of(spec).is_empty(), "六个加减选项不再另列按钮")


func test_hd_window_draws_arrows_and_mouse_answers() -> void:
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = size
		UiScale.configure(1.0, 100, Vector2(size))
		var host: GameUi = GameUi.new()
		add_child_autofree(host)
		host.text_service = TextService.load_from("res://content/text")
		var got: Array[int] = []
		var ask: Callable = func() -> void:
			var answer: Choice = await host.choose(_panel(_context()))
			got.append(-1 if answer.cancelled else answer.value)
		ask.call()
		await wait_process_frames(4)
		for value: int in 6:
			var key: String = "plus" if value % 2 == 0 else "minus"
			var button: Button = host.find_child("%s_%d" % [key, value], true, false) as Button
			assert_not_null(button, "%s：第 %d 项有箭头" % [size, value])
			if button == null:
				continue
			assert_true(button.is_visible_in_tree(), "%s：箭头可见" % size)
			assert_eq(button.text, "▷" if key == "plus" else "◁", "用左右箭头")
			var rect: Rect2 = button.get_global_rect()
			var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(size))
			assert_true(screen.encloses(rect), "%s：箭头在画面内 %s" % [size, rect])
		var lookout_up: Button = host.find_child("plus_2", true, false) as Button
		if lookout_up != null:
			await RealInput.press(self, lookout_up)
		await wait_process_frames(2)
		assert_eq(got, [2], "%s：点“瞭望”的 ▷ 回答增加" % size)
		host.queue_free()
		await wait_process_frames(2)
