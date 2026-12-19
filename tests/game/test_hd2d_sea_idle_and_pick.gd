# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/world-map.md §4.5（Q4-A）；审计 NAV-8、NAV-18。
# 海上无输入步：没有按键就交空命令（core 当作无输入步：按航向续航、自动航行推进一步）；2026-11-14 起“海上速度”的
# 时长并进补间（test_hd2d_sea_continuous），没有补间时补足一个周期再交；有输入提前结束，暂停时不计。点选框内的海面等于“打开任意点航行 + 选中这一格”；点到选框外按点击方向
# 收到选框边上那一格（RC-056，Hd2dSeaClick）。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
var _saved_size: Vector2i = Vector2i.ZERO


func before_each() -> void:
	_saved_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame


func after_each() -> void:
	if _saved_size.x > 0 and _saved_size.y > 0:
		get_window().size = _saved_size
		await get_tree().process_frame


func _view() -> Hd2dSeaView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.enter(session.ctx.state)
	return view


## 计时用手动时钟推进（ManualSeaClock），断言不依赖墙上时间：服务器忙时一帧可能超过一个周期。
func test_idle_step_returns_empty_command_after_sea_delay() -> void:
	var view: Hd2dSeaView = _view()
	var clock: ManualSeaClock = ManualSeaClock.new()
	view.clock = clock
	var settings: SessionSettings = view.session.ctx.state.settings
	settings.sea_delay = 0
	assert_eq(view.idle_seconds(), 0.0, "海上速度 0 不等待")
	var probe: Array[SeaCommand] = []
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	for frame: int in 3:
		await get_tree().process_frame
	assert_eq(probe.size(), 1, "没有输入也交出一步")
	assert_true(probe[0].cancelled, "空命令即无输入步")
	settings.sea_delay = 3
	assert_almost_eq(view.idle_seconds(), 0.3, 0.0001)
	wait.call()
	await get_tree().process_frame
	clock.advance(view.step_duration() * 0.5)
	assert_eq(probe.size(), 1, "计时未到")
	view.controls.answered.emit(&"menu", 0)
	assert_eq(probe.size(), 2, "有输入提前结束")
	assert_eq(probe[1].action, &"menu")
	settings.sea_delay = 1
	view.controls.paused = true
	wait.call()
	await get_tree().process_frame
	clock.advance(view.step_duration() + 0.3)
	assert_eq(probe.size(), 2, "暂停时不交无输入步")
	assert_eq(clock.pending(), 1, "暂停中按海上速度重新计时，这一拍不丢")
	view.controls.paused = false
	clock.advance(0.1)
	assert_eq(probe.size(), 3, "解除暂停后照常计时")
	assert_true(probe[2].cancelled)
	view.idle_steps = false
	settings.sea_delay = 0
	wait.call()
	for frame: int in 3:
		await get_tree().process_frame
	assert_eq(probe.size(), 3, "关掉无输入步时一直等输入")
	view.controls.answered.emit(&"stop", 0)
	assert_eq(probe[3].action, &"stop")
	view.leave()


func test_click_sea_opens_destination_and_selects_cell() -> void:
	var view: Hd2dSeaView = _view()
	view.idle_steps = false
	var probe: Array[SeaCommand] = []
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame
	var cell: Vector2i = Vector2i(5, 4)
	var hud := GameHud.new()
	add_child_autofree(hud)
	hud.set_phase(GameFlow.Phase.SEA)
	hud._bind_sea(view)
	hud.fleet_bar.set_collapsed(false)
	await RealInput.click(get_tree(), get_viewport(), view.cell_screen_position(cell))
	assert_true(hud.fleet_bar.collapsed, "同一次点海收起详情并发出航行目标")
	assert_eq(probe.size(), 1)
	assert_eq(probe[0].action, &"destination", "点海面进任意点航行")
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"voyage.destination"
	spec.options = [
		MenuOption.make(0, TextRef.ui("voyage.destination.point", [3, 2])),
		MenuOption.make(26, TextRef.ui("voyage.destination.point", [cell.x, cell.y])),
	]
	var choice: Choice = await view.pick_on_map(spec)
	assert_false(choice.cancelled)
	assert_eq(choice.value, 26, "选点直接落在点过的格")
	# 选框（origin 起 23×23）外同分段的格：直接经 WORLD_CELL 传入完整目标格，不再截断到选框边上。
	wait.call()
	await get_tree().process_frame
	var outside: Vector2i = view.origin + Vector2i(-1, 0)
	view._target(view.cell_screen_position(outside))
	assert_eq(probe.size(), 2, "选框外也进任意点航行")
	assert_eq(probe[1].action, &"destination")
	spec.options = [
		MenuOption.make(0, TextRef.ui("voyage.destination.point", [3, 2])),
	]
	var edge_choice: Choice = await view.pick_on_map(spec)
	assert_false(edge_choice.cancelled)
	assert_eq(MapPickSpec.world_cell(edge_choice), outside, "选框外同段点选保留实际目标格")
	view.leave()


## 地图选格（登陆、侦察、任意点航行）的键盘光标从旗舰所在格起步，不从选框左上角起步（线 7 2026-11-15）；
## 鼠标模式下起步不画键盘光标（主导 2026-11-15）。
func test_pick_cursor_starts_at_flagship() -> void:
	var view: Hd2dSeaView = _view()
	view.idle_steps = false
	# 夹具不给解析器，标记层没配置；用占位色块配上，好看光标显隐。
	view.markers.configure({}, null, 1.0)
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"voyage.landing"
	spec.options = [MenuOption.make(0, TextRef.ui("voyage.destination.point", [15, 12]))]
	var result: Array[Choice] = []
	var pick: Callable = func() -> void: result.append(await view.pick_on_map(spec))
	pick.call()
	await get_tree().process_frame
	assert_eq(view.origin + view._pick_cursor, view._position, "光标落在旗舰所在格")
	assert_true(view.markers.cursor.visible, "键盘模式画光标")
	view.picked.emit(Choice.cancel())
	await get_tree().process_frame
	assert_eq(result.size(), 1, "选格已结束")
	# 鼠标模式：选格起步不画键盘光标，按方向键后再出现。
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	view.markers._input(click)
	pick.call()
	await get_tree().process_frame
	assert_false(view.markers.cursor.visible, "鼠标模式不画键盘光标")
	view._map_direction(2)
	assert_true(view.markers.cursor.visible, "按方向后光标出现")
	view.picked.emit(Choice.cancel())
	await get_tree().process_frame
	view.leave()


## RC-076：海上开着偏好（set_paused）时计时到点，关掉偏好后时间照常走、点击仍能交出命令。
func test_idle_tick_during_preferences_pause_is_not_lost() -> void:
	var view: Hd2dSeaView = _view()
	var clock: ManualSeaClock = ManualSeaClock.new()
	view.clock = clock
	var settings: SessionSettings = view.session.ctx.state.settings
	settings.sea_delay = 1
	var probe: Array[SeaCommand] = []
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	# 无输入步不再先等“海上速度”（并进补间），等待开始前就暂停，计时在暂停中到点。
	view.controls.set_paused(true)
	wait.call()
	await get_tree().process_frame
	clock.advance(0.35)
	await get_tree().process_frame
	assert_eq(probe.size(), 0, "暂停时不交无输入步")
	assert_false(view.controls.waiting, "暂停时不接输入")
	view.controls.set_paused(false)
	assert_true(view.controls.waiting, "解除暂停后重新接输入")
	clock.advance(0.35)
	await get_tree().process_frame
	assert_eq(probe.size(), 1, "解除暂停后照常交无输入步，时间不停")
	wait.call()
	await get_tree().process_frame
	view.controls.submit(&"menu", 0)
	assert_eq(probe.size(), 2, "点击、按键照常交出命令")
	view.leave()


## SUS-010/012：用真实战斗与单挑叠层覆盖海面，输入既不传给下层，也不在下一次等待时重放。
func test_battle_and_duel_shield_sea_and_preserve_autopilot() -> void:
	var view: Hd2dSeaView = _view()
	view.idle_steps = false
	var controls: TravelInput = view.controls
	var fleet: Fleet = view.session.ctx.state.player_fleet()
	var route: Vector2i = Vector2i(17, 18)
	fleet.target_x = route.x
	fleet.target_y = route.y
	view.session.ctx.state.voyage.auto_navigation = true
	var point: Vector2 = Vector2(640, 438)
	await RealInput.click(get_tree(), get_viewport(), point)
	assert_eq(controls._queued_target, point, "前提：等待门关着时海面点击会排队")
	controls.queue_command(&"fleet_command", 7)
	controls.hold_direction(3, true)
	# 另放一个未暂停的探针，单独验证上层确实消费了指针事件。
	var probe: TravelInput = TravelInput.new()
	probe.sea = true
	add_child_autofree(probe)
	var battle: Hd2dBattleView = Hd2dBattleView.new()
	add_child_autofree(battle)
	await wait_process_frames(2)
	assert_true(view._covered and controls.paused)
	assert_false(controls.command_pending)
	assert_false(controls._queued_command)
	assert_eq(controls._queued_value, 0)
	assert_eq(controls.held, -1)
	view.set_input_paused(true)
	view.set_input_paused(false)
	assert_true(controls.paused, "关闭偏好不解除海战暂停")
	await _covered_clicks(point, controls, probe)
	var duel: Hd2dDuelView = Hd2dDuelView.new()
	add_child_autofree(duel)
	await _covered_clicks(point, controls, probe)
	duel.hide_view()
	await wait_process_frames(2)
	assert_true(controls.paused, "接舷单挑结束后仍有海战")
	view.set_input_paused(true)
	battle.hide_view()
	await wait_process_frames(2)
	assert_false(view._covered)
	assert_true(controls.paused, "海战结束不解除偏好暂停")
	view.set_input_paused(false)
	assert_false(controls.paused)
	var answers: Array[SeaCommand] = []
	var ask: Callable = func() -> void: answers.append(await view.request_input())
	ask.call()
	var release: InputEventScreenTouch = InputEventScreenTouch.new()
	release.position = point
	get_viewport().push_input(release, true)
	await wait_process_frames(3)
	assert_true(answers.is_empty(), "恢复海面不交新目标或多余航步")
	assert_true(controls.waiting)
	assert_true(view.session.ctx.state.voyage.auto_navigation)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), route)
	view.leave()
	assert_true(controls.paused)
	await RealInput.click(get_tree(), get_viewport(), point)
	assert_false(controls.command_pending, "离开后残留节点不再排队")
	view.enter(view.session.ctx.state)
	assert_false(controls.paused)
	view.leave()


func _covered_clicks(point: Vector2, controls: TravelInput, probe: TravelInput) -> void:
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP]:
		await RealInput.click(get_tree(), get_viewport(), point, button)
	for down: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.pressed = down
		touch.position = point
		get_viewport().push_input(touch, true)
	assert_true(controls.paused)
	assert_eq(controls._queued_target, TravelInput.NO_TARGET)
	assert_false(controls.command_pending)
	assert_false(probe.command_pending, "战斗空白处的鼠标和触屏输入都已消费")


## SUS-012：逃跑／投降可以从准备直接到结束；没有战场叠层也必须丢弃旧输入并恢复等待。
func test_preparing_without_battle_discards_queue_and_resumes() -> void:
	var view: Hd2dSeaView = _view()
	view.idle_steps = false
	var point: Vector2 = Vector2(640, 438)
	await RealInput.click(get_tree(), get_viewport(), point)
	view.controls.queue_command(&"fleet_command", 7)
	view._queued_pick = Vector2i(9, 12)
	assert_true(view.controls.command_pending)
	var event: GameEvent = GameEvent.new()
	event.type = &"combat.preparing"
	view.on_event(event)
	assert_true(view.controls.paused)
	assert_false(view.controls.command_pending)
	await RealInput.click(get_tree(), get_viewport(), point)
	assert_false(view.controls.command_pending)
	event.type = &"combat.ended"
	view.on_event(event)
	assert_false(view.controls.paused)
	view.controls.waiting = true
	await wait_process_frames(2)
	assert_true(view.controls.waiting)
	assert_eq(view._queued_pick, Vector2i(-1, -1))
	view.leave()
