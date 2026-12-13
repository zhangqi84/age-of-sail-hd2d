# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# RC38：港内命令列和设置叠在街景上。检查真实组合根下主角的世界位置、屏幕投影和地图边缘的取景。
extends UiWalkTest


func _position(view: Hd2dCityView) -> Vector2:
	return view.stage.camera().unproject_position(view.hero.position)


func _check_still(view: Hd2dCityView, expected: Vector2, feet: Vector3) -> void:
	var drift: float = 0.0
	for frame: int in 20:
		await get_tree().process_frame
		drift = maxf(drift, expected.distance_to(_position(view)))
	assert_eq(view.hero.position, feet, "菜单不改变主角脚点")
	assert_lt(drift, 0.5, "开关过程每帧都保持原取景")


func test_menu_and_settings_keep_street_still() -> void:
	if not ready_to_walk():
		return
	var size: Vector2i = get_window().size
	var ctx: FlowContext = session.ctx
	var port: int = data.id_of(&"original:port:0")
	var city: CityService = ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(port), port)
	CityActorFlow.initialize(ctx, city._walk)
	ctx.state.world.current_port_id = port
	session.phase = GameFlow.Phase.PORT
	main.switch_stage(session.phase)
	var hud: GameHud = main.presentation.hud
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	for pixels: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		get_window().size = pixels
		await wait_process_frames(12)
		view._refocus()
		var feet: Vector3 = view.hero.position
		var before: Vector2 = _position(view)
		await RealInput.press(self, hud.city_menu.button)
		assert_true(hud.city_menu.open)
		await _check_still(view, before, feet)
		await RealInput.click(get_tree(), get_viewport(), Vector2(pixels) * 0.5, MOUSE_BUTTON_RIGHT)
		assert_false(hud.city_menu.open)
		await _check_still(view, before, feet)
		if pixels.x == 1920:
			main.presentation._open_preferences()
			assert_true(main.presentation.preferences_panel.visible)
			await _check_still(view, before, feet)
			main.presentation.preferences_panel._close()
			await _check_still(view, before, feet)
	# 贴着东沿重新对焦，临时命令列不能改变镜头限位。
	view.continuous_walk = false
	view.hero.position = view.feet_point(
		Vector2i(city._walk.map.width - 2, city._walk.position().y)
	)
	view._refocus()
	var edge: Vector2 = _position(view)
	var insets: Vector4 = view.stage.rig.insets
	hud.set_menu_open(true)
	await wait_process_frames(5)
	view._refocus()
	assert_eq(view.stage.rig.insets, insets)
	assert_lt(_position(view).distance_to(edge), 0.5)
	hud.set_menu_open(false)
	get_window().size = size


func _open_city_menu(hud: GameHud) -> void:
	await RealInput.press(self, hud.city_menu.button)
	if hud.city_menu._unfold != null and hud.city_menu._unfold.is_running():
		await hud.city_menu._unfold.finished
	await wait_process_frames(2)


func _push_key(keycode: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	get_viewport().push_input(event)
	await get_tree().process_frame


func _push_axis(axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	get_viewport().push_input(event)
	await get_tree().process_frame


func _push_pad_button(button: JoyButton, pressed: bool) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	get_viewport().push_input(event)
	await get_tree().process_frame


func _wait_city_waiting(view: Hd2dCityView) -> void:
	for _frame: int in 60:
		if view.controls != null and view.controls.waiting:
			return
		await get_tree().process_frame
	assert_true(view.controls != null and view.controls.waiting, "等待城市漫步进入等输入态超时")


func _wait_menu_id(expected: StringName) -> void:
	for _frame: int in 40:
		if main.ui.active and main.ui.menu_id == expected:
			return
		await get_tree().process_frame
	assert_true(main.ui.active, "等待菜单打开超时：%s" % expected)
	assert_eq(main.ui.menu_id, expected)


func _wait_moved_inside(view: Hd2dCityView, cell: Vector2i, origin: Vector2) -> void:
	for _frame: int in 60:
		if (
			view.walker.body.cell() == cell
			and view.walker.body.position.distance_to(origin) >= 0.02
		):
			return
		await get_tree().process_frame


func _start_lisbon_walk() -> Array:
	var ctx: FlowContext = session.ctx
	var port: int = data.id_of(&"original:port:0")
	var city: CityService = ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(port), port)
	CityActorFlow.initialize(ctx, city._walk)
	ctx.state.world.current_port_id = port
	ctx.city_guide = Callable()
	session.phase = GameFlow.Phase.PORT
	CitySideMenuFlow.bind(session)
	main.switch_stage(session.phase)
	await wait_process_frames(12)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	view.continuous_walk = true
	view.controls.continuous = true
	var exit_box: Array[CityExit] = [null]
	var runner: Callable = func() -> void: exit_box[0] = await city.run_walk(ctx, port)
	runner.call()
	await _wait_city_waiting(view)
	return [view, city.get_walk_state(), exit_box]


func _stop_lisbon_walk(view: Hd2dCityView, exit_box: Array[CityExit]) -> void:
	if exit_box[0] == null:
		view.controls.waiting = false
		view.controls.answered.emit(&"return_title", 0)
		for _frame: int in 40:
			if exit_box[0] != null:
				break
			await get_tree().process_frame
	assert_not_null(exit_box[0], "城市漫步协程应干净收尾")


## RCW-0265：城内走动停步后开关侧栏子菜单（含锚钮收起、右键退回、父栏直切），角色站位与街景取景均不变。
func test_rcw0265_submenu_close_after_walk_keeps_position_and_camera_still() -> void:
	if not ready_to_walk():
		return
	var size: Vector2i = get_window().size
	get_window().size = Vector2i(1920, 1080)
	var started: Array = await _start_lisbon_walk()
	var view: Hd2dCityView = started[0]
	var walk: CityWalkState = started[1]
	var exit_box: Array[CityExit] = started[2]
	var hud: GameHud = main.presentation.hud
	for direction: int in [1, 3]:
		# 模拟走动停步（含格内非居中停步分数），验证东行与西行后都不发生反向移位。
		view.controls.waiting = false
		view.controls.answered.emit(&"move", direction)
		await _wait_city_waiting(view)
		view.walker.place(walk.position(), Vector2i(42, 30))
		walk.fraction = Vector2i(42, 30)
		view.hero.position = view.snap_point(view._shown_point())
		view._refocus()
		await wait_process_frames(4)
		var pos_before: Vector2i = walk.position()
		var dir_before: int = walk.direction
		var frac_before: Vector2i = walk.fraction
		var feet_before: Vector3 = view.hero.position
		var cam_before: Vector3 = view.stage.camera().global_position
		var screen_before: Vector2 = _position(view)
		# 1）锚钮开主栏 → 点“情报” → 再点锚钮收起（RCW-0265 原复现路径）。
		await _open_city_menu(hud)
		assert_true(hud.city_menu.open)
		await RealInput.press(self, hud.command_buttons[0])
		await _wait_menu_id(&"fleet.information")
		await RealInput.press(self, hud.city_menu.button)
		await _wait_city_waiting(view)
		await wait_process_frames(4)
		assert_false(hud.city_menu.open)
		assert_eq(walk.position(), pos_before, "收起情报后城内格位不能偏移")
		assert_eq(walk.direction, dir_before)
		assert_eq(walk.fraction, frac_before)
		assert_eq(view.hero.position, feet_before)
		assert_lt(view.stage.camera().global_position.distance_to(cam_before), 0.001)
		assert_lt(_position(view).distance_to(screen_before), 0.5)
		# 2）开主栏 → 点“情报” → 父栏直切“人事” → 真实右键逐级退回并收起主栏。
		await _open_city_menu(hud)
		await RealInput.press(self, hud.command_buttons[0])
		await _wait_menu_id(&"fleet.information")
		await RealInput.press(self, hud.command_buttons[1])
		await _wait_menu_id(&"city.sidebar.menu27")
		await RealInput.click(get_tree(), get_viewport(), Vector2(960, 540), MOUSE_BUTTON_RIGHT)
		await _wait_city_waiting(view)
		await wait_process_frames(2)
		await RealInput.click(get_tree(), get_viewport(), Vector2(960, 540), MOUSE_BUTTON_RIGHT)
		await wait_process_frames(4)
		assert_false(hud.city_menu.open)
		assert_eq(walk.position(), pos_before, "父栏直切并右退后城内格位仍不能偏移")
		assert_eq(walk.fraction, frac_before)
		assert_eq(view.hero.position, feet_before)
		assert_lt(view.stage.camera().global_position.distance_to(cam_before), 0.001)
		assert_lt(_position(view).distance_to(screen_before), 0.5)
	await _stop_lisbon_walk(view, exit_box)
	get_window().size = size


## RCW-0265 P1：按住方向键时用锚钮或 F1 开菜单并在菜单内松键，关菜单后不再持续行走或误进港口门。
func test_rcw0265_hold_key_open_menu_release_inside_stays_stopped() -> void:
	if not ready_to_walk():
		return
	var size: Vector2i = get_window().size
	get_window().size = Vector2i(1920, 1080)
	var started: Array = await _start_lisbon_walk()
	var view: Hd2dCityView = started[0]
	var walk: CityWalkState = started[1]
	var exit_box: Array[CityExit] = started[2]
	var hud: GameHud = main.presentation.hud
	# 1）按住左键行进中点锚钮只开根栏，在根栏内松左键再关根栏，停步不继续西行。
	var left_origin: Vector2 = view.walker.body.position
	await _push_key(KEY_LEFT, true)
	await _wait_moved_inside(view, walk.position(), left_origin)
	await _open_city_menu(hud)
	assert_true(hud.city_menu.open)
	assert_eq(view.controls.move_vector(), Vector2.ZERO, "展开城内主栏应立即清除按住方向")
	await _push_key(KEY_LEFT, false)
	await RealInput.press(self, hud.city_menu.button)
	await wait_process_frames(4)
	assert_false(hud.city_menu.open)
	var after_left_pos: Vector2i = walk.position()
	var after_left_feet: Vector3 = view.hero.position
	await wait_process_frames(20)
	assert_eq(walk.position(), after_left_pos, "根栏内松左键后关闭菜单不能继续移动")
	assert_eq(view.hero.position, after_left_feet)
	# 2）站在港口门 (54,67) 正南 (54,68)，仅用真实帧推进至产生位移后按 F1 开情报、菜单内松上键再收起。
	walk.relative = Vector2i(54, 68) - walk.camera
	view.walker.place(Vector2i(54, 68))
	view.hero.position = view.snap_point(view._shown_point())
	view._refocus()
	var door_origin: Vector2 = view.walker.body.position
	await _push_key(KEY_UP, true)
	await _wait_moved_inside(view, Vector2i(54, 68), door_origin)
	assert_null(exit_box[0], "按 F1 前仍应在门前未进门")
	assert_eq(walk.position(), Vector2i(54, 68))
	await _push_key(KEY_F1, true)
	await _push_key(KEY_F1, false)
	await _wait_menu_id(&"fleet.information")
	assert_eq(view.controls.move_vector(), Vector2.ZERO, "F1 开情报时应清除按住方向")
	await _push_key(KEY_UP, false)
	await RealInput.press(self, hud.city_menu.button)
	await _wait_city_waiting(view)
	await wait_process_frames(4)
	assert_false(hud.city_menu.open)
	var door_front_feet: Vector3 = view.hero.position
	await wait_process_frames(20)
	assert_null(exit_box[0], "F1 情报内松上键关闭后不得误入港口门")
	assert_eq(walk.position(), Vector2i(54, 68))
	assert_eq(view.hero.position, door_front_feet)
	# 再次显式按上键才真正走进港口门（建筑 3）；仅用真实帧推进，兼容 20/30/60/120 fps。
	await _push_key(KEY_UP, true)
	var deadline: int = Time.get_ticks_msec() + 3000
	while exit_box[0] == null and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await _push_key(KEY_UP, false)
	assert_not_null(exit_box[0], "重新按上键应能正常进门")
	if exit_box[0] != null:
		assert_eq(exit_box[0].kind, CityExit.Kind.BUILDING)
		assert_eq(exit_box[0].building_id, 3)
	get_window().size = size


## RCW-0265 P2：鼠标点地行进途中点锚钮只展开主栏，应立即停止旧路径，主栏下与收起后都不再前进或进门。
func test_rcw0265_mouse_click_walk_opening_root_menu_stops_path() -> void:
	if not ready_to_walk():
		return
	var size: Vector2i = get_window().size
	get_window().size = Vector2i(1920, 1080)
	var started: Array = await _start_lisbon_walk()
	var view: Hd2dCityView = started[0]
	var walk: CityWalkState = started[1]
	var exit_box: Array[CityExit] = started[2]
	var hud: GameHud = main.presentation.hud
	# 从港口门南两格 (54,69) 点港口门 (54,67)，仅用真实帧走出位移后点锚钮只展开主栏。
	walk.relative = Vector2i(54, 69) - walk.camera
	view.walker.place(Vector2i(54, 69))
	view.hero.position = view.snap_point(view._shown_point())
	view._refocus()
	await wait_process_frames(4)
	var mouse_origin: Vector2 = view.walker.body.position
	await RealInput.click(get_tree(), get_viewport(), view.cell_screen_position(Vector2i(54, 67)))
	assert_true(view.walker.follower.active(), "鼠标点地后应已启动连续路径跟随")
	await _wait_moved_inside(view, Vector2i(54, 69), mouse_origin)
	await _open_city_menu(hud)
	assert_true(hud.city_menu.open)
	assert_false(view.walker.follower.active(), "展开主栏时必须清除旧鼠标点地路径")
	var paused_pos: Vector2i = walk.position()
	var paused_feet: Vector3 = view.hero.position
	var paused_cam: Vector3 = view.stage.camera().global_position
	await wait_process_frames(20)
	assert_null(exit_box[0], "主栏展开期间不得沿旧路径走进港口门")
	assert_eq(walk.position(), paused_pos)
	assert_eq(view.hero.position, paused_feet)
	assert_lt(view.stage.camera().global_position.distance_to(paused_cam), 0.001)
	await RealInput.click(get_tree(), get_viewport(), Vector2(960, 540), MOUSE_BUTTON_RIGHT)
	await wait_process_frames(4)
	assert_false(hud.city_menu.open)
	await wait_process_frames(20)
	assert_null(exit_box[0], "关闭主栏后不得恢复旧鼠标路径")
	assert_eq(walk.position(), paused_pos)
	assert_eq(view.hero.position, paused_feet)
	await _stop_lisbon_walk(view, exit_box)
	get_window().size = size


## RCW-0265 手柄 P1：推左摇杆靠近港口门时按 Start 开主栏，摇杆逐渐回中与横轴微调不得继续移动或进门；
## 即使主栏被直接置 false（未发 menu_toggled）也不会长久锁死移动输入。
func test_rcw0265_gamepad_stick_centering_under_root_menu_stays_stopped() -> void:
	if not ready_to_walk():
		return
	var size: Vector2i = get_window().size
	get_window().size = Vector2i(1920, 1080)
	var started: Array = await _start_lisbon_walk()
	var view: Hd2dCityView = started[0]
	var walk: CityWalkState = started[1]
	var exit_box: Array[CityExit] = started[2]
	var hud: GameHud = main.presentation.hud
	walk.relative = Vector2i(54, 68) - walk.camera
	view.walker.place(Vector2i(54, 68), Vector2i(30, 12))
	walk.fraction = Vector2i(30, 12)
	view.hero.position = view.snap_point(view._shown_point())
	view._refocus()
	await _push_axis(JOY_AXIS_LEFT_Y, -0.95)
	await _wait_moved_inside(view, Vector2i(54, 68), Vector2(54.5, 68.2))
	assert_null(exit_box[0], "按 Start 前仍应在门前未进门")
	await _push_pad_button(JOY_BUTTON_START, true)
	await _push_pad_button(JOY_BUTTON_START, false)
	assert_true(hud.city_menu.open)
	assert_eq(view.controls.move_vector(), Vector2.ZERO)
	var held_pos: Vector2i = walk.position()
	var held_feet: Vector3 = view.hero.position
	for sample: float in [-0.91, -0.85, -0.79, -0.71, -0.61, -0.47, -0.35, -0.24, 0.0]:
		await _push_axis(JOY_AXIS_LEFT_Y, sample)
	for sample: float in [-0.80, -0.81, 0.0]:
		await _push_axis(JOY_AXIS_LEFT_X, sample)
	assert_null(exit_box[0], "主栏下摇杆逐渐回中与微调不得走进港口门")
	assert_eq(walk.position(), held_pos)
	assert_eq(view.hero.position, held_feet)
	assert_eq(view.controls.move_vector(), Vector2.ZERO)
	# 模拟主栏直接隐藏（不走 menu_toggled）后，新推摇杆仍应立即恢复行走并正常进门。
	hud.city_menu.open = false
	await _push_axis(JOY_AXIS_LEFT_Y, -0.95)
	var deadline: int = Time.get_ticks_msec() + 3000
	while exit_box[0] == null and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await _push_axis(JOY_AXIS_LEFT_Y, 0.0)
	assert_not_null(exit_box[0], "主栏直接隐藏后不得长久锁死摇杆输入")
	if exit_box[0] != null:
		assert_eq(exit_box[0].kind, CityExit.Kind.BUILDING)
		assert_eq(exit_box[0].building_id, 3)
	get_window().size = size
