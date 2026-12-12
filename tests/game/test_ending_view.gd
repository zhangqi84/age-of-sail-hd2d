# 需求：REQ-M11-APP、REQ-M12-F4；验收：ACC-M11-APP、ACC-X-F4-ZH。
extends GutTest

const ENDING_SCENE: PackedScene = preload("res://game/scenes/hd2d/ending.tscn")


func test_ending_scene_layout_events_and_leave_restore_text_box() -> void:
	# ACC-X-F4-ZH：事件决定上下布局，离开恢复通用框；不加载未绑定图像。
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var scene: Node2D = ENDING_SCENE.instantiate()
	add_child_autofree(scene)
	var view: EndingView = scene.get_node("View")
	view.attach_text_box(box)
	var event: GameEvent = GameEvent.new()
	event.type = &"app.ending_line"
	event.data = {"layout": "upper", "image": -1}
	view.on_event(event)
	assert_eq(box.layout, &"ending_upper")
	var upper: float = box._panel.position.y
	event.data["layout"] = "lower"
	view.on_event(event)
	assert_gt(box._panel.position.y, upper)
	event.type = &"app.ending_career"
	view.on_event(event)
	assert_true(view.career)
	assert_eq(box.layout, &"ending_narration")
	view.leave()
	assert_eq(box.layout, &"classic")


func test_cancel_advances_one_ending_line_like_confirm() -> void:
	# ACC-M11-APP：手柄/键盘取消逐条推进，不跳过整个结局。
	GameInputActions.register()
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box.set_layout(&"ending_upper")
	var text: FormattedText = FormattedText.new()
	text.text = ""
	box.present(text)
	assert_true(box.active)
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"app_cancel"
	cancel.pressed = true
	box._unhandled_input(cancel)
	assert_false(box.active)


## G1：舞台缩放0.62与1.36下，黑底换回屏幕后正好铺满视口。
## A4 结-11 起生涯结局不再画旧边框，改为统计卡（居中、在画面内由 test_ending_cutscene 核对）。
func test_background_fills_viewport_under_stage_scale() -> void:
	for factor: float in [0.62, 1.36]:
		var scene: Node2D = ENDING_SCENE.instantiate()
		scene.scale = Vector2.ONE * factor
		add_child_autofree(scene)
		var view: EndingView = scene.get_node("View")
		view.career = true
		var to_screen: Transform2D = view.get_global_transform_with_canvas()
		var screen: Rect2 = Rect2(Vector2.ZERO, view.get_viewport_rect().size)
		var covered: Rect2 = to_screen * view.background_rect()
		assert_almost_eq(covered.position.x, screen.position.x, 0.01)
		assert_almost_eq(covered.position.y, screen.position.y, 0.01)
		assert_almost_eq(covered.size.x, screen.size.x, 0.01)
		assert_almost_eq(covered.size.y, screen.size.y, 0.01)
