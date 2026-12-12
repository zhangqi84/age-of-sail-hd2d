# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# C1 第二步：删忠实 2D 视图前，把 tests/game/test_classic_movement.gd 在经典城市视图上验过的交互规则补到
# HD 城市视图（Hd2dCityView）。对应原用例：
# test_city_request_ignores_unimplemented_actions_and_rejects_replaced_owner、
# test_leave_wakes_request_blocked_on_animation、test_dialog_and_nonmovement_events_clear_assistance、
# test_preference_pause_blocks_city_input_then_restores_same_wait；
# 以及 tests/game/test_m5b_preferences.gd::test_zero_animation_speed_has_zero_step_duration（原用经典城市）。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")

var _continuous_before: bool = Hd2dCityView.continuous_default


class Probe:
	extends RefCounted
	var cities: Array[CityCommand] = []

	func city(view: Hd2dCityView) -> void:
		cities.append(await view.request_input())


func before_each() -> void:
	_continuous_before = Hd2dCityView.continuous_default


func after_each() -> void:
	Hd2dCityView.continuous_default = _continuous_before
	await get_tree().process_frame


func _session() -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	return session


## 空地图城市；只走用例手动驱动的输入：关掉空闲帧、每帧推进与真实输入事件（同 test_hd2d_city_rc132_held_key）。
func _city(session: GameSession, speed: float = 1000.0) -> Hd2dCityView:
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.map_id = 0
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), speed)
	view.enter(0, walk)
	view.idle_frames = false
	view.set_process(false)
	view.controls.set_process_input(false)
	view.controls.set_process_unhandled_input(false)
	view.controls.release_held()
	return view


func _sea(session: GameSession) -> Hd2dSeaView:
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.enter(session.ctx.state)
	view.idle_steps = false
	return view


func _event(kind: StringName, payload: Dictionary) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = kind
	event.data = payload
	return event


## 原 test_city_request_ignores_unimplemented_actions_and_rejects_replaced_owner：城市等输入时不认的动作
## （menu）被忽略、继续等；宿主（session.ctx）替换后，挂起的应答一律取消。
func test_city_request_ignores_unimplemented_actions_and_rejects_replaced_owner() -> void:
	var session: GameSession = _session()
	var view: Hd2dCityView = _city(session)
	var probe: Probe = Probe.new()
	probe.city(view)
	assert_true(view.controls.waiting)
	view.controls.submit(&"menu", 0)
	assert_true(probe.cities.is_empty(), "城市不认 menu，继续等")
	assert_true(view.controls.waiting)
	view.controls.submit(&"move", 1)
	assert_eq(probe.cities.size(), 1)
	if probe.cities.size() == 1:
		assert_eq(probe.cities[0].action, &"move")
		assert_false(probe.cities[0].cancelled)
	probe.city(view)
	assert_true(session.reset_title())
	view.controls.submit(&"move", 2)
	assert_eq(probe.cities.size(), 2)
	if probe.cities.size() == 2:
		assert_true(probe.cities[1].cancelled, "宿主替换后挂起应答取消")
	view.leave()


## 原 test_leave_wakes_request_blocked_on_animation：逐格补间进行中 request_input 等动画；leave 唤醒并取消，
## 且不再留在等输入。test_shutdown 只覆盖了挂起保护，这里补“leave 唤醒、应答为取消、等待门关闭”。
func test_leave_wakes_request_blocked_on_animation() -> void:
	Hd2dCityView.continuous_default = false
	var session: GameSession = _session()
	var view: Hd2dCityView = _city(session, 1.0)
	assert_false(view.continuous_walk)
	assert_gt(view.step_duration(), 0.0)
	view.play_step(Vector2i(10, 10), Vector2i(11, 10), 1)
	var probe: Probe = Probe.new()
	probe.city(view)
	assert_true(probe.cities.is_empty(), "补间未完时请求挂在动画上")
	assert_false(view.controls.waiting)
	view.leave()
	assert_eq(probe.cities.size(), 1, "leave 唤醒挂在动画上的请求")
	if probe.cities.size() == 1:
		assert_true(probe.cities[0].cancelled)
	assert_false(view.controls.waiting)
	assert_false(view.controls.is_waiting())


## 原 test_dialog_and_nonmovement_events_clear_assistance：人物提示、剧情对话（GameInteraction._stop_travel）、
## 进门（city.door）、发现港口（world.port_discovered）都停止自动寻路／点选路径。
func test_dialog_and_nonmovement_events_clear_assistance() -> void:
	var session: GameSession = _session()
	var city: Hd2dCityView = _city(session)
	var sea: Hd2dSeaView = _sea(session)
	var route: PackedVector2Array = PackedVector2Array([Vector2(11.5, 10.5), Vector2(12.5, 10.5)])
	city.controls.path.assign([Vector2i(11, 10)])
	city.walker.follower.set_points(route)
	sea.controls.path.assign([Vector2i(1, 1)])
	var interaction: GameInteraction = GameInteraction.new(null, null)
	interaction.city_view = city
	interaction.sea_view = sea
	# 人物提示、剧情对话调用 show_text 前共用这个停止边界。
	interaction._stop_travel()
	assert_true(city.controls.path.is_empty())
	assert_false(city.walker.follower.active(), "连续移动的点选路点也清掉")
	assert_true(sea.controls.path.is_empty())
	city.controls.path.assign([Vector2i(11, 10)])
	city.walker.follower.set_points(route)
	city.on_event(_event(&"city.door", {"building_id": 0}))
	assert_true(city.controls.path.is_empty(), "进门停寻路")
	assert_false(city.walker.follower.active())
	sea.controls.path.assign([Vector2i(1, 1)])
	sea.on_event(_event(&"world.port_discovered", {"id": 26}))
	assert_true(sea.controls.path.is_empty(), "发现港口停寻路")
	sea.leave()
	city.leave()


## 原 test_preference_pause_blocks_city_input_then_restores_same_wait：偏好暂停挡住提交与按键，恢复后仍是
## 同一个等待、不自动发步；暂停中 leave 取消挂起的请求。
func test_preference_pause_blocks_city_input_then_restores_same_wait() -> void:
	var session: GameSession = _session()
	var view: Hd2dCityView = _city(session)
	var probe: Probe = Probe.new()
	probe.city(view)
	view.set_input_paused(true)
	assert_false(view.controls.waiting)
	view.controls.submit(&"move", 1)
	var right: InputEventKey = InputEventKey.new()
	right.keycode = KEY_RIGHT
	right.physical_keycode = KEY_RIGHT
	right.pressed = true
	view.controls._unhandled_input(right)
	assert_true(probe.cities.is_empty(), "暂停中提交与按键都不交")
	assert_eq(view.controls.held, -1)
	assert_eq(view.controls.move_vector(), Vector2.ZERO)
	view.set_input_paused(false)
	assert_true(view.controls.waiting, "恢复后回到同一个等待")
	assert_true(probe.cities.is_empty(), "恢复面板不自动发步")
	view.controls.submit(&"move", 2)
	assert_eq(probe.cities.size(), 1)
	if probe.cities.size() == 1:
		assert_eq(probe.cities[0].value, 2)
	probe.city(view)
	view.set_input_paused(true)
	view.leave()
	assert_eq(probe.cities.size(), 2, "暂停中 leave 也交出挂起的请求")
	if probe.cities.size() == 2:
		assert_true(probe.cities[1].cancelled)
	assert_false(view.controls.is_waiting())


## 原 test_m5b_preferences::test_zero_animation_speed_has_zero_step_duration：动画速度 0 时一步补间时长为 0。
func test_zero_animation_speed_has_zero_step_duration() -> void:
	var session: GameSession = _session()
	var view: Hd2dCityView = _city(session, 0.0)
	assert_eq(view.step_duration(), 0.0)
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1.0)
	assert_gt(view.step_duration(), 0.0)
	view.leave()
