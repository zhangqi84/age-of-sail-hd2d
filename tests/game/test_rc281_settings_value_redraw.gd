# 验收：无（RC-281：设置页鼠标点 ◁ ▷ 后不挪鼠标，数值显示偶尔慢一拍，鼠标一动才变；观察项）
# 查是否只在输入事件时才重画：真实鼠标按下、松开（之后不再有任何鼠标事件），下一帧值框文字已是新值，
# 且值框在这一帧里被重画（draw 信号）。动画速度、文字速度两行，◁ ▷ 各一次。HD 皮肤、1280×720。
extends GutTest

var _window_size: Vector2i
var _panel: PreferencesPanel


func before_each() -> void:
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	GameInputActions.ensure()
	var document: Dictionary = AppSettings.defaults()
	document["anim_speed"] = 2
	document["text_speed"] = 2
	_panel = PreferencesPanel.new()
	add_child_autofree(_panel)
	_panel.platform = DesktopPlatformServices.new()
	_panel.open(document, TextService.load_from("res://content/text"))
	_panel.fit_area(Rect2(Vector2.ZERO, Vector2(1280, 720)))
	await wait_process_frames(3)


func after_each() -> void:
	get_window().size = _window_size
	UiScale.configure(1.0, 100)
	await wait_process_frames(2)


func test_value_text_updates_next_frame_without_mouse_motion() -> void:
	for key: String in ["anim_speed", "text_speed"]:
		var row: Button = _row(key)
		var shown: Label = row.get_node(^"SettingsRow/Value/Shown") as Label
		for side: String in ["Previous", "Next"]:
			var before: String = shown.text
			var drawn: Array[int] = [0]
			var count: Callable = func() -> void: drawn[0] += 1
			shown.draw.connect(count)
			var arrow: Control = row.get_node(NodePath("SettingsRow/Value/" + side)) as Control
			await _press_release(arrow.get_global_rect().get_center())
			# 松开后不再推任何鼠标事件，只等一帧。
			await wait_process_frames(1)
			var tag: String = "%s %s" % [key, side]
			assert_ne(shown.text, before, "%s：值框文字已变" % tag)
			assert_true(shown.text.contains(str(_value(key))), "%s：显示的是新值 %s" % [tag, shown.text])
			assert_gt(drawn[0], 0, "%s：值框在下一帧重画，不等鼠标再动" % tag)
			shown.draw.disconnect(count)


func _row(key: String) -> Button:
	var node: String = "AnimSpeed" if key == "anim_speed" else "TextSpeed"
	return _panel.find_child(node, true, false) as Button


func _value(key: String) -> int:
	var value: int = _panel.values[key]
	return value


## 只推按下、松开两个事件（先移到位置再按，同实机点之前鼠标已停在那里）。
func _press_release(at: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		get_viewport().push_input(click)
		await get_tree().process_frame
