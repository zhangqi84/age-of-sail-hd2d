# 验收：无（RC-276，RCW-0157：粮食分配只有每次 1% 的加减，50% 到 100% 要点 50 次）
# 真实组合根、HD 皮肤，1280×720 与 1282×686 两档（无头窗口放不到 1920，1920 档由截图核对）：配给行换成 A0 数量调节组件，
# 用真实鼠标点“50%”预设档、拖滑条、点减号，各自回答对应的值。
extends UiWalkTest


func _click(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		Input.parse_input_event(event)
	await wait_process_frames(3)


func test_preset_slider_and_minus_answer_by_mouse() -> void:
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
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1282, 686)]:
		get_window().size = size
		UiScale.configure(1.0, 100, Vector2(size))
		await wait_process_frames(4)
		var got: Array[int] = []
		var run: Callable = func() -> void:
			for step: int in 3:
				var answer: Choice = await session.ctx.ui.choose(
					RationFlow.panel(session.ctx.state)
				)
				got.append(-1 if answer.cancelled else answer.value)
		run.call()
		await wait_process_frames(12)
		var preset: Button = main.ui.find_child("preset_2050", true, false) as Button
		assert_not_null(preset, "%s 有 50%% 预设档" % size)
		if preset == null:
			return
		# A2 城市 12：港内羊皮纸配给面板的预设档写“半量”（海上仍是“50%”）。
		assert_eq(preset.text.replace("\u2060", ""), "半量", "港内预设档写半量")
		await _click(preset.get_global_rect().get_center())
		await wait_process_frames(12)
		var stepper: HdStepper = main.ui.find_child("Stepper_2000", true, false) as HdStepper
		var rect: Rect2 = stepper.slider.get_global_rect()
		await _click(Vector2(rect.position.x + rect.size.x * 0.25, rect.get_center().y))
		await wait_process_frames(12)
		var minus: Button = main.ui.find_child("minus_%d" % RationFlow.Key.FOOD_DOWN, true, false)
		await _click(minus.get_global_rect().get_center())
		await wait_process_frames(12)
		assert_eq(got.size(), 3, "%s 三次点击都有回答" % size)
		if got.size() == 3:
			assert_eq(got[0], RationFlow.SET_FOOD + 50, "点 50% 直接设到 50")
			# 滑块本身占宽，可拖范围比滑条短一截；点四分之一处落在 15～30 之间。
			assert_between(
				got[1], RationFlow.SET_FOOD + 15, RationFlow.SET_FOOD + 30, "点滑条四分之一处约 25"
			)
			assert_eq(got[2], RationFlow.Key.FOOD_DOWN, "减号仍是每次 1")
		if main.ui.active:
			main.ui.cancel()
			await wait_process_frames(6)
