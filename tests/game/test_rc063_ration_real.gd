# 验收：无（RC-063 RCW-0055：真实组合根里，先鼠标点上一级菜单再点粮食分配的减号和“返回”；1282×686）
extends UiWalkTest


func _click(point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	# 同一帧按下松开、事先不发移动：系统自动点击就是这样到的。
	var mask: int = (
		MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.button_mask = mask if pressed else 0
		event.position = point
		event.global_position = point
		Input.parse_input_event(event)
	await wait_process_frames(3)


func test_real_city_stepper_and_back_answer_mouse() -> void:
	if not ready_to_walk():
		return
	var lisbon: int = data.id_of(&"original:port:0")
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(lisbon), lisbon)
	CityActorFlow.initialize(session.ctx, city._walk)
	session.ctx.state.world.current_port_id = lisbon
	session.phase = GameFlow.Phase.PORT
	main.switch_stage(GameFlow.Phase.PORT)
	await wait_process_frames(6)
	var hud: GameHud = main.presentation.hud
	hud.set_menu_open(true)
	get_window().size = Vector2i(1282, 686)
	UiScale.configure(1.0, 100, Vector2(1282, 686))
	await wait_process_frames(4)
	var got: Array[int] = []
	var first: Callable = func() -> void:
		var options: Array[MenuOption] = []
		for value: int in 3:
			options.append(MenuOption.make(value, TextRef.ui("common.yes")))
		var answer: Choice = await session.ctx.ui.choose(
			MenuSpec.make(&"city.sidebar.menu28", options)
		)
		got.append(answer.value)
		var again: Choice = await session.ctx.ui.choose(RationFlow.panel(session.ctx.state))
		got.append(-1 if again.cancelled else again.value)
		var last: Choice = await session.ctx.ui.choose(RationFlow.panel(session.ctx.state))
		got.append(-1 if last.cancelled else last.value)
	first.call()
	await wait_process_frames(12)
	await _click(main.ui._buttons[2].get_global_rect().get_center())
	await wait_process_frames(12)
	var minus: Button = main.ui.find_child("minus_*", true, false) as Button
	assert_not_null(minus)
	if minus == null:
		return
	await _click(minus.get_global_rect().get_center())
	await wait_process_frames(12)
	assert_eq(got, [2, RationFlow.Key.WATER_DOWN], "鼠标点减号回答")
	var back: Button = main.ui._facility_back
	if is_instance_valid(back) and back.is_visible_in_tree():
		await _click(back.get_global_rect().get_center())
	else:
		# A2 城市 12 港内纸面配给面板照确认稿不放“返回”钮，右键返回（底边写着）。
		await _click(main.ui._panel.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await wait_process_frames(12)
	assert_eq(got.size(), 3, "鼠标点返回退出")
	if main.ui.active:
		main.ui.cancel()
		await wait_process_frames(6)
