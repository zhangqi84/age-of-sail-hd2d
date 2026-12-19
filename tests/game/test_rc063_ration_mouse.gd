# 验收：无（RC-063：粮食分配的“－/＋”鼠标点不动，RCW-0055）
# 城内从命令列打开配给面板时，命令列的压暗层（CityMenuDim，与界面同为第 10 层、排在后面）
# 盖在面板上并拦下鼠标：普通菜单行由 GameUi._input 先处理不受影响，配给的“－/＋”是原生按钮，
# 点击被压暗层吃掉，只剩默认焦点的高亮。用真实鼠标事件点“－”“＋”，必须各回答一次对应的选项值。
extends GutTest

const WATER_DOWN: int = 0
const WATER_UP: int = 1
const FOOD_DOWN: int = 2
const FOOD_UP: int = 3

var host: GameUi
var coordinator: GameUiCoordinator
var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	host = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	coordinator = GameUiCoordinator.new()
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.platform = DesktopPlatformServices.new()
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-rc063",
		ArtResolver.new("user://missing-rc063")
	)


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	await get_tree().process_frame


func test_stepper_buttons_answer_mouse_clicks_with_city_menu_open() -> void:
	var hud: GameHud = coordinator.hud
	assert_not_null(hud, "HD 皮肤有港内 HUD")
	if hud == null:
		return
	hud.set_phase(GameFlow.Phase.PORT)
	hud.set_menu_open(true)
	await wait_process_frames(2)
	assert_true(hud.city_menu.dim.visible, "命令列展开，压暗层在场")
	for answer: int in [WATER_DOWN, WATER_UP, FOOD_DOWN, FOOD_UP]:
		var got: Array[int] = []
		var ask: Callable = func() -> void:
			var choice: Choice = await host.choose(_spec())
			got.append(choice.value)
		ask.call()
		await wait_process_frames(6)
		var key: String = "minus" if answer in [WATER_DOWN, FOOD_DOWN] else "plus"
		var button: Button = host.find_child("%s_%d" % [key, answer], true, false) as Button
		assert_not_null(button, "有按钮 %s_%d" % [key, answer])
		if button == null:
			host.cancel()
			continue
		await _click(button.get_global_rect().get_center())
		await wait_process_frames(3)
		assert_eq(got, [answer] as Array[int], "鼠标点 %s_%d 回答一次" % [key, answer])
		if host.active:
			host.cancel()
			await wait_process_frames(2)


func _spec() -> InfoPanelSpec:
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"city.sidebar.rations"
	spec.title = TextRef.ui("common.confirm")
	spec.fields.assign(
		[
			{
				"label": TextRef.ui("water"),
				"value": TextRef.ui("100"),
				"minus": WATER_DOWN,
				"plus": WATER_UP
			},
			{
				"label": TextRef.ui("food"),
				"value": TextRef.ui("100"),
				"minus": FOOD_DOWN,
				"plus": FOOD_UP
			}
		]
	)
	for value: int in [WATER_DOWN, WATER_UP, FOOD_DOWN, FOOD_UP]:
		spec.options.append(MenuOption.make(value, TextRef.ui("common.yes")))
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


func test_zero_does_not_cancel_editable_ration() -> void:
	var spec: InfoPanelSpec = _spec()
	spec.fields[0]["set"] = 1000
	spec.fields[0]["current"] = 90
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var zero: InputEventKey = InputEventKey.new()
	zero.keycode = KEY_0
	zero.pressed = true
	get_viewport().push_input(zero)
	assert_true(host.active)
	var stepper: HdStepper = host.find_child("Stepper_1000", true, false) as HdStepper
	NameText.focus(stepper.box.get_line_edit())
	stepper._amount.text = "37"
	stepper._amount.text_changed.emit("37")
	var enter: InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	get_viewport().push_input(enter)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_eq(answers[0].value, 1037)


func test_confirm_ration_slider_after_overflow() -> void:
	var answers: Array[Choice] = []
	var spec: InfoPanelSpec = _spec()
	spec.id = &"sea.sidebar.rations"
	spec.fields[0]["set"] = 1000
	spec.fields[0]["current"] = 90
	var ask: Callable = func() -> void: answers.append(await host.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var stepper: HdStepper = host.find_child("Stepper_1000", true, false) as HdStepper
	var box: SpinBox = stepper.box
	var edit: LineEdit = box.get_line_edit()
	var ink: Color = edit.get_theme_color(&"font_color")
	await RealInput.type_digits(box, "250")
	assert_true(box.has_meta(&"dirty_text"))
	assert_ne(edit.get_theme_color(&"font_color"), ink)
	stepper.slider.value = 50
	await wait_process_frames(2)
	assert_false(box.has_meta(&"dirty_text"))
	assert_eq(edit.get_theme_color(&"font_color"), ink)
	var enter: InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	get_viewport().push_input(enter)
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	if answers.size() == 1:
		assert_false(answers[0].cancelled)
		assert_eq(answers[0].value, 1050)
