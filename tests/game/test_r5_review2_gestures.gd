# 验收：ACC-M13-INPUT、ACC-X-DEVICE
# PR297第二轮：取消、横向拖动与模态切换不得提交设施业务选择。
extends HdReleaseTest

var original_size: Vector2i


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame
	await super.after_each()


func test_cancelled_touch_does_not_answer_facility_choice() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	var point: Vector2 = host._buttons[0].get_global_rect().get_center()
	_touch(host, point, true)
	_touch(host, point, false, true)
	assert_true(answers.is_empty(), "系统取消触摸不能等同正常松手")
	assert_true(host.active)


func test_horizontal_drag_does_not_answer_facility_choice() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	var point: Vector2 = host._buttons[0].get_global_rect().get_center()
	_touch(host, point, true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = point + Vector2(40, 0)
	drag.relative = Vector2(40, 0)
	host._input(drag)
	_touch(host, drag.position, false)
	assert_true(answers.is_empty(), "水平滑动也应取消点击，滚动距离仍只取纵向")
	assert_true(host.active)


func test_mouse_release_during_modal_does_not_leave_drag_after_close() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	var point: Vector2 = host._buttons[0].get_global_rect().get_center()
	_mouse(host, point, true)
	coordinator._open_preferences()
	assert_false(host.active)
	_mouse(host, point, false)
	coordinator.preferences_panel.hide()
	coordinator._close_preferences()
	var before: int = host._scroll.scroll_vertical
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point - Vector2(0, 136)
	motion.relative = Vector2(0, -136)
	motion.button_mask = 0
	host._input(motion)
	assert_eq(host._scroll.scroll_vertical, before, "模态期间已松手，无按键移动不能拖动背景")
	assert_true(answers.is_empty())


func test_modal_rivet_callback_does_not_page_background_menu() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var down: Button = host._root.find_child("FacilityScrollDown", true, false) as Button
	assert_not_null(down)
	if down == null:
		return
	assert_false(down.disabled, "夹具必须具备下一页")
	coordinator._open_preferences()
	assert_false(host.active)
	var before: int = host._scroll.scroll_vertical
	# 原生按钮可能位于模态面板外；直接执行其真实连接，不依赖遮挡矩形。
	down.pressed.emit()  # lint: allow-emit-pressed 测模态挡住时连接本身不翻页
	await wait_process_frames(2)
	assert_eq(host._scroll.scroll_vertical, before, "模态已暂停设施输入，铆扣也不能翻背景页")


func test_tap_answers_original_value_once_on_release() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	var point: Vector2 = host._buttons[0].get_global_rect().get_center()
	_touch(host, point, true)
	assert_true(answers.is_empty(), "按下不能提前提交")
	_touch(host, point, false)
	_touch(host, point, false)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, 100, "保持MenuOption原始选择值")
		assert_false(answers[0].cancelled)


func test_vertical_drag_scrolls_two_rows_without_answer_and_keeps_back() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	var point: Vector2 = host._buttons[2].get_global_rect().get_center()
	var before: int = host._scroll.scroll_vertical
	var back_rect: Rect2 = host._facility_back.get_global_rect()
	_touch(host, point, true)
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = point - Vector2(0, 136)
	drag.relative = Vector2(0, -136)
	host._input(drag)
	_touch(host, drag.position, false)
	await wait_process_frames(2)
	# C1 第二步：HD 拖动后按整行对齐，滚动量随 HD 行距取整，不再正好等于手指位移。
	assert_gt(host._scroll.scroll_vertical, before, "竖拖滚动内容")
	assert_true(answers.is_empty())
	assert_true(host.active)
	assert_eq(host._facility_back.get_global_rect(), back_rect)
	assert_true(host._panel.get_global_rect().encloses(host._facility_back.get_global_rect()))
	assert_gt(host._facility_back.modulate.a, 0.0)


func test_rivet_pages_without_answering_business_choice() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	var down: Button = host._root.find_child("FacilityScrollDown", true, false) as Button
	assert_not_null(down)
	if down == null:
		return
	assert_false(down.disabled)
	await RealInput.press(self, down)
	await wait_process_frames(2)
	assert_gt(host._scroll.scroll_vertical, 0)
	assert_true(answers.is_empty())
	assert_true(host.active)


func test_release_on_adjacent_row_does_not_choose_another_command() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	_touch(host, host._buttons[0].get_global_rect().get_center(), true)
	# 即使平台没有中间drag事件，松手落在另一行也不能提交另一命令。
	_touch(host, host._buttons[1].get_global_rect().get_center(), false)
	assert_true(answers.is_empty())
	assert_true(host.active)


func test_second_pointer_does_not_replace_first_pointer_choice() -> void:
	var coordinator: GameUiCoordinator = _build()
	var host: GameUi = coordinator.ui
	await wait_process_frames(5)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	var first: Vector2 = host._buttons[0].get_global_rect().get_center()
	var second: Vector2 = host._buttons[1].get_global_rect().get_center()
	_touch(host, first, true)
	_touch(host, second, true, false, 1)
	_touch(host, second, false, false, 1)
	assert_true(answers.is_empty(), "第二指不能抢占第一指或提交")
	_touch(host, first, false)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_eq(answers[0].value, 100)


func _touch(
	host: GameUi, point: Vector2, pressed: bool, cancelled: bool = false, pointer: int = 0
) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = pointer
	event.position = point
	event.pressed = pressed
	event.canceled = cancelled
	host._input(event)


func _mouse(host: GameUi, point: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = pressed
	host._input(event)


func _build() -> GameUiCoordinator:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	coordinator.configure(host, box, store, store.load_settings(), directory, ArtResolver.new())
	host.facility_view.open_facility(ArtResolver.new(), &"market", 0, "港口", "交易所", "", 1)
	var spec: MenuSpec = MenuSpec.make(&"facility.market")
	# C1 第二步：HD 行距比像素皮肤小，16 行才保证有下一页。
	for index: int in 16:
		spec.options.append(MenuOption.make(100 + index, TextRef.ui("common.confirm")))
	host.choose(spec)
	return coordinator
