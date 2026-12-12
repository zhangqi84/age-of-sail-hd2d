# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# C1 第二步：删除忠实 2D 城市视图前，把 test_m5c_story_touch.gd（#207 复查 M5-B 剧情 step110 触点错位）补到
# HD 城市视图：用真实 Hd2dCityView（port.tscn）+ TravelInput + GameTextBox 搭“城市输入→剧情文字”，
# 城市回答移动后在同一调用栈立即显示文字（与剧情触发相同），再注入原生 ScreenTouch（保留引擎鼠标合成）。
# 检查一次触点只产生一个效果、刚出现的文字不被同一次触点推进、推进文字的触点不让城市移动。
# 对应原用例：
# - test_direction_button_press_opens_story_and_release_does_not_advance_it
#   → test_hd_direction_hold_opens_story_and_release_does_not_advance_it
# - test_same_frame_direction_tap_is_one_effect
#   → test_hd_same_frame_direction_tap_is_at_most_one_effect
# - test_map_tap_release_opens_story_and_touch_release_does_not_advance_it
#   → test_hd_map_tap_opens_story_and_touch_release_does_not_advance_it
# HD 城市按游戏缺省开连续移动（DEC-MOVE-CONTINUOUS，RC-095）：按住方向键当帧起步、越过格界才交一步，
# 松手当帧停（可停在格中）。所以方向键要按住到交出一步再松手；同帧按下松开不位移。
# GUT 界面可能截获触点，被测 CanvasLayer 临时抬到 100。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")

var original_size: Vector2i
var view: Hd2dCityView
var box: GameTextBox
var moves: Array[int] = []
var shown: int = 0
var finished: int = 0
var closing: bool = false
var _touch_panel_shown: bool = false
var _continuous_default: bool = true


## 桌面版默认隐藏屏幕按键面板（travel_input.gd）；本文件测触屏按键，整份测试期间显式打开。
func before_all() -> void:
	_touch_panel_shown = TravelInput.show_touch_panel
	TravelInput.show_touch_panel = true
	_continuous_default = Hd2dCityView.continuous_default


func after_all() -> void:
	TravelInput.show_touch_panel = _touch_panel_shown
	Hd2dCityView.continuous_default = _continuous_default


func before_each() -> void:
	GameInputActions.register()
	# 按游戏缺省（连续移动）测；别的用例可能把静态缺省改掉。
	Hd2dCityView.continuous_default = true
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	moves.clear()
	shown = 0
	finished = 0
	closing = false
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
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
	view = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-c1hd-story-touch"), 1.0)
	# 只看触点效果：停下等输入时不交空闲帧。
	view.idle_frames = false
	view.enter(0, walk)
	view.controls._buttons.layer = 100
	box = GameTextBox.new()
	box.speed = 0
	box.layer = 100
	add_child_autofree(box)
	for frame: int in 3:
		await get_tree().process_frame


func after_each() -> void:
	closing = true
	view.leave()
	box.release_for_quit()
	await get_tree().process_frame
	get_window().size = original_size


## 驱动：城市每回答一次移动，就在同一调用栈显示一条文字（剧情触发），文字结束后再等城市输入。
func drive() -> void:
	while not closing:
		var command: CityCommand = await view.request_input()
		if closing or command.cancelled:
			return
		if command.action != &"move":
			continue
		moves.append(command.value)
		var text: FormattedText = FormattedText.new()
		text.text = "synthetic story line %d" % moves.size()
		shown += 1
		# 与 GameInteraction.show_text 相同：显示人物/剧情文字前先停止触屏自动寻路。
		view.stop_path()
		await box.present(text)
		finished += 1


func touch(point: Vector2, pressed: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = 0
	event.position = point
	event.pressed = pressed
	Input.parse_input_event(event)


func settle() -> void:
	for frame: int in 3:
		await get_tree().process_frame


func tap(point: Vector2, same_frame: bool = false) -> void:
	touch(point, true)
	if not same_frame:
		await get_tree().process_frame
	touch(point, false)
	await settle()


## 实时条件加超时：连续移动按真实帧时间推进主角。
func wait_condition(condition: Callable, timeout_seconds: float = 3.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return condition.call()


func next_button() -> Button:
	return box._panel.find_children("*", "Button", true, false)[0] as Button


func direction_button() -> Button:
	# 城市四向：0 上、1 右、2 下、3 左。
	return view.controls.find_child("direction_1", true, false) as Button


func assert_one_effect(label: String) -> void:
	assert_eq(moves.size(), 1, "%s：一次触点只移动一步" % label)
	assert_eq(shown, 1, "%s：只出现一条文字" % label)
	assert_eq(finished, 0, "%s：同一次触点不得推进刚出现的文字" % label)
	assert_true(box.active, "%s：文字仍在等待确认" % label)


func confirm_text_then_city_waits(label: String) -> void:
	box.tick(0.0)
	await tap(next_button().get_global_rect().get_center())
	assert_eq(finished, 1, "%s：下一次触点只推进一条" % label)
	# 连续移动时推进文字的触点若被当成点地，主角会在之后几帧里走过格界；多等一会再看。
	for frame: int in 30:
		await get_tree().process_frame
	assert_eq(moves.size(), 1, "%s：推进文字的触点不得同时让城市移动" % label)
	assert_true(view.controls.waiting, "%s：文字结束后回到城市输入" % label)


func test_hd_direction_hold_opens_story_and_release_does_not_advance_it() -> void:
	drive()
	await get_tree().process_frame
	var point: Vector2 = direction_button().get_global_rect().get_center()
	touch(point, true)
	# 按住方向键：越过格界交出一步，剧情文字随即出现。
	assert_true(await wait_condition(func() -> bool: return shown == 1), "按住方向键交出一步")
	touch(point, false)
	await settle()
	assert_one_effect("方向键")
	await confirm_text_then_city_waits("方向键")


func test_hd_same_frame_direction_tap_is_at_most_one_effect() -> void:
	drive()
	await get_tree().process_frame
	await tap(direction_button().get_global_rect().get_center(), true)
	for frame: int in 30:
		await get_tree().process_frame
	# 连续移动：同帧按下松开不位移，不出文字；按键也不留在“按住”状态。
	assert_true(moves.size() <= 1, "同帧方向键：不多于一步")
	assert_eq(finished, 0, "同帧方向键：不推进文字")
	assert_eq(view.controls.move_vector(), Vector2.ZERO, "同帧方向键：松开后不留按住的方向")
	if moves.is_empty():
		# 之后再按住照常只走一步、只出一条文字。
		var point: Vector2 = direction_button().get_global_rect().get_center()
		touch(point, true)
		assert_true(await wait_condition(func() -> bool: return shown == 1))
		touch(point, false)
		await settle()
	assert_one_effect("同帧方向键")
	await confirm_text_then_city_waits("同帧方向键")


func test_hd_map_tap_opens_story_and_touch_release_does_not_advance_it() -> void:
	drive()
	await get_tree().process_frame
	# 点主角右侧第三格：合成鼠标松开选目的地，主角朝它起步；越过第一条格界交一步并出文字。
	var target: Vector2i = view.walk.position() + Vector2i(3, 0)
	var point: Vector2 = view.cell_screen_position(target)
	assert_eq(view.pick_cell(point), target)
	await tap(point)
	assert_true(await wait_condition(func() -> bool: return shown == 1), "点地后交出第一步")
	await settle()
	assert_one_effect("地图点选")
	await confirm_text_then_city_waits("地图点选")
