# 验收：无（RC-181，RCW-0103：海上“情报 → 航海图”太小，港口挤成黑点看不清）
# DEC-MODERNIZE：全图打开时按已探索范围加边距自动取景；滚轮、按钮、PgUp/PgDn（LB/RB）缩放，拖动平移，
# Tab（Start）回到自动取景；放大到取景档以上才写港名（用户 11-02 选 B），港名按离船由近到远摆、相撞换边、
# 放不下不写；光标移出画面时地图跟过去。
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


## 只测绘了地中海一带（测绘列 0..13、行 12..16，即世界 X 0..335、Y 288..407）。
func _mediterranean() -> SeaChartSpec:
	var spec: SeaChartSpec = SeaChartSpec.new()
	spec.id = SeaChartSpec.SELECT
	spec.title = TextRef.ui("common.back")
	spec.cell = Vector2i(10, 13)
	spec.fleet_position = Vector2i(260, 330)
	spec.charted.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	spec.charted.fill(false)
	for row: int in range(12, 17):
		for column: int in range(0, 14):
			spec.charted[row * SeaChartRules.STRIDE + column] = true
	for spot: Vector2i in [Vector2i(258, 318), Vector2i(288, 338), Vector2i(120, 358)]:
		spec.ports.append(spot)
		spec.port_names.append(TextRef.ui("common.back"))
		spec.port_custom.append("")
	spec.port_custom[2] = "我的港"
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


func test_opens_fitted_to_explored_area() -> void:
	var answer: Array[Choice] = []
	_open(_mediterranean(), answer)
	await wait_process_frames(2)
	assert_gt(view.camera.zoom, 2.5, "只探索了地中海：放大到它占满画面")
	var size: Vector2 = view._overlay.size
	for column: int in [0, 13]:
		for row: int in [12, 16]:
			var corner: Vector2 = view.world_point(Vector2(column, row) * SeaChartRules.CELL)
			assert_true(Rect2(Vector2.ZERO, size).has_point(corner), "探索范围的角在画面里 %s" % corner)
	var fleet: Vector2 = view.world_point(Vector2(260, 330))
	assert_true(Rect2(Vector2.ZERO, size).has_point(fleet), "船位在画面里")


func test_camera_fit_handles_wrap_and_empty() -> void:
	var camera: SeaChartCamera = SeaChartCamera.new()
	camera.fit([] as Array[Vector2i])
	assert_eq(camera.zoom, 1.0, "没有探索时看整个世界")
	# 显示列 88、89、0、1 跨过左右边：取景中心在回绕处（显示 UV 0），不是整个世界
	camera.fit([Vector2i(88, 20), Vector2i(1, 22)] as Array[Vector2i])
	assert_gt(camera.zoom, 4.0)
	var dx: float = fposmod(camera.center.x + 0.5, 1.0) - 0.5
	assert_almost_eq(dx, 0.0, 0.02, "跨回绕取景")


func test_zoom_keeps_point_under_pointer_and_pan_moves() -> void:
	var camera: SeaChartCamera = SeaChartCamera.new()
	var size: Vector2 = Vector2(1000, 500)
	var pointer: Vector2 = Vector2(700, 150)
	var before: Vector2 = camera.to_display(pointer, size)
	camera.zoom_at(SeaChartCamera.STEP, pointer, size)
	camera.zoom_at(SeaChartCamera.STEP, pointer, size)
	assert_almost_eq(camera.zoom, SeaChartCamera.STEP * SeaChartCamera.STEP, 1e-5)
	assert_almost_eq(camera.to_display(pointer, size).x, before.x, 1e-5, "指针下的地方不动")
	assert_almost_eq(camera.to_display(pointer, size).y, before.y, 1e-5)
	var center: Vector2 = camera.center
	camera.pan(Vector2(100, 0), size)
	assert_lt(camera.center.x, center.x, "向右拖，看到更西边")
	camera.zoom_at(0.001, pointer, size)
	assert_eq(camera.zoom, 1.0, "最小看整个世界")
	assert_almost_eq(camera.center.y, 0.5, 1e-6, "整个世界时上下不留空")
	camera.zoom_at(1000.0, pointer, size)
	assert_eq(camera.zoom, SeaChartCamera.MAX_ZOOM)


func test_keys_zoom_fit_and_cursor_drags_view() -> void:
	var answer: Array[Choice] = []
	_open(_mediterranean(), answer)
	await wait_process_frames(2)
	var fitted: float = view.camera.zoom
	_press(&"app_page_down")
	assert_almost_eq(view.camera.zoom, fitted * SeaChartCamera.STEP, 1e-4, "PgDn / RB 放大")
	_press(&"app_page_up")
	_press(&"app_page_up")
	assert_lt(view.camera.zoom, fitted, "PgUp / LB 缩小")
	_press(&"app_menu")
	assert_almost_eq(view.camera.zoom, fitted, 1e-4, "Tab / Start 回到自动取景")
	var size: Vector2 = view._overlay.size
	for step: int in 30:
		_press(&"app_right")
	var shown: Vector2 = view.world_point(Vector2(view.cursor) * SeaChartRules.CELL)
	assert_true(Rect2(Vector2.ZERO, size).has_point(shown), "光标走出画面时地图跟过去")
	assert_true(answer.is_empty())


func test_zoom_buttons_and_wheel() -> void:
	var answer: Array[Choice] = []
	_open(_mediterranean(), answer)
	await wait_process_frames(2)
	var fitted: float = view.camera.zoom
	await RealInput.press(self, view._zoom_buttons[0])
	assert_gt(view.camera.zoom, fitted, "＋ 放大")
	await RealInput.press(self, view._zoom_buttons[1])
	await RealInput.press(self, view._zoom_buttons[1])
	assert_lt(view.camera.zoom, fitted, "－ 缩小")
	await RealInput.press(self, view._zoom_buttons[2])
	assert_almost_eq(view.camera.zoom, fitted, 1e-4, "全览回到自动取景")
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = view._overlay.size * 0.3
	view._map_input(wheel)
	assert_gt(view.camera.zoom, fitted, "滚轮向上放大")
	assert_true(answer.is_empty(), "滚轮不选格")


func test_labels_avoid_each_other_and_fleet() -> void:
	var points: Array[Vector2] = [
		Vector2(100, 100), Vector2(104, 100), Vector2(300, 100), Vector2(990, 100)
	]
	var boxes: Array[Vector2] = [Vector2(60, 20), Vector2(60, 20), Vector2(60, 20), Vector2(60, 20)]
	var bounds: Rect2 = Rect2(0, 0, 1000, 500)
	var placed: Array[Rect2] = SeaChartView.place_labels(
		points, boxes, Vector2(100, 130), bounds, 8.0, 14.0
	)
	for index: int in placed.size():
		var rect: Rect2 = placed[index]
		if rect.size == Vector2.ZERO:
			continue
		assert_true(bounds.encloses(rect), "港名在地图区里")
		for other: int in range(index + 1, placed.size()):
			assert_false(rect.intersects(placed[other]), "港名 %d、%d 不重叠" % [index, other])
	assert_ne(placed[0].size, Vector2.ZERO, "离船最近的港先写")
	assert_ne(placed[1].size, Vector2.ZERO, "挨着的港换边写")
	assert_lt(placed[3].position.x, 990.0, "靠右边缘的港名写到左边")
	# 别的港口点也要避开：(100,100) 右边 20 像素有个港口点，港名改写到左边
	var dotted: Array[Rect2] = SeaChartView.place_labels(
		[Vector2(100, 100), Vector2(120, 100)] as Array[Vector2],
		[Vector2(60, 20), Vector2.ZERO] as Array[Vector2],
		Vector2(500, 400),
		bounds,
		8.0,
		14.0,
		6.0
	)
	assert_lt(dotted[0].end.x, 100.0, "右边有港口点，港名写到左边")
	var crowd: Array[Vector2] = []
	var crowd_boxes: Array[Vector2] = []
	for index: int in 12:
		crowd.append(Vector2(500 + index, 250))
		crowd_boxes.append(Vector2(80, 20))
	var dense: Array[Rect2] = SeaChartView.place_labels(
		crowd, crowd_boxes, Vector2(0, 0), bounds, 8.0, 14.0
	)
	var shown: Array[Rect2] = []
	for rect: Rect2 in dense:
		if rect.size != Vector2.ZERO:
			for other: Rect2 in shown:
				assert_false(rect.intersects(other), "挤在一处的港名也不重叠")
			shown.append(rect)
	assert_between(shown.size(), 1, 4, "十二个港挤在一处：只写四周放得下的几个，其余不写")


func test_custom_port_name_wins() -> void:
	var answer: Array[Choice] = []
	_open(_mediterranean(), answer)
	await wait_process_frames(2)
	assert_eq(view._port_name(2), "我的港", "玩家改过的港名")
	assert_eq(view._port_name(0), host.label(TextRef.ui("common.back")))


## 用户 2026-11-02 选 B：自动取景那一档只画港点与船位，放大一档以后才写港名；细图照常写。
func test_labels_only_after_zooming_in() -> void:
	var answer: Array[Choice] = []
	_open(_mediterranean(), answer)
	await wait_process_frames(2)
	assert_false(view.shows_labels(), "打开（自动取景）时不写港名")
	_press(&"app_page_down")
	assert_true(view.shows_labels(), "放大一档后写港名")
	_press(&"app_page_up")
	_press(&"app_page_up")
	assert_false(view.shows_labels(), "缩小到取景档以下不写")
	await RealInput.press(self, view._zoom_buttons[0])
	await RealInput.press(self, view._zoom_buttons[0])
	assert_true(view.shows_labels())
	await RealInput.press(self, view._zoom_buttons[2])
	assert_false(view.shows_labels(), "全览回到取景档又不写")
	var detail: SeaChartSpec = _mediterranean()
	detail.id = SeaChartSpec.DETAIL
	detail.detail = true
	detail.quadrants.assign([true, true, true, true])
	host.submit(Choice.answer(SeaChartRules.cell_value(Vector2i(10, 13))))
	await wait_process_frames(1)
	var again: Array[Choice] = []
	_open(detail, again)
	await wait_process_frames(2)
	assert_true(view.shows_labels(), "细图写港名")
