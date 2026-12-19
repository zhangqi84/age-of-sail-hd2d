# 需求：REQ-M13-PRESENT   验收：无（第 3 批海上指令列输入守门：摇杆回中、漂航计时、直达快捷键、双入口左退）
# 覆盖 Astra 6.3 二审发现的四项海上输入问题（R1–R4）：
# 1) 推摇杆航行中按 LT 开列并在列内回中，不再遗留方向或阻塞 A 确认进入舰队；
# 2) 开启真实 idle_steps 时，命令列展开期间不推进漂航／自动航行步，收起后重新计时且零延迟不死循环；
# 3) 鼠标或 LT 展开命令列后，F1–F4、F、S 及改绑后的快捷键仍直达对应功能，方向键只选行不移船；
# 4) 鼠标与快捷键打开五个海上根子菜单后，键盘←／十字键左／左摇杆左均可退回命令列，弹窗或深层菜单不误触。
extends UiWalkTest

var _sea_result: FlowResult


func after_each() -> void:
	GameInputBindings.reset()
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


func _at_sea(enable_idle: bool = false, delay: int = 1, custom_clock: SeaClock = null) -> bool:
	if not ready_to_walk():
		return false
	var state: GameState = session.ctx.state
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(state, uid)
	inventory.captain_id = state.player.hero_id
	fleet.descriptor(uid).crew = state.ship(uid).crew_capacity
	inventory.water = 20
	inventory.food = 20
	state.settings.sea_delay = delay
	session.from_port = state.world.current_port_id
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	view.idle_steps = enable_idle
	if custom_clock != null:
		view.clock = custom_clock
	_run_sea()
	var elapsed: float = 0.0
	while elapsed < 20.0:
		if main.interaction.is_waiting_step_input():
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	assert_true(false, "出港后进入海上等待输入（前提）")
	return false


func _run_sea() -> void:
	main.shutdown.flow_running = true
	_sea_result = await SeaPhaseFlow.run(session)
	main.shutdown.flow_running = false


func _wait_menu(open_state: bool) -> bool:
	var elapsed: float = 0.0
	while elapsed < 3.0:
		if main.ui.active == open_state:
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return false


func _wait_step_input() -> bool:
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	var elapsed: float = 0.0
	while elapsed < 3.0:
		if (
			main.interaction.is_waiting_step_input()
			and view != null
			and view.controls != null
			and view.controls.waiting
		):
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return false


func _wait_seconds(seconds: float) -> void:
	var elapsed: float = 0.0
	while elapsed < seconds:
		await get_tree().process_frame
		elapsed += get_process_delta_time()


func _push_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		get_viewport().push_input(ev, true)
		await wait_process_frames(2)


func _push_pad(btn: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventJoypadButton = InputEventJoypadButton.new()
		ev.button_index = btn
		ev.pressed = pressed
		get_viewport().push_input(ev, true)
		await wait_process_frames(2)


func _push_axis(axis: JoyAxis, value: float) -> void:
	var ev: InputEventJoypadMotion = InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	get_viewport().push_input(ev, true)
	await wait_process_frames(2)


## R1：推左摇杆航行时按 LT 开列并在列内回中，清掉旧方向且不阻塞 A 确认进入舰队，Esc 收起后不再自行前进。
func test_r1_stick_recenter_in_sea_menu_clears_held_and_unblocks_confirm() -> void:
	if not await _at_sea(false, 1):
		return
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	var hud: GameHud = main.presentation.hud
	await _push_axis(JOY_AXIS_LEFT_Y, -0.95)
	await wait_process_frames(4)
	# 按下并释放 LT 展开指令列，随后在列内把摇杆回中。
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_true(hud.sea_menu.open, "推杆航行中按 LT 展开指令列")
	await _push_axis(JOY_AXIS_LEFT_Y, 0.0)
	assert_true(await _wait_step_input(), "单步补间结束后立即回到等待输入")
	assert_eq(view.controls.held, -1, "开列清除残留 held 方向")
	assert_eq(view.controls._stick, Vector2.ZERO, "开列清除残留左摇杆向量")
	var tick_settled: int = session.ctx.state.calendar.tick
	await _wait_seconds(0.8)
	assert_eq(session.ctx.state.calendar.tick, tick_settled, "列内回中后不再推进航步")
	# 十字键下两次到舰队，按 A 无需二次回中即打开海舰队。
	await _push_pad(JOY_BUTTON_DPAD_DOWN)
	await _push_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(hud.sea_menu.nav_row, 2)
	await _push_pad(JOY_BUTTON_A)
	assert_true(await _wait_menu(true), "无需二次回中即可确认打开舰队")
	assert_eq(main.ui.menu_id, &"sea.fleet")
	assert_eq(session.ctx.state.calendar.tick, tick_settled)
	main.ui.cancel()
	assert_true(await _wait_menu(false))
	assert_true(await _wait_step_input())
	# 再次推杆 → LT → 列内回中 → Esc 收起：收起后也不应继续自动前行。
	await _push_axis(JOY_AXIS_LEFT_Y, -0.95)
	await wait_process_frames(3)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _push_axis(JOY_AXIS_LEFT_Y, 0.0)
	assert_true(await _wait_step_input())
	await _push_key(KEY_ESCAPE)
	assert_false(hud.sea_menu.open)
	var after_close: int = session.ctx.state.calendar.tick
	await _wait_seconds(0.8)
	assert_eq(session.ctx.state.calendar.tick, after_close, "Esc 收列后停住等待新移动输入")


## R2：开启真实 idle_steps（含 sea_delay=1、sea_delay=0 与自动航行），命令列展开期间停计时，收起后重新计时。
func test_r2_sea_menu_pauses_idle_and_autopilot_timers_without_catchup() -> void:
	var clock: ManualSeaClock = ManualSeaClock.new()
	if not await _at_sea(true, 5, clock):
		return
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	var hud: GameHud = main.presentation.hud
	var tick0: int = session.ctx.state.calendar.tick
	# 打开命令列：推进远超多个漂航周期（2.0 秒）均不得走航步。
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_true(hud.sea_menu.open)
	for _i: int in 4:
		clock.advance(0.5)
		await wait_process_frames(3)
	assert_eq(session.ctx.state.calendar.tick, tick0, "命令列展开期间普通漂航不走步")
	# 零延迟（sea_delay=0）也不能在同一帧死循环。
	session.ctx.state.settings.sea_delay = 0
	var token_before: int = view._idle_token
	await wait_process_frames(6)
	assert_lt(view._idle_token - token_before, 3, "零延迟下命令列内不出现同帧死循环")
	assert_eq(session.ctx.state.calendar.tick, tick0)
	# 自动航行开启时，命令列内同样不推进。
	session.ctx.state.settings.sea_delay = 5
	session.ctx.state.voyage.auto_navigation = true
	clock.advance(0.6)
	await wait_process_frames(4)
	assert_eq(session.ctx.state.calendar.tick, tick0, "命令列展开期间自动航行同样暂停")
	session.ctx.state.voyage.auto_navigation = false
	# 收起后重新计时：只推进 0.1 秒不应立即触发（满周期 0.5 秒才触发）。
	await _push_key(KEY_ESCAPE)
	assert_false(hud.sea_menu.open)
	clock.advance(0.1)
	await wait_process_frames(3)
	assert_eq(session.ctx.state.calendar.tick, tick0, "收列后重新计时，不追补列内经过的时间")
	clock.advance(0.5)
	await wait_process_frames(6)
	assert_gt(session.ctx.state.calendar.tick, tick0, "满新漂航周期后恢复正常漂航")


## R3：鼠标或 LT 展开命令列后，F1–F4、F、S 与改绑后的快捷键仍生效，方向键仅选行不移船。
func test_r3_sea_menu_preserves_direct_shortcuts_and_rebindings() -> void:
	if not await _at_sea(false, 1):
		return
	var hud: GameHud = main.presentation.hud
	var keys: Array[Key] = [KEY_F1, KEY_F2, KEY_F, KEY_F3, KEY_F4]
	var ids: Array[StringName] = [
		&"fleet.information", &"sea.menu27", &"sea.fleet", &"sea.menu28", &"sea.29"
	]
	for idx: int in keys.size():
		await RealInput.press(self, hud.sea_menu.button)
		await wait_process_frames(2)
		assert_true(hud.sea_menu.open, "快捷键 %d 前鼠标点开指令列" % idx)
		await _push_key(keys[idx])
		assert_true(await _wait_menu(true), "鼠标展开列后快捷键 %d 仍打开对应菜单" % idx)
		assert_eq(main.ui.menu_id, ids[idx])
		main.ui.cancel()
		assert_true(await _wait_menu(false))
		await wait_process_frames(5)
		assert_true(await _wait_step_input())
	# LT 展开后：方向键只选行不走步，S 仍执行停船并推进 1 步。
	var tick_before_stop: int = session.ctx.state.calendar.tick
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_true(hud.sea_menu.open)
	await _push_key(KEY_DOWN)
	assert_eq(hud.sea_menu.nav_row, 1, "方向键只移动选行")
	assert_eq(session.ctx.state.calendar.tick, tick_before_stop, "方向键不移船")
	await _push_key(KEY_S)
	await wait_process_frames(8)
	assert_true(await _wait_step_input())
	assert_false(hud.sea_menu.open, "S 执行停船后收起命令列")
	assert_eq(session.ctx.state.calendar.tick, tick_before_stop + 1, "S 照常提交停船步")
	# 改绑 app_fleet 为 H 后，在展开列中按 H 同样直达舰队。
	var h_ev: InputEventKey = InputEventKey.new()
	h_ev.keycode = KEY_H
	h_ev.physical_keycode = KEY_H
	h_ev.pressed = true
	var rebound: Dictionary = GameInputBindings.rebind({}, &"app_fleet", "keyboard", h_ev)
	var accepted: bool = rebound.get("ok", false)
	assert_true(accepted, "改绑 app_fleet 为 H 成功（前提）")
	GameInputBindings.apply(rebound["keymaps"])
	await RealInput.press(self, hud.sea_menu.button)
	await wait_process_frames(2)
	assert_true(hud.sea_menu.open)
	await _push_key(KEY_H)
	assert_true(await _wait_menu(true), "改绑 app_fleet 为 H 后展开列中同样生效")
	assert_eq(main.ui.menu_id, &"sea.fleet")
	main.ui.cancel()


## R4：五个海上根子菜单无论鼠标或快捷键打开，键盘←／十字键左／左摇杆左均可退回命令列；偏好弹窗不误触。
func test_r4_left_back_works_for_mouse_and_shortcut_opened_root_submenus() -> void:
	if not await _at_sea(false, 1):
		return
	var hud: GameHud = main.presentation.hud
	var expected: Array[StringName] = [
		&"fleet.information", &"sea.menu27", &"sea.fleet", &"sea.menu28", &"sea.29"
	]
	for index: int in expected.size():
		# 鼠标打开指令列并点击第 index 项根菜单。
		await RealInput.press(self, hud.sea_menu.button)
		await wait_process_frames(2)
		await RealInput.press(self, hud.command_buttons[index])
		assert_true(await _wait_menu(true), "鼠标打开根菜单 %d" % index)
		assert_eq(main.ui.menu_id, expected[index])
		assert_true(hud.sea_menu.open, "鼠标打开时命令列保持展开态")
		# 依次覆盖键盘←、十字键左、左摇杆左三种左退输入。
		if index % 3 == 0:
			await _push_key(KEY_LEFT)
		elif index % 3 == 1:
			await _push_pad(JOY_BUTTON_DPAD_LEFT)
		else:
			await _push_axis(JOY_AXIS_LEFT_X, -0.95)
			await _push_axis(JOY_AXIS_LEFT_X, 0.0)
		assert_true(await _wait_menu(false), "鼠标打开根菜单 %d 后左退应关闭子菜单" % index)
		assert_true(hud.sea_menu.open, "左退后保持指令列展开")
		assert_eq(hud.sea_menu.nav_row, index, "左退后聚焦回到原根命令 %d" % index)
		await _push_key(KEY_ESCAPE)
		await wait_process_frames(4)
		assert_true(await _wait_step_input())
	# 打开根子菜单后再打开偏好设置弹窗：此时按←不得把底层子菜单退回命令列。
	await _push_key(KEY_F)
	assert_true(await _wait_menu(true))
	assert_eq(main.ui.menu_id, &"sea.fleet")
	main.presentation._open_preferences()
	await wait_process_frames(2)
	assert_true(main.presentation.preferences_panel.visible)
	await _push_key(KEY_LEFT)
	assert_false(hud.sea_menu.open, "偏好弹窗打开期间按←不得展开海上主命令列")
	main.presentation.preferences_panel.hide()
	main.presentation._close_preferences()
	await wait_process_frames(2)
	assert_true(main.ui.active, "关闭偏好弹窗后底层根菜单仍保持打开，未被左退")
	assert_eq(main.ui.menu_id, &"sea.fleet")
	main.ui.cancel()


## R5：海上地图选格（5 / X）期间禁用 LT 与鼠标开列，不残留可见按钮，方向键只移光标，退出后恢复打开舰队。
func test_r5_sea_map_pick_blocks_sea_menu_and_clears_column() -> void:
	if not await _at_sea(false, 1):
		return
	var hud: GameHud = main.presentation.hud
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	# 1) LT 开列 → 按 5 进入选格 → 再按 LT / 鼠标点菜单钮 / 按 F1 均不得开列。
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_true(hud.sea_menu.open)
	await _push_key(KEY_5)
	await wait_process_frames(8)
	assert_true(view.controls.is_map_mode(), "5 已进入任意点航行选格")
	assert_false(hud.sea_menu.open, "进入选格后自动收起命令列")
	assert_false(hud.command_buttons[2].is_visible_in_tree(), "进入选格后命令按钮已同步隐藏")
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_false(hud.sea_menu.open, "选格期间 LT 不得打开命令列")
	await RealInput.press(self, hud.sea_menu.button)
	await wait_process_frames(2)
	assert_false(hud.sea_menu.open, "选格期间鼠标点菜单钮不得打开命令列")
	assert_false(hud.command_buttons[2].is_visible_in_tree())
	await _push_key(KEY_F1)
	await wait_process_frames(4)
	assert_false(hud.sea_menu.open)
	assert_false(hud.command_buttons[2].is_visible_in_tree())
	# 方向键仍正常控制选格光标。
	var cursor0: Vector2i = view._pick_cursor
	await _push_key(KEY_DOWN)
	assert_eq(view._pick_cursor, cursor0 + Vector2i(0, 1), "选格期间方向键照常移动光标")
	# Esc 退出选格后无残留可见按钮，且恢复正常打开舰队。
	await _push_key(KEY_ESCAPE)
	await _wait_seconds(0.4)
	assert_false(view.controls.is_map_mode(), "Esc 退出选格")
	assert_false(hud.command_buttons[2].is_visible_in_tree(), "退出选格后不残留可见按钮")
	assert_true(await _wait_step_input())
	# 2) 纯手柄 LT → X 进选格 → LT 无效 → 十字键下移光标 → B 退出 → LT+下+下+A 恢复进入舰队。
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_true(hud.sea_menu.open)
	await _push_pad(JOY_BUTTON_X)
	await wait_process_frames(8)
	assert_true(view.controls.is_map_mode(), "手柄 X 进入选格")
	assert_false(hud.command_buttons[2].is_visible_in_tree())
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_false(hud.sea_menu.open, "选格期间手柄 LT 不得开列")
	var cursor1: Vector2i = view._pick_cursor
	await _push_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(view._pick_cursor, cursor1 + Vector2i(0, 1), "选格期间手柄十字键照常移动光标")
	await _push_pad(JOY_BUTTON_B)
	await _wait_seconds(0.4)
	assert_false(view.controls.is_map_mode(), "手柄 B 退出选格")
	assert_false(hud.command_buttons[2].is_visible_in_tree())
	assert_true(await _wait_step_input())
	var tick_after: int = session.ctx.state.calendar.tick
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_true(hud.sea_menu.open, "退出选格后 LT 恢复正常开列")
	await _push_pad(JOY_BUTTON_DPAD_DOWN)
	await _push_pad(JOY_BUTTON_DPAD_DOWN)
	await _push_pad(JOY_BUTTON_A)
	assert_true(await _wait_menu(true), "退出选格后可正常再次进入舰队")
	assert_eq(main.ui.menu_id, &"sea.fleet")
	assert_eq(session.ctx.state.calendar.tick, tick_after)
	main.ui.cancel()


## R6：自由转舵模式与海上指令列交叉交互：推斜向摇杆开列取消转弯、斜向微偏不误唤醒移动、列内回中解除杆锁并即时确认舰队。
func test_r6_free_steering_and_sea_menu_integration() -> void:
	if not await _at_sea(false, 1):
		return
	var hud: GameHud = main.presentation.hud
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	view.controls.steering.enabled = true
	await _push_axis(JOY_AXIS_LEFT_X, 0.6)
	await _push_axis(JOY_AXIS_LEFT_Y, -0.8)
	await wait_process_frames(4)
	# 开列取消在途转弯与残留摇杆，并确实记录摇杆锁。
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	assert_true(hud.sea_menu.open, "自由转舵中按 LT 展开指令列")
	assert_ne(view.controls._blocked_stick, Vector2.ZERO, "开列前先记录已推摇杆锁")
	assert_eq(view.controls.steering.aim, Vector2.ZERO, "开列清掉自由转舵目标")
	assert_eq(view.controls.held, -1, "开列清掉 held")
	# 列内斜向微偏（单轴 < 0.5 但合向量 > 0.5）不得重新激活摇杆方向。
	await _push_axis(JOY_AXIS_LEFT_X, 0.4)
	await _push_axis(JOY_AXIS_LEFT_Y, 0.4)
	assert_eq(view.controls.held, -1, "列内斜向微偏不得激活自由转舵 held")
	# 列内回中应解除 _blocked_stick 锁，并可立即确认进入舰队。
	await _push_axis(JOY_AXIS_LEFT_X, 0.0)
	await _push_axis(JOY_AXIS_LEFT_Y, 0.0)
	assert_true(await _wait_step_input())
	assert_eq(view.controls._blocked_stick, Vector2.ZERO, "列内回中清掉摇杆锁")
	var tick0: int = session.ctx.state.calendar.tick
	await _push_pad(JOY_BUTTON_DPAD_DOWN)
	await _push_pad(JOY_BUTTON_DPAD_DOWN)
	await _push_pad(JOY_BUTTON_A)
	assert_true(await _wait_menu(true), "自由转舵下列内回中后 A 立即打开舰队")
	assert_eq(main.ui.menu_id, &"sea.fleet")
	assert_eq(session.ctx.state.calendar.tick, tick0)
	main.ui.cancel()
	assert_true(await _wait_menu(false))
	assert_true(await _wait_step_input())
	# 关菜单后重新推斜向摇杆，可立即恢复自由转舵。
	await _push_axis(JOY_AXIS_LEFT_X, 0.8)
	await _push_axis(JOY_AXIS_LEFT_Y, 0.6)
	assert_ne(view.controls.held, -1, "关菜单后重新推摇杆恢复自由转舵")
	await _push_axis(JOY_AXIS_LEFT_X, 0.0)
	await _push_axis(JOY_AXIS_LEFT_Y, 0.0)


## P1：补间内 Shift 定向已排队后，同帧在 deferred 刷队列前按 LT 开列，不得推进航步或重建目标，收列也不重放。
func test_p1_queued_shift_steer_dropped_when_sea_menu_opens() -> void:
	if not await _at_sea(false, 1):
		return
	var hud: GameHud = main.presentation.hud
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	view.controls.steering.enabled = true
	var right_down: InputEventKey = InputEventKey.new()
	right_down.keycode = KEY_RIGHT
	right_down.physical_keycode = KEY_RIGHT
	right_down.pressed = true
	get_viewport().push_input(right_down, true)
	var right_up: InputEventKey = InputEventKey.new()
	right_up.keycode = KEY_RIGHT
	right_up.physical_keycode = KEY_RIGHT
	right_up.pressed = false
	get_viewport().push_input(right_up, true)
	await get_tree().process_frame
	# 同帧补间内 Shift 点船左下方排队 move，再紧接着按 LT 展开指令列（抢在 deferred _flush_queued 前）。
	var ship_screen: Vector2 = view.stage.camera().unproject_position(view.player.position)
	var shift_click: InputEventMouseButton = InputEventMouseButton.new()
	shift_click.button_index = MOUSE_BUTTON_LEFT
	shift_click.pressed = true
	shift_click.shift_pressed = true
	shift_click.position = ship_screen + Vector2(-180, 90)
	get_viewport().push_input(shift_click, true)
	assert_eq(view.controls._queued, &"move", "发 LT 前确已排队 Shift move")
	var lt_down: InputEventJoypadMotion = InputEventJoypadMotion.new()
	lt_down.axis = JOY_AXIS_TRIGGER_LEFT
	lt_down.axis_value = 0.95
	get_viewport().push_input(lt_down, true)
	var tick_at_open: int = session.ctx.state.calendar.tick
	var pos_at_open: Vector2i = Vector2i(
		session.ctx.state.player_fleet().world_x, session.ctx.state.player_fleet().world_y
	)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _wait_seconds(0.5)
	assert_true(hud.sea_menu.open, "命令列保持展开")
	assert_eq(session.ctx.state.calendar.tick, tick_at_open, "开列后排队中的 Shift 移动不得再走一拍")
	assert_eq(
		Vector2i(
			session.ctx.state.player_fleet().world_x, session.ctx.state.player_fleet().world_y
		),
		pos_at_open,
		"船位不变"
	)
	assert_eq(view.controls.steering.aim, Vector2.ZERO, "不得按八向重建掉头目标")
	assert_eq(view.controls._queued, &"", "旧移动队列已清除")
	await _push_key(KEY_ESCAPE)
	await _wait_seconds(0.4)
	assert_eq(session.ctx.state.calendar.tick, tick_at_open, "收列后也不得重放旧 Shift 移动")


## P2：S 下锚后在选格（5/X）或暂停期间回中左摇杆，退出后单轴推动即解锁；未回中则仍保持锁定。
func test_p2_blocked_stick_clears_during_map_pick_and_pause() -> void:
	if not await _at_sea(false, 1):
		return
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	view.controls.steering.enabled = true
	# 1) 选格中回中：退出后单轴推东立即可动。
	await _push_axis(JOY_AXIS_LEFT_X, 0.9)
	await _push_axis(JOY_AXIS_LEFT_Y, -0.8)
	await _push_key(KEY_S)
	assert_true(await _wait_step_input())
	assert_true(session.ctx.state.voyage.anchored, "S 已下锚")
	assert_ne(view.controls._blocked_stick, Vector2.ZERO, "下锚锁定未回中摇杆")
	await _push_key(KEY_5)
	await wait_process_frames(6)
	assert_true(view.controls.is_map_mode(), "已进选格")
	await _push_axis(JOY_AXIS_LEFT_X, 0.0)
	await _push_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _push_key(KEY_ESCAPE)
	await _wait_seconds(0.4)
	assert_false(view.controls.is_map_mode())
	assert_eq(view.controls._blocked_stick, Vector2.ZERO, "选格内回中已解除摇杆锁")
	assert_true(await _wait_step_input())
	var tick_before_west: int = session.ctx.state.calendar.tick
	# 里斯本向西为开阔大西洋：单轴推正西立即可解锚并持续航行。
	await _push_axis(JOY_AXIS_LEFT_X, -1.0)
	assert_eq(view.controls.held, 6, "退出选格后单推正西即可恢复航行")
	assert_false(session.ctx.state.voyage.anchored, "单轴推动已解除下锚态")
	assert_gt(session.ctx.state.calendar.tick, tick_before_west, "单轴推动立即推进航步")
	await _push_axis(JOY_AXIS_LEFT_X, 0.0)
	assert_true(await _wait_step_input())
	# 2) 反例：选格中未回中，退出后仍锁定不得误起锚。
	await _push_axis(JOY_AXIS_LEFT_X, 0.9)
	await _push_axis(JOY_AXIS_LEFT_Y, -0.8)
	await _push_key(KEY_S)
	assert_true(await _wait_step_input())
	assert_true(session.ctx.state.voyage.anchored)
	await _push_key(KEY_5)
	await wait_process_frames(6)
	await _push_key(KEY_ESCAPE)
	await _wait_seconds(0.4)
	assert_true(await _wait_step_input())
	var tick_locked: int = session.ctx.state.calendar.tick
	await _push_axis(JOY_AXIS_LEFT_X, -0.95)
	assert_eq(view.controls.held, -1, "未回中时退出选格仍保持摇杆锁")
	assert_true(session.ctx.state.voyage.anchored, "未回中不得解除下锚")
	assert_eq(session.ctx.state.calendar.tick, tick_locked, "未回中不得推进航步")
	# 3) 暂停期间回中同样解锁。
	view.set_input_paused(true)
	await _push_axis(JOY_AXIS_LEFT_X, 0.0)
	await _push_axis(JOY_AXIS_LEFT_Y, 0.0)
	view.set_input_paused(false)
	assert_eq(view.controls._blocked_stick, Vector2.ZERO, "暂停期间回中同样解锁")


## P2：展开指令列时 Shift 点列外海面只收起指令列，不得同一次点击触发自由定向；开列时在途自由弧立停。
func test_p2_shift_close_no_steer_and_mid_arc_freezes_on_open() -> void:
	if not await _at_sea(false, 1):
		return
	var hud: GameHud = main.presentation.hud
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	view.controls.steering.enabled = true
	# 1) 鼠标开列后 Shift 点列外海面：仅收列，不走步也不起舵。
	await RealInput.press(self, hud.sea_menu.button)
	await wait_process_frames(2)
	assert_true(hud.sea_menu.open)
	var tick_before: int = session.ctx.state.calendar.tick
	var ship_screen: Vector2 = view.stage.camera().unproject_position(view.player.position)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.shift_pressed = true
	click.position = ship_screen + Vector2(200, 60)
	get_viewport().push_input(click, true)
	await _wait_seconds(0.4)
	assert_false(hud.sea_menu.open, "Shift 点列外收起指令列")
	assert_eq(session.ctx.state.calendar.tick, tick_before, "收列同一次 Shift 点击不得推进航步")
	assert_eq(view.controls.steering.aim, Vector2.ZERO, "收列同一次 Shift 点击不得建立自由航向")
	# 2) 在途自由弧中途按 LT 开列：立停补间，船头与位置冻结不再继续转动。
	await _push_key(KEY_RIGHT)
	assert_true(await _wait_step_input())
	var left_down: InputEventKey = InputEventKey.new()
	left_down.keycode = KEY_LEFT
	left_down.physical_keycode = KEY_LEFT
	left_down.pressed = true
	get_viewport().push_input(left_down, true)
	var left_up: InputEventKey = InputEventKey.new()
	left_up.keycode = KEY_LEFT
	left_up.physical_keycode = KEY_LEFT
	left_up.pressed = false
	get_viewport().push_input(left_up, true)
	await get_tree().process_frame
	assert_true(view._tween != null and view._tween.is_running(), "反向轻按已进入首段自由弧补间")
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	var bow_frozen: Vector2 = view.player.facing()
	var pos_frozen: Vector3 = view.player.position
	var tick_frozen: int = session.ctx.state.calendar.tick
	assert_false(view._tween != null and view._tween.is_running(), "开列立即中止在途自由弧补间")
	await _wait_seconds(0.4)
	assert_almost_eq(view.player.facing().distance_to(bow_frozen), 0.0, 0.0001, "开列后船头不再继续转动")
	assert_almost_eq(view.player.position.distance_to(pos_frozen), 0.0, 0.0001, "开列后船位不再继续漂移")
	assert_eq(session.ctx.state.calendar.tick, tick_frozen, "开列后不推进新航步")
	await _push_key(KEY_ESCAPE)


## P1（二审回归）：自由模式航行补间内普通鼠标/触屏改航保留新目标；同帧按 LT 开列仍丢弃旧点击。
func test_p1_free_mode_mid_tween_retarget_mouse_touch_and_same_frame_lt() -> void:
	if not await _at_sea(false, 1):
		return
	var hud: GameHud = main.presentation.hud
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	view.controls.steering.enabled = true
	var cell_a: Vector2i = Vector2i(107, 347)
	var cell_b: Vector2i = Vector2i(118, 369)
	# 1) 普通左键点 A 起航 → 补间中普通左键改航 B，应保留并送达 B。
	var click_a: InputEventMouseButton = InputEventMouseButton.new()
	click_a.button_index = MOUSE_BUTTON_LEFT
	click_a.pressed = true
	click_a.position = view.cell_screen_position(cell_a)
	get_viewport().push_input(click_a, true)
	await get_tree().process_frame
	assert_true(view._tween != null and view._tween.is_running(), "点 A 后进入补间")
	assert_false(view.controls.waiting, "补间中 waiting 为假")
	var click_b: InputEventMouseButton = InputEventMouseButton.new()
	click_b.button_index = MOUSE_BUTTON_LEFT
	click_b.pressed = true
	click_b.position = view.cell_screen_position(cell_b)
	get_viewport().push_input(click_b, true)
	await _wait_seconds(0.6)
	var fleet: Fleet = session.ctx.state.player_fleet()
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), cell_b, "自由模式补间内鼠标改航送达 B")
	assert_true(await _wait_step_input())
	# 2) 补间内触屏按下并松开改航 A，应保留并送达 A。
	var click_b2: InputEventMouseButton = InputEventMouseButton.new()
	click_b2.button_index = MOUSE_BUTTON_LEFT
	click_b2.pressed = true
	click_b2.position = view.cell_screen_position(cell_b)
	get_viewport().push_input(click_b2, true)
	await get_tree().process_frame
	assert_true(view._tween != null and view._tween.is_running())
	for down: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.pressed = down
		touch.position = view.cell_screen_position(cell_a)
		get_viewport().push_input(touch, true)
	await _wait_seconds(0.6)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), cell_a, "自由模式补间内触屏改航送达 A")
	assert_true(await _wait_step_input())
	# 3) 同帧点击改航 B 后立即按 LT 开列，应丢弃旧点击保持原目标 A，收列后不重放。
	var click_a2: InputEventMouseButton = InputEventMouseButton.new()
	click_a2.button_index = MOUSE_BUTTON_LEFT
	click_a2.pressed = true
	click_a2.position = view.cell_screen_position(cell_a)
	get_viewport().push_input(click_a2, true)
	await get_tree().process_frame
	assert_true(view._tween != null and view._tween.is_running(), "同帧 LT 前确在补间中")
	var click_b3: InputEventMouseButton = InputEventMouseButton.new()
	click_b3.button_index = MOUSE_BUTTON_LEFT
	click_b3.pressed = true
	click_b3.position = view.cell_screen_position(cell_b)
	get_viewport().push_input(click_b3, true)
	assert_ne(view.controls._queued_target, TravelInput.NO_TARGET, "发 LT 前确已排队新点")
	var lt_down: InputEventJoypadMotion = InputEventJoypadMotion.new()
	lt_down.axis = JOY_AXIS_TRIGGER_LEFT
	lt_down.axis_value = 0.95
	get_viewport().push_input(lt_down, true)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _wait_seconds(0.5)
	assert_true(hud.sea_menu.open, "同帧按 LT 后命令列保持展开")
	assert_eq(view.controls._queued_target, TravelInput.NO_TARGET, "开列已丢弃排队中的海面点击")
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), cell_a, "开列未应用已丢弃的改航点 B")
	await _push_key(KEY_ESCAPE)
	await _wait_seconds(0.4)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), cell_a, "收列后也不重放已丢弃的改航点 B")


func _wait_moving_tween(view: Hd2dSeaView) -> bool:
	var elapsed: float = 0.0
	while elapsed < 2.0:
		if view._tween != null and view._tween.is_running() and not view.controls.waiting:
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return false


func _verify_same_frame_stop_priority(live_idle: bool) -> void:
	if not await _at_sea(live_idle, 1):
		return
	var view: Hd2dSeaView = main.presentation.view as Hd2dSeaView
	view.controls.steering.enabled = true
	var cell_a: Vector2i = Vector2i(107, 347)
	var cell_b: Vector2i = Vector2i(118, 369)
	var fleet: Fleet = session.ctx.state.player_fleet()
	var orders: Array[bool] = [true]
	if not live_idle:
		orders.append(false)
	for use_touch: bool in [false, true]:
		for stop_first: bool in orders:
			if session.ctx.state.voyage.anchored:
				session.ctx.state.voyage.anchored = false
			if not live_idle:
				assert_true(await _wait_step_input(), "关漂航下先回到等待输入")
			var start_a: InputEventMouseButton = InputEventMouseButton.new()
			start_a.button_index = MOUSE_BUTTON_LEFT
			start_a.pressed = true
			start_a.position = view.cell_screen_position(cell_a)
			get_viewport().push_input(start_a, true)
			assert_true(await _wait_moving_tween(view), "点 A 后进入运行补间且 waiting=false")
			var send_s: Callable = func() -> void:
				for down: bool in [true, false]:
					var s_ev: InputEventKey = InputEventKey.new()
					s_ev.keycode = KEY_S
					s_ev.physical_keycode = KEY_S
					s_ev.pressed = down
					get_viewport().push_input(s_ev, true)
			var send_b: Callable = func() -> void:
				if not use_touch:
					var click_b: InputEventMouseButton = InputEventMouseButton.new()
					click_b.button_index = MOUSE_BUTTON_LEFT
					click_b.pressed = true
					click_b.position = view.cell_screen_position(cell_b)
					get_viewport().push_input(click_b, true)
				else:
					for down: bool in [true, false]:
						var touch_b: InputEventScreenTouch = InputEventScreenTouch.new()
						touch_b.pressed = down
						touch_b.position = view.cell_screen_position(cell_b)
						get_viewport().push_input(touch_b, true)
			if stop_first:
				send_s.call()
				assert_eq(view.controls._queued, &"stop", "S 后已排队停船")
				send_b.call()
			else:
				send_b.call()
				send_s.call()
			await _wait_seconds(0.7)
			assert_true(
				session.ctx.state.voyage.anchored,
				"live=%s touch=%s stop_first=%s：同帧停船必须下锚" % [live_idle, use_touch, stop_first]
			)
			assert_eq(
				Vector2i(fleet.target_x, fleet.target_y),
				cell_a,
				"live=%s touch=%s stop_first=%s：同帧停船不得改航 B" % [live_idle, use_touch, stop_first]
			)


## P2（三审回归）：关漂航下，自由模式补间中 S 与鼠标/触屏改航同帧交叉，两顺序均保持 S 停船优先。
func test_p2_same_frame_stop_wins_over_mouse_and_touch_retarget() -> void:
	await _verify_same_frame_stop_priority(false)


## P2（三审回归）：开真实漂航下，自由模式补间中 S 与鼠标/触屏改航同帧交叉，两顺序均保持下锚。
func test_p2_same_frame_stop_wins_under_live_drift() -> void:
	await _verify_same_frame_stop_priority(true)


## RCW-0284：用真实菜单钮关掉鼠标打开的根栏和直达键打开的子栏，重新展开不留高亮或焦点。
func test_rcw0284_menu_button_collapses_roots_and_nested_options() -> void:
	if not await _at_sea():
		return
	var hud: GameHud = main.presentation.hud
	for index: int in [0, 2, 4]:
		await RealInput.press(self, hud.sea_menu.button)
		assert_true(hud.sea_menu.open)
		await RealInput.press(self, hud.command_buttons[index])
		assert_true(await _wait_menu(true))
		assert_eq(hud.active_command, index)
		assert_eq(hud.sea_menu.arrow.text, "▲")
		await RealInput.press(self, hud.sea_menu.button)
		await _assert_collapsed()
	await _push_key(KEY_F4)
	assert_true(await _wait_menu(true))
	assert_false(hud.sea_menu.open, "快捷键经高亮展开指令列")
	assert_eq(main.ui.menu_id, &"sea.29")
	await RealInput.press(self, main.ui._buttons[5])
	assert_eq(main.ui.menu_id, &"app.sea_options")
	await RealInput.press(self, hud.sea_menu.button)
	await _assert_collapsed()
	await RealInput.press(self, hud.sea_menu.button)
	assert_true(hud.command_buttons[2].is_visible_in_tree(), "可再次展开")
	await _push_key(KEY_ESCAPE)


func _assert_collapsed() -> void:
	var hud: GameHud = main.presentation.hud
	assert_true(await _wait_menu(false), "子栏逐层退出")
	await wait_process_frames(4)
	assert_false(hud.sea_menu.expanded(hud.active_command))
	assert_eq(hud.sea_menu.arrow.text, "▼")
	assert_eq(hud._sea_clear, 0)
	assert_false(hud.command_buttons[0].is_visible_in_tree())
	assert_false(main.ui._panel.visible)
	var focus: Control = get_viewport().gui_get_focus_owner()
	assert_true(focus == null or not main.ui._list.is_ancestor_of(focus))
	assert_true(await _wait_step_input(), "收起后恢复海上输入")


## 直达键开列时 LT、菜单键与 Esc 均能整列收起，返回的父栏不得重开命令列。
func test_rcw0284_shortcuts_close_implicit_column() -> void:
	if not await _at_sea():
		return
	for code: Key in [KEY_TAB, KEY_ESCAPE, KEY_NONE]:
		await _push_key(KEY_F)
		assert_true(await _wait_menu(true))
		assert_eq(main.ui.menu_id, &"sea.fleet")
		if code == KEY_NONE:
			await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
			await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		else:
			await _push_key(code)
		await _assert_collapsed()


## SUS-012：战前准备事件就撤掉指令列，随后出现的可取消三选不能被折叠回调误答。
func test_sus012_preparing_closes_menu_without_answering_encounter() -> void:
	if not await _at_sea():
		return
	await _check_sea_prompts()
	var hud: GameHud = main.presentation.hud
	var event: GameEvent = GameEvent.new()
	event.type = &"combat.preparing"
	await RealInput.press(self, hud.sea_menu.button)
	main.presentation.on_event(event)
	assert_false(hud.sea_menu.open)
	await _push_key(KEY_F)
	assert_true(await _wait_menu(true))
	assert_eq(hud.active_command, 2)
	main.presentation.on_event(event)
	assert_false(hud.sea_menu.expanded(hud.active_command), "未切换战斗阶段就同步收栏")
	assert_true(await _wait_menu(false))
	var prompt: MenuSpec = MenuSpec.make(&"combat.encounter")
	prompt.options.append(MenuOption.make(0, TextRef.ui("common.yes")))
	var ask: Callable = func() -> void: await main.ui.choose(prompt)
	ask.call()
	await wait_process_frames(GameHud.COLLAPSE_FRAMES + 1)
	assert_true(main.ui.active, "不能代答遇敌三选")
	assert_eq(main.ui.menu_id, &"combat.encounter")
	main.ui.cancel()


## RCW-0284：触屏经引擎合成按钮点击；水手编组退出后同步回到舰队，下一帧再退舰队。
func test_rcw0284_touch_closes_crew_and_parent_fleet() -> void:
	if not await _at_sea():
		return
	var hud: GameHud = main.presentation.hud
	await _push_key(KEY_F)
	assert_true(await _wait_menu(true))
	await RealInput.press(self, main.ui._buttons[FleetMenuFlow.CREW])
	assert_eq(main.ui.menu_id, &"fleet.crew.ship")
	var point: Vector2 = hud.sea_menu.button.get_global_rect().get_center()
	for down: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.position = point
		touch.pressed = down
		Input.parse_input_event(touch)
		await wait_process_frames(2)
	await _assert_collapsed()


## 货舱退出要单独询问。收栏只返回到问句，不能自动答复或反复打开货舱。
func test_rcw0284_cargo_close_preserves_exit_question() -> void:
	if not await _at_sea():
		return
	var hud: GameHud = main.presentation.hud
	await _push_key(KEY_F)
	assert_true(await _wait_menu(true))
	await RealInput.press(self, main.ui._buttons[FleetMenuFlow.CARGO])
	assert_eq(main.ui.menu_id, &"shipyard.cargo.ship")
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
	await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await wait_process_frames(GameHud.COLLAPSE_FRAMES + 1)
	assert_false(hud.sea_menu.expanded(hud.active_command))
	assert_true(main.ui.active)
	assert_eq(main.ui._kind, &"confirm", "保留货舱退出确认")
	await _push_key(KEY_ESCAPE)
	assert_eq(main.ui.menu_id, &"sea.fleet", "玩家取消问句后回到舰队")
	await RealInput.press(self, hud.sea_menu.button)
	await _assert_collapsed()


## RCW-0284：Esc 逐级返回，只有收栏键一键退清。覆盖快捷键和鼠标展开的两种命令列。
func test_rcw0284_escape_steps_back_inside_options_and_crew() -> void:
	if not await _at_sea():
		return
	var hud: GameHud = main.presentation.hud
	await _push_key(KEY_F4)
	assert_eq(main.ui.menu_id, &"sea.29")
	await RealInput.press(self, main.ui._buttons[5])
	assert_eq(main.ui.menu_id, &"app.sea_options")
	main.ui.submit(Choice.answer(1))
	assert_true(await _wait_menu(true))
	assert_eq(main.ui.menu_id, &"app.save")
	await _push_key(KEY_ESCAPE)
	await _assert_sea_parent(&"app.sea_options", 4)
	await _push_key(KEY_ESCAPE)
	await _assert_sea_parent(&"sea.29", 4)
	await _push_key(KEY_ESCAPE)
	await _assert_collapsed()
	await RealInput.press(self, hud.sea_menu.button)
	await RealInput.press(self, hud.command_buttons[2])
	assert_eq(main.ui.menu_id, &"sea.fleet")
	await RealInput.press(self, main.ui._buttons[FleetMenuFlow.CREW])
	assert_eq(main.ui.menu_id, &"fleet.crew.ship")
	await _push_key(KEY_ESCAPE)
	await _assert_sea_parent(&"sea.fleet", 2)
	await _push_key(KEY_ESCAPE)
	await _assert_collapsed()


func _assert_sea_parent(id: StringName, index: int) -> void:
	await wait_process_frames(GameHud.SEA_CLEAR_FRAMES + 1)
	var hud: GameHud = main.presentation.hud
	assert_true(main.ui.active)
	assert_eq(main.ui.menu_id, id)
	assert_eq(hud.active_command, index)
	assert_true(hud.sea_menu.expanded(hud.active_command))
	assert_eq(hud.sea_menu.arrow.text, "▲")
	assert_eq(hud._collapse_frames, 0)


func _collapse_by(method: StringName) -> void:
	match method:
		&"button":
			await RealInput.press(self, main.presentation.hud.sea_menu.button)
		&"tab":
			await _push_key(KEY_TAB)
		&"lt":
			await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.95)
			await _push_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)


## RCW-0284：右键退出、点菜单或用收栏键都须保留货舱确认，连续答否能继续操作。
func test_rcw0284_cargo_decline_keeps_menu_usable() -> void:
	if not await _at_sea():
		return
	var hud: GameHud = main.presentation.hud
	await _push_key(KEY_F)
	assert_eq(main.ui.menu_id, &"sea.fleet")
	await RealInput.press(self, main.ui._buttons[FleetMenuFlow.CARGO])
	await _assert_sea_parent(&"shipyard.cargo.ship", 2)
	await RealInput.click(get_tree(), get_viewport(), Vector2(640, 438), MOUSE_BUTTON_RIGHT)
	await wait_process_frames(4)
	assert_eq(hud.active_command, 2, "内部确认不清掉所属命令")
	for method: StringName in [&"button", &"lt", &"tab"]:
		assert_true(main.ui.confirm_card.visible)
		await RealInput.press(self, main.ui.confirm_card._no)
		await _assert_sea_parent(&"shipyard.cargo.ship", 2)
		await _collapse_by(method)
		await wait_process_frames(4)
		assert_true(main.ui.active and main.ui._kind == &"confirm", "仍可收栏并询问退出")
	await _push_key(KEY_ESCAPE)
	await _assert_sea_parent(&"sea.fleet", 2)
	await _push_key(KEY_ESCAPE)
	await _assert_collapsed()


## SUS-012：子栏中的消息不能撤掉高亮；真正的战前打断即使在深层也要收干净。
func _check_sea_prompts() -> void:
	var hud: GameHud = main.presentation.hud
	var question: TextRef = TextRef.ui("title.return_confirm")
	for card: bool in [false, true]:
		await RealInput.press(self, hud.sea_menu.button)
		assert_true(hud.sea_menu.open)
		var ask: Callable = func() -> void:
			if card:
				await main.ui.choose(ConfirmCardSpec.question(question))
			else:
				await main.ui.confirm(question)
		ask.call()
		await wait_process_frames(4)
		assert_false(hud.sea_menu.open, "单独展开的命令列要让出问句位置")
		assert_true(main.ui.active)
		main.ui.submit(Choice.answer(0))
		await _assert_collapsed()
	for method: StringName in [&"lt", &"tab", &"preparing"]:
		await _push_key(KEY_F4)
		assert_eq(main.ui.menu_id, &"sea.29")
		await RealInput.press(self, main.ui._buttons[5])
		var note: FormattedText = FormattedText.new()
		note.text = "选项说明"
		var show_note: Callable = func() -> void: await main.text_box.present(note)
		show_note.call()
		await wait_process_frames(4)
		assert_eq(hud.active_command, 4)
		main.text_box.dismiss()
		await _assert_sea_parent(&"app.sea_options", 4)
		if method == &"lt":
			main.ui.submit(Choice.answer(3))  # 选项内的返回标题问句。
			await wait_process_frames(4)
			assert_eq(main.ui._kind, &"confirm")
			assert_eq(hud.active_command, 4)
			main.ui.submit(Choice.answer(0))
			await _assert_sea_parent(&"app.sea_options", 4)
		if method == &"preparing":
			var event: GameEvent = GameEvent.new()
			event.type = &"combat.preparing"
			main.presentation.on_event(event)
			assert_false(hud.sea_menu.expanded(hud.active_command))
		else:
			await _collapse_by(method)
		await _assert_collapsed()
