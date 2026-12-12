# 验收：无（RC-121：情报 → 航海图点了没反应；原版 MENU26 第 7 项，docs/research/sea-chart-window.md）
# 航海图窗口接管 SeaChartSpec：方向键移 2×2 光标（左右回绕、上下 0..43 回绕），确认回答所选单元，
# 鼠标单击选格、拖动平移（RC-181），右键 / 返回 / 取消键退出；细图任意键回全图。经典与 HD 皮肤都接管。
extends HdReleaseTest

var host: GameUi
var view: SeaChartView
var original_size: Vector2i
var art: ArtResolver


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = host.sea_chart


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	HdMenuLayout.art = art
	await get_tree().process_frame
	await super.after_each()


func _spec(cell: Vector2i, detail: bool = false) -> SeaChartSpec:
	var spec: SeaChartSpec = SeaChartSpec.new()
	spec.id = SeaChartSpec.DETAIL if detail else SeaChartSpec.SELECT
	spec.title = TextRef.ui("common.back")
	spec.cell = cell
	spec.detail = detail
	spec.fleet_position = Vector2i(cell * SeaChartRules.CELL)
	spec.charted.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	spec.charted.fill(true)
	if detail:
		spec.quadrants.assign([true, false, true, true])
	spec.ports.append(spec.fleet_position + Vector2i(10, 10))
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(2160 * 1080)
	spec.map = WorldMapDef.new(2160, 1080, tiles)
	return spec


func _open(spec: SeaChartSpec, sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(spec)
		sink.append(choice)
	task.call()


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host._unhandled_input(event)


func test_takes_over_and_keys_move_cursor_with_wrap() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(89, 0)), answer)
	await wait_process_frames(2)
	assert_true(view.visible, "航海图窗口接管")
	assert_false(host._panel.visible)
	assert_eq(view.cursor, Vector2i(89, 0))
	_press(&"app_right")
	assert_eq(view.cursor, Vector2i(0, 0), "右缘 89 → 0")
	_press(&"app_up")
	assert_eq(view.cursor, Vector2i(0, SeaChartRules.LAST_ROW), "0 行往上到 43 行")
	_press(&"app_down")
	assert_eq(view.cursor, Vector2i(0, 0), "43 行往下回 0 行")
	_press(&"app_left")
	_press(&"app_confirm")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_false(answer[0].cancelled)
	assert_eq(answer[0].value, SeaChartRules.cell_value(Vector2i(89, 0)))


func test_cancel_key_and_back_button_exit() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	_press(&"app_cancel")
	await wait_process_frames(1)
	assert_true(answer[0].cancelled, "取消键退出")
	var again: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), again)
	await wait_process_frames(2)
	await RealInput.press(self, view._back)
	await wait_process_frames(1)
	assert_true(again[0].cancelled, "返回按钮退出")


## RC-181（DEC-MODERNIZE）：左键单击选格（按下、松开在同一处）；拖动改为平移地图，不选格。
func test_mouse_click_selects_and_drag_pans() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	var size: Vector2 = view._overlay.size
	assert_gt(size.x, 0.0)
	var unit: Vector2 = Vector2(size.x / 90.0, size.y / 45.0)
	var center: Vector2 = view.camera.center
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(20, 20) * unit
	view._map_input(press)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = press.position + unit * 3.0
	motion.relative = unit * 3.0
	view._map_input(motion)
	var release: InputEventMouseButton = press.duplicate()
	release.pressed = false
	release.position = motion.position
	view._map_input(release)
	await wait_process_frames(1)
	assert_true(answer.is_empty(), "拖动不选格")
	assert_ne(view.camera.center, center, "拖动平移了地图")
	view.camera.zoom = 1.0
	view.camera.center = Vector2(0.5, 0.5)
	# 指针落在显示列 41、行 21 的格线交点：2×2 以指针为中心，左上是显示列 40、行 20（测绘列 10）。
	press.position = Vector2(41, 21) * unit
	view._map_input(press)
	release.position = press.position
	view._map_input(release)
	await wait_process_frames(1)
	assert_eq(view.cursor, Vector2i(10, 20), "单击光标跳到指针处")
	assert_eq(answer[0].value, SeaChartRules.cell_value(Vector2i(10, 20)), "单击选中")


func test_mouse_release_outside_rows_is_ignored_and_right_click_exits() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	var size: Vector2 = view._overlay.size
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(size.x * 0.5, size.y - 1.0)
	view._map_input(press)
	var release: InputEventMouseButton = press.duplicate()
	release.pressed = false
	view._map_input(release)
	await wait_process_frames(1)
	assert_true(answer.is_empty(), "松开在第 44 行，这次点击作废")
	var right: InputEventMouseButton = InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	view._map_input(right)
	await wait_process_frames(1)
	assert_true(answer[0].cancelled, "右键退出")


func test_detail_any_key_or_click_returns() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10), true), answer)
	await wait_process_frames(2)
	assert_true(view.is_detail())
	var region: Vector4 = view.region()
	assert_almost_eq(region.x, 10.0 / 90.0, 1e-6)
	assert_almost_eq(region.z, 2.0 / 90.0, 1e-6, "细图是 2×2 测绘格")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_Q
	key.pressed = true
	host._unhandled_input(key)
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_false(answer[0].cancelled)
	var again: Array[Choice] = []
	_open(_spec(Vector2i(10, 10), true), again)
	await wait_process_frames(2)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	view._map_input(click)
	await wait_process_frames(1)
	assert_eq(again.size(), 1, "点击回全图")


func test_world_point_applies_display_shift() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	var size: Vector2 = view._overlay.size
	assert_almost_eq(view.world_point(Vector2(1440, 0)).x, 0.0, 1e-3, "世界 X 1440（美洲）在最左")
	assert_almost_eq(view.world_point(Vector2(0, 540)).x, size.x / 3.0, 1e-3)
	assert_almost_eq(view.world_point(Vector2(0, 540)).y, size.y * 0.5, 1e-3)
	assert_eq(SeaChartView.display_column(60), 0)


# RC-420：按下“返回”与松开之间来了界面倍率通知（倍率也变了），这次点击照样交回取消。
func test_rc420_back_click_survives_scale_announce() -> void:
	var answer: Array[Choice] = []
	_open(_spec(Vector2i(10, 10)), answer)
	await wait_process_frames(2)
	await ScaleClick.press_through_announce(self, view._back, 125)
	await wait_process_frames(1)
	assert_eq(answer.size(), 1, "按着时来的倍率通知不吞点击")
	if not answer.is_empty():
		assert_true(answer[0].cancelled)
