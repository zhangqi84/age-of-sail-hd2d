# 需求：REQ-M13-INPUT   验收：无（用户 2026-11-24：设置“默认跑步”、键位页与帮助页说明、右键从界面一路到跑）
# 界面与视图的联合用例：真实右键事件经视口，命令列收起时到视图并跑，展开时只收起命令列、不跑。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")

var _text: TextService
var _size: Vector2i
var _was_default_run: bool = true


func before_each() -> void:
	_size = get_tree().root.size
	_was_default_run = TravelInput.default_run
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	GameInputActions.ensure()
	GameInputBindings.reset()
	TravelInput.default_run = false
	Hd2dCityView.continuous_default = true
	_text = TextService.load_from("res://content/text")


func after_each() -> void:
	TravelInput.default_run = _was_default_run
	Hd2dCityView.continuous_default = false
	GameInputBindings.reset()
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)


func _right(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		get_viewport().push_input(event)


func _city() -> Hd2dCityView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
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
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1.0)
	view.enter(0, walk)
	var wait: Callable = func() -> void: await view.request_input()
	wait.call()
	return view


func test_right_click_from_screen_runs_only_when_menu_closed() -> void:
	var view: Hd2dCityView = _city()
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	hud.city_menu.busy = func() -> bool: return false
	hud.set_phase(GameFlow.Phase.PORT)
	await wait_process_frames(3)
	var goal: Vector2i = view.walk.position() + Vector2i(5, 0)
	var at: Vector2 = view.cell_screen_position(goal)
	hud.set_menu_open(true)
	_right(at)
	assert_false(hud.city_menu.open, "展开时右键只收起")
	assert_false(view.walker.follower.active(), "收起那一下不跑")
	_right(at)
	assert_false(hud.city_menu.open, "收起后右键不再唤出")
	assert_true(view.walker.follower.active(), "右键到视图，跑到目的地")
	for frame: int in 4:
		view._walk_frame(1.0 / 60.0)
	assert_almost_eq(view.walker.body.velocity.length(), Hd2dCityWalker.RUN_SPEED, 0.01, "是跑不是走")
	view.leave()


func test_settings_row_toggles_default_run() -> void:
	var panel: PreferencesPanel = PreferencesPanel.new()
	add_child_autofree(panel)
	panel.open(AppSettings.defaults(), _text)
	var row: Button = panel.find_child("CityDefaultRun", true, false) as Button
	assert_not_null(row)
	if row == null:
		return
	var on_page: int = row.get_meta(&"page")
	assert_eq(on_page, 3, "在操作页")
	assert_eq(row.text, _text.plain(TextRef.ui("preferences.city_default_run", ["开"])))
	panel._show_page(3)
	await wait_process_frames(2)
	row.grab_focus()
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_RIGHT
		key.physical_keycode = KEY_RIGHT
		key.pressed = pressed
		get_viewport().push_input(key)
	var on: bool = panel.values["city_default_run"]
	assert_false(on, "右键方向调成关")


func test_coordinator_assigns_default_run_at_start_and_on_change() -> void:
	var main: GameMain = GameMain.new()
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(main)
	await wait_process_frames(2)
	assert_true(TravelInput.default_run, "v12 起新开偏好默认跑步开启")
	var next: Dictionary = main.presentation.preferences.duplicate(true)
	next["city_default_run"] = false
	main.presentation._save_preferences(next)
	assert_false(TravelInput.default_run, "改设置当场生效")


func test_guide_and_help_follow_default_run_and_rebound_key() -> void:
	var rows: Array = CityGuide.card(&"mouse").sections[0]["rows"]
	var line: TextRef = rows[2]
	assert_eq(_text.plain(line), "方向键：走，按住 Shift 跑")
	TravelInput.default_run = true
	rows = CityGuide.card(&"mouse").sections[0]["rows"]
	line = rows[2]
	assert_eq(_text.plain(line), "方向键：跑，按住 Shift 走")
	rows = CityGuide.card(&"controller").sections[0]["rows"]
	line = rows[1]
	assert_eq(_text.plain(line), "十字键：跑，按住 RT 走")
	TravelInput.default_run = false
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_R
	key.physical_keycode = KEY_R
	key.pressed = true
	var result: Dictionary = GameInputBindings.rebind({}, &"app_run", "keyboard", key)
	var keymaps: Dictionary = result.keymaps
	GameInputBindings.apply(keymaps)
	rows = CityGuide.card(&"mouse").sections[0]["rows"]
	line = rows[2]
	assert_eq(_text.plain(line), "方向键：走，按住 R 跑", "按当前键位取名")


func test_binding_page_lists_run_with_walking() -> void:
	var travel: Array = HdBindingPage.GROUPS[1][1]
	assert_has(travel, &"app_run", "与移动同组")
	assert_eq(_text.plain(TextRef.ui("bindings.app_run")), "走／跑切换（按住）")
	var caps: Array[PackedStringArray] = GameInputBindings.binding_caps(
		&"app_run", "keyboard", _text
	)
	assert_eq(caps[0][1], "Shift", "键帽写 Shift，不是乱码")


## 手柄走／跑切换由视图直接读 RT：格里固定写 RT，按它不进采集，改绑也被拒绝。
func test_binding_page_gamepad_run_is_fixed_to_rt() -> void:
	var page: HdBindingPage = HdBindingPage.new()
	add_child_autofree(page)
	page.open({}, _text, Rect2(0, 0, 1920, 1080))
	await wait_process_frames(2)
	var pad: HdKeyCell = page.cell(&"app_run", "gamepad")
	assert_eq(pad.cap_labels(), PackedStringArray(["RT"]))
	pad.grab_focus()
	_accept()
	assert_false(pad.waiting, "不进入等待按键")
	var button: InputEventJoypadButton = InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_LEFT_STICK
	button.pressed = true
	var result: Dictionary = GameInputBindings.rebind({}, &"app_run", "gamepad", button)
	var error: String = result["error"]
	assert_eq(error, "reserved")
	var run_key: HdKeyCell = page.cell(&"app_run", "keyboard")
	run_key.grab_focus()
	_accept()
	assert_true(run_key.waiting, "键盘列照常可改")


func _accept() -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEY_ENTER
		event.physical_keycode = KEY_ENTER
		event.pressed = down
		get_viewport().push_input(event)
