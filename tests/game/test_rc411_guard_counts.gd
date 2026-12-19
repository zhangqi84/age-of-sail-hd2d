# 需求：REQ-M13-PRESENT   验收：无（RC-411 防回退守门：海上开合指令列、打开通用菜单不再重解析清单、不重排舰队栏）
# RC-411 实测：开合指令列每次整套重排舰队栏（35～43 ms），打开菜单每取一张切图都重解析 461 KB 界面清单（25～35 ms）。
# #1678、#1680 修后两处都应为 0 次；这里在发布配置、真实内容、真实航海流程里用次数断言守住，不用毫秒阈值（服务器负载会抖）。
# 海战回合事件整串只刷新一次由 test_rc412_drain_coalesce.gd 守（发布配置，40 个序位刷新次数＝1）。
# RC19 残余：开菜单时同步读回整屏做存档缩略图（每次 13～17 ms），流程连着开菜单（返回上一级、选项开下一级）时也抓；
# 改为只在空闲后第一次开菜单时抓。下面用判定次数（无头也计）守住：连着开为 0 次、空闲后开为 1 次。
extends UiWalkTest

const ROUNDS: int = 5

var _sea_result: FlowResult


func after_each() -> void:
	if is_instance_valid(main):
		await main.prepare_shutdown()
	await super()


func test_sea_menu_and_generic_menu_skip_manifest_and_fleet_refit() -> void:
	if not await _at_sea():
		return
	var hud: GameHud = main.presentation.hud
	# 先各走一遍，让首见的切图与清单进缓存（冷开本来就要读一次）。
	await _toggle_sea_menu(hud)
	await _open_and_close_menu()
	var parsed: int = ArtResolver.parsed_documents
	var refits: int = hud.fleet_bar.refits
	for round_index: int in ROUNDS:
		await _toggle_sea_menu(hud)
		await _open_and_close_menu()
	assert_eq(ArtResolver.parsed_documents - parsed, 0, "热路径不再读盘解析清单（RC-411 #1678）")
	assert_eq(hud.fleet_bar.refits - refits, 0, "开合指令列、开菜单不重排舰队栏（RC-411 #1680）")


func test_chained_menus_skip_thumbnail_capture() -> void:
	if not await _at_sea():
		return
	var thumb: SaveThumbnail = main.presentation._thumbnail
	var view: SeaViewBase = main.presentation.view as SeaViewBase
	await _idle()
	var grabs: int = thumb.grabs
	var skipped: int = thumb.skipped
	view.request_sidebar(&"info")
	assert_true(await _menu_open(), "空闲时点情报打开菜单（前提）")
	assert_eq(thumb.grabs - grabs, 1, "空闲后第一次开菜单照常抓缩略图")
	var first: StringName = main.ui.menu_id
	var entry: Button = null
	for button: Button in main.ui._buttons:
		if not button.disabled:
			entry = button
			break
	assert_not_null(entry, "情报菜单有可选项（前提）")
	if entry == null:
		return
	await RealInput.press(self, entry)
	assert_true(await _menu_open(), "情报选项打开下一级（前提）")
	assert_ne(main.ui.menu_id, first, "已进下一级（前提）")
	main.ui.cancel()
	assert_true(await _menu_open(), "返回上一级重开情报菜单（前提）")
	main.ui.cancel()
	for frame: int in 4:
		await get_tree().process_frame
	assert_eq(thumb.grabs - grabs, 1, "打开下一级、返回上一级都不再抓（RC-411 RC19 残余）")
	assert_gte(thumb.skipped - skipped, 2, "连着开的两次记为跳过")
	await _idle()
	view.request_sidebar(&"info")
	assert_true(await _menu_open(), "空闲后再开情报（前提）")
	assert_eq(thumb.grabs - grabs, 2, "空闲之后再开菜单又会抓")
	main.ui.cancel()


## 等过连着开的判定时长，模拟玩家停在海上一会儿。
func _idle() -> void:
	# 判定按墙钟，测试可能定帧快跑，这里也按墙钟等。
	var until: int = Time.get_ticks_msec() + SaveThumbnail.CHAIN_MSEC + 100
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _menu_open() -> bool:
	for frame: int in 180:
		if main.ui.active:
			return true
		await get_tree().process_frame
	return false


func _toggle_sea_menu(hud: GameHud) -> void:
	hud.set_sea_open(true)
	assert_true(hud.command_buttons[0].visible, "指令列展开（前提）")
	await get_tree().process_frame
	hud.set_sea_open(false)
	await get_tree().process_frame


func _open_and_close_menu() -> void:
	var spec: MenuSpec = MenuSpec.make(&"sea.29", SeaMenuFlow.options(session.ctx))
	_open(spec)
	assert_true(main.ui.active, "航海菜单打开（前提）")
	for frame: int in 2:
		await get_tree().process_frame
	main.ui.cancel()
	for frame: int in 2:
		await get_tree().process_frame


func _open(spec: MenuSpec) -> void:
	await main.ui.choose(spec)


## 开局母港出港，等到海上逐步输入（同 test_rc056_sea_mouse_flow）。
func _at_sea() -> bool:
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
	state.settings.sea_delay = 1
	session.from_port = state.world.current_port_id
	session.phase = GameFlow.Phase.SEA
	session.sea_input_ready = true
	main.switch_stage(GameFlow.Phase.SEA)
	# 缩略图冷却按墙钟等待。固定在同一航海步，避免无头快跑时漂航补间占满等待菜单的帧数。
	(main.presentation.view as Hd2dSeaView).idle_steps = false
	_run_sea()
	var elapsed: float = 0.0
	while elapsed < 20.0:
		if main.interaction.is_waiting_step_input():
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	assert_true(false, "出港后进入海上逐步输入（前提）")
	return false


func _run_sea() -> void:
	main.shutdown.flow_running = true
	_sea_result = await SeaPhaseFlow.run(session)
	main.shutdown.flow_running = false


## 真实航海步输入：左栏直接连切，旧子流程退出后新命令只执行一次，期间不消耗航海步。
func test_sea_sidebar_changes_submenu_in_same_voyage_step() -> void:
	if not await _at_sea():
		return
	var hud: GameHud = main.presentation.hud
	var view: SeaViewBase = main.presentation.view as SeaViewBase
	view.request_sidebar(&"info")
	assert_true(await _menu_open())
	var tick: int = session.ctx.state.calendar.tick
	var ids: Array[StringName] = [&"fleet.information", &"sea.menu27", &"sea.fleet", &"sea.menu28"]
	for index: int in [1, 2, 3, 0]:
		await wait_process_frames(4)
		var button: Button = hud.command_buttons[index]
		assert_true(button.is_visible_in_tree())
		await RealInput.press(self, button)
		assert_true(await _menu_open())
		assert_eq(main.ui.menu_id, ids[index])
		assert_eq(session.ctx.state.calendar.tick, tick)
	main.ui.cancel()


## P1（DEC-FLEET-MENU-SPLIT / P7）：海上真实等待态下，键盘（F 直达与展开栏导航）及手柄（LT 与子菜单按左退回主栏）
## 均可打开“舰队”菜单并取消返回，期间不消耗航海步。
func test_sea_fleet_reachable_by_keyboard_and_gamepad_without_extra_step() -> void:
	if not await _at_sea():
		return
	var tick: int = session.ctx.state.calendar.tick
	var hud: GameHud = main.presentation.hud
	# 1) 键盘 F 直接打开海上舰队菜单，取消返回不推进航海步。
	var f_key: InputEventKey = InputEventKey.new()
	f_key.keycode = KEY_F
	f_key.physical_keycode = KEY_F
	f_key.pressed = true
	get_viewport().push_input(f_key, true)
	assert_true(await _menu_open(), "键盘 F 打开海上舰队菜单")
	assert_eq(main.ui.menu_id, &"sea.fleet")
	assert_eq(session.ctx.state.calendar.tick, tick)
	main.ui.cancel()
	await wait_process_frames(6)
	# 2) 手柄 LB 打开人事 → 十字键左退回左栏 → 十字键下移到舰队 → A 确认打开海舰队，B 取消返回。
	for btn: JoyButton in [
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A
	]:
		for pressed: bool in [true, false]:
			var pad: InputEventJoypadButton = InputEventJoypadButton.new()
			pad.button_index = btn
			pad.pressed = pressed
			get_viewport().push_input(pad, true)
			await wait_process_frames(2)
		await wait_process_frames(4)
	assert_true(await _menu_open(), "手柄从子菜单按左退回主栏并选进舰队")
	assert_eq(main.ui.menu_id, &"sea.fleet")
	assert_eq(session.ctx.state.calendar.tick, tick, "全程不消耗航海步")
	main.ui.cancel()
	await wait_process_frames(6)
	# 3) 手柄 LT 直接展开海上指令列 → 十字键下移两格到舰队 → A 确认打开舰队。
	var lt_down: InputEventJoypadMotion = InputEventJoypadMotion.new()
	lt_down.axis = JOY_AXIS_TRIGGER_LEFT
	lt_down.axis_value = 0.9
	get_viewport().push_input(lt_down, true)
	await wait_process_frames(3)
	assert_true(hud.sea_menu.open, "手柄 LT 直接展开海上主命令列")
	var lt_up: InputEventJoypadMotion = InputEventJoypadMotion.new()
	lt_up.axis = JOY_AXIS_TRIGGER_LEFT
	lt_up.axis_value = 0.0
	get_viewport().push_input(lt_up, true)
	await wait_process_frames(2)
	for btn: JoyButton in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_A]:
		for pressed: bool in [true, false]:
			var pad: InputEventJoypadButton = InputEventJoypadButton.new()
			pad.button_index = btn
			pad.pressed = pressed
			get_viewport().push_input(pad, true)
			await wait_process_frames(2)
	assert_true(await _menu_open(), "LT 展开后手柄方向键与 A 进入舰队")
	assert_eq(main.ui.menu_id, &"sea.fleet")
	assert_eq(session.ctx.state.calendar.tick, tick, "LT 导航同样不消耗航海步")
	main.ui.cancel()
