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
