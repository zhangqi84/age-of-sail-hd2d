# 需求：多尺寸自适应、只用鼠标能玩通（用户 10-26）；单挑新手引导结束页（新手引导分镜-甲板读招.md）   验收：无（RC-304 回归）
# 出处：RCW-0176（RC9 实机 P1）默认窗口 1280×686、界面 100% 下，“教学完成”页按内容撑高，
# “开始单挑”“再练一次”两个按钮被挤出窗口下缘，鼠标结不了课。
# 这里按几种桌面窗口尺寸直接摆出结束页，按可见矩形核两个按钮与速查滚动区都整个在窗口里，并用真实鼠标点“开始单挑”。
extends GutTest

const SIZES: Array[Vector2i] = [
	Vector2i(1920, 1080),
	Vector2i(1280, 720),
	Vector2i(1280, 686),
	Vector2i(1152, 648),
	Vector2i(1024, 600),
	Vector2i(1364, 734),
]

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	var layer: CanvasLayer = get_tree().root.get_node_or_null(^"GutRunner/GutLayer") as CanvasLayer
	if layer != null:
		layer.visible = false


func after_each() -> void:
	get_tree().root.size = _window
	var layer: CanvasLayer = get_tree().root.get_node_or_null(^"GutRunner/GutLayer") as CanvasLayer
	if layer != null:
		layer.visible = true


func _end_spec() -> DeckDuelSpec:
	var table: DeckDuelFlow.Table = DeckDuelTutorial.arranged_table(DeckDuelTutorial.load_script())
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(table, &"")
	var none: Array[String] = []
	spec.tutorial = DeckDuelTutorial.step_info(11, 11, "", DeckDuelTutorial.END, "", none)
	return spec


func _click(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
		await get_tree().process_frame


func test_end_page_buttons_stay_on_screen() -> void:
	for window: Vector2i in SIZES:
		get_tree().root.size = window
		var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
		add_child_autofree(board)
		var spec: DeckDuelSpec = _end_spec()
		board.show_spec(spec)
		var picked: Array[int] = []
		board.tutorial.ended.connect(func(choice: int) -> void: picked.append(choice))
		for frame: int in 6:
			await get_tree().process_frame
		var screen: Rect2 = get_viewport().get_visible_rect()
		var tutorial: HdDuelDeckTutorial = board.tutorial
		for member: StringName in [&"_start", &"_again", &"_end_scroll"]:
			var part: Control = tutorial.get(member)
			assert_true(part.is_visible_in_tree(), "%s：%s 显示着" % [window, member])
			assert_true(
				screen.encloses(part.get_global_rect()),
				"%s：%s 整个在窗口里（%s）" % [window, member, part.get_global_rect()]
			)
		var start: Control = tutorial.get(&"_start")
		await _click(start.get_global_rect().get_center())
		assert_eq(picked, [0] as Array[int], "%s：鼠标点“开始单挑”结课" % window)
		board.queue_free()
		await get_tree().process_frame
