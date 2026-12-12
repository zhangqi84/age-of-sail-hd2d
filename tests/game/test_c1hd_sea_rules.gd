# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# C1 第二步：删忠实 2D 视图前，把 tests/game/test_classic_movement.gd 在经典海上视图上验过的交互规则补到
# HD 海上视图（Hd2dSeaView）。对应原用例：test_sea_refresh_projects_new_owner_position_and_heading（规则部分）、
# test_invalid_map_confirm_can_cancel_then_reopen_and_select_by_pointer、
# test_map_wrap_disabled_option_keyboard_zero_and_right_mouse_cancel、
# test_sea_scene_scaled_stage_map_drag_and_release_returns_option（规则部分）、
# test_sea_owner_replacement_cancels_pending_answer、
# test_map_owner_replacement_discards_old_selected_value、
# test_preference_pause_preserves_map_cursor_and_cancel_after_resume、
# test_voyage_result_event_stops_blocked_path_but_preserves_fractional_step。
# 夹具同 test_hd2d_sea_idle_and_pick：旗舰在 (14, 12)，选框原点 (3, 2)；关掉无输入步，只收用例喂的输入。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


class Probe:
	extends RefCounted
	var seas: Array[SeaCommand] = []
	var choices: Array[Choice] = []

	func sea(view: Hd2dSeaView) -> void:
		seas.append(await view.request_input())

	func pick(view: Hd2dSeaView, spec: MapPickSpec) -> void:
		choices.append(await view.pick_on_map(spec))


func after_each() -> void:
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
	view.idle_steps = false
	view.controls.set_process_unhandled_input(false)
	return view


func _spec(value: int, cell: Vector2i, enabled: bool = true) -> MapPickSpec:
	var spec: MapPickSpec = MapPickSpec.new()
	spec.options = [MenuOption.make(value, TextRef.ui("map.cell", [cell.x, cell.y]), enabled)]
	return spec


func _event(kind: StringName, payload: Dictionary) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = kind
	event.data = payload
	return event


## 原 test_sea_refresh_projects_new_owner_position_and_heading 的规则部分：海上请求忽略非地图的 confirm，
## 接受 port_call；leave 时取消挂起请求。
func test_sea_request_ignores_confirm_accepts_port_call_and_leave_cancels() -> void:
	var view: Hd2dSeaView = _view()
	var probe: Probe = Probe.new()
	probe.sea(view)
	assert_true(view.controls.waiting)
	view.controls.submit(&"confirm", 0)
	assert_true(probe.seas.is_empty(), "海上不认非地图的 confirm")
	assert_true(view.controls.waiting)
	view.controls.submit(&"port_call", 0)
	assert_eq(probe.seas.size(), 1)
	if probe.seas.size() == 1:
		assert_eq(probe.seas[0].action, &"port_call")
		assert_false(probe.seas[0].cancelled)
	probe.sea(view)
	view.leave()
	assert_eq(probe.seas.size(), 2, "leave 交出挂起请求")
	if probe.seas.size() == 2:
		assert_true(probe.seas[1].cancelled)


## 原 test_invalid_map_confirm_can_cancel_then_reopen_and_select_by_pointer：光标在无选项的格上确认，仍在
## 选格等待；可取消；重开后用指针点选项格直接应答，不留寻路。
func test_invalid_map_confirm_can_cancel_then_reopen_and_select_by_pointer() -> void:
	var view: Hd2dSeaView = _view()
	var spec: MapPickSpec = _spec(77, Vector2i(5, 4))
	var probe: Probe = Probe.new()
	probe.pick(view, spec)
	assert_ne(view.origin + view._pick_cursor, Vector2i(5, 4), "光标起步不在选项格")
	view.controls.action_pressed(&"confirm")
	assert_true(probe.choices.is_empty())
	assert_true(view.controls.waiting, "空格无选项时仍可继续选择、取消")
	assert_true(view.controls.is_map_mode())
	view.controls.action_pressed(&"cancel")
	assert_eq(probe.choices.size(), 1)
	if probe.choices.size() == 1:
		assert_true(probe.choices[0].cancelled)
	assert_null(view._pick)
	assert_false(view.controls.is_map_mode())
	probe.pick(view, spec)
	view._target(view.cell_screen_position(Vector2i(5, 4)))
	assert_eq(probe.choices.size(), 2)
	if probe.choices.size() == 2:
		assert_eq(probe.choices[1].value, 77)
		assert_false(probe.choices[1].cancelled)
	assert_true(view.controls.path.is_empty())
	assert_null(view._pick)
	view.leave()


## 原 test_map_wrap_disabled_option_keyboard_zero_and_right_mouse_cancel：选格光标在 23 格选框里绕回、只走
## 四向；禁用选项点不中；键盘 0、鼠标右键取消；选格中 leave 取消。
func test_map_wrap_disabled_option_keyboard_zero_and_right_mouse_cancel() -> void:
	var view: Hd2dSeaView = _view()
	var spec: MapPickSpec = _spec(2, Vector2i(3, 2), false)
	var probe: Probe = Probe.new()
	probe.pick(view, spec)
	view._set_cursor(Vector2i.ZERO)
	var last: int = Hd2dSeaView.PICK_SPAN - 1
	view._map_direction(6)
	assert_eq(view._pick_cursor.x, last, "向西绕回选框东沿")
	view._map_direction(0)
	assert_eq(view._pick_cursor.y, last, "向北绕回选框南沿")
	view._map_direction(1)
	assert_eq(view._pick_cursor, Vector2i(last, last), "地图选框只用四向")
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.physical_keycode = KEY_0
	zero.pressed = true
	view.controls._unhandled_input(zero)
	assert_eq(probe.choices.size(), 1, "键盘 0 取消")
	if probe.choices.size() == 1:
		assert_true(probe.choices[0].cancelled)
	probe.pick(view, spec)
	assert_false(view.select_map_cell(view.origin), "禁用选项点不中")
	assert_eq(probe.choices.size(), 1)
	var right: InputEventMouseButton = InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	view.controls._unhandled_input(right)
	assert_eq(probe.choices.size(), 2, "鼠标右键取消")
	if probe.choices.size() == 2:
		assert_true(probe.choices[1].cancelled)
	probe.pick(view, spec)
	view.leave()
	assert_eq(probe.choices.size(), 3, "选格中 leave 取消")
	if probe.choices.size() == 3:
		assert_true(probe.choices[2].cancelled)


## 原 test_sea_scene_scaled_stage_map_drag_and_release_returns_option 的规则部分：触屏拖动只挪选格光标、
## 不应答，松手才按松手处的格应答。
func test_touch_drag_moves_pick_cursor_and_release_answers() -> void:
	var view: Hd2dSeaView = _view()
	var cell: Vector2i = Vector2i(5, 4)
	var probe: Probe = Probe.new()
	probe.pick(view, _spec(19, cell))
	var screen: Vector2 = view.cell_screen_position(cell)
	assert_eq(view.pick_cell(screen), cell)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.position = screen
	view._unhandled_input(drag)
	assert_eq(view._pick_cursor, cell - view.origin, "拖动挪光标")
	assert_true(probe.choices.is_empty(), "拖动不应答")
	var release: InputEventScreenTouch = InputEventScreenTouch.new()
	release.position = screen
	release.pressed = false
	view._unhandled_input(release)
	assert_eq(probe.choices.size(), 1, "松手应答")
	if probe.choices.size() == 1:
		assert_eq(probe.choices[0].value, 19)
	view.leave()


## 原 test_sea_owner_replacement_cancels_pending_answer：宿主替换后，挂起的海上应答一律取消。
func test_sea_owner_replacement_cancels_pending_answer() -> void:
	var view: Hd2dSeaView = _view()
	var probe: Probe = Probe.new()
	probe.sea(view)
	assert_true(view.session.reset_title())
	view.controls.submit(&"move", 2)
	assert_eq(probe.seas.size(), 1)
	if probe.seas.size() == 1:
		assert_true(probe.seas[0].cancelled)
	view.leave()


## 原 test_map_owner_replacement_discards_old_selected_value：选格中宿主替换，之后选中的旧值丢弃、按取消交。
func test_map_owner_replacement_discards_old_selected_value() -> void:
	var view: Hd2dSeaView = _view()
	var probe: Probe = Probe.new()
	probe.pick(view, _spec(17, Vector2i.ZERO))
	assert_true(view.session.reset_title())
	view.select_map_cell(Vector2i.ZERO)
	assert_eq(probe.choices.size(), 1)
	if probe.choices.size() == 1:
		assert_true(probe.choices[0].cancelled)
	view.leave()


## 原 test_preference_pause_preserves_map_cursor_and_cancel_after_resume：暂停中取消与选格都不交、光标不动；
## 恢复后仍在选格等待，光标保留，取消照常有效。
func test_preference_pause_preserves_map_cursor_and_cancel_after_resume() -> void:
	var view: Hd2dSeaView = _view()
	var probe: Probe = Probe.new()
	probe.pick(view, _spec(3, view.origin))
	view._set_cursor(Vector2i.ZERO)
	view._map_direction(2)
	assert_eq(view._pick_cursor, Vector2i(1, 0))
	view.set_input_paused(true)
	view.controls.action_pressed(&"cancel")
	assert_false(view.select_map_cell(view.origin))
	assert_true(probe.choices.is_empty(), "暂停中不交")
	assert_eq(view._pick_cursor, Vector2i(1, 0))
	view.set_input_paused(false)
	assert_true(view.controls.waiting)
	assert_true(view.controls.is_map_mode())
	assert_eq(view._pick_cursor, Vector2i(1, 0), "恢复后光标保留")
	view.controls.action_pressed(&"cancel")
	assert_eq(probe.choices.size(), 1)
	if probe.choices.size() == 1:
		assert_true(probe.choices[0].cancelled)
	view.leave()


## 原 test_voyage_result_event_stops_blocked_path_but_preserves_fractional_step：
## voyage.moved 里 moved 为真（格内分数前进、尚未换格）不清路径；moved 为假（core 判碰撞）立即停寻路。
func test_voyage_result_event_stops_blocked_path_but_preserves_fractional_step() -> void:
	var view: Hd2dSeaView = _view()
	view.controls.path.assign([Vector2i(1, 1), Vector2i(2, 1)])
	view.on_event(_event(&"voyage.moved", {"moved": true, "heading": 2}))
	assert_eq(view.controls.path.size(), 2, "移动成功时不清路径")
	view.on_event(_event(&"voyage.moved", {"moved": false, "heading": 2}))
	assert_true(view.controls.path.is_empty(), "核心返回碰撞失败立即停止输入辅助")
	view.leave()
