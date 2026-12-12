# 验收：无（RC-470 回归：补给表唯一的鼠标返回入口是设施提示条“返回”格，淡出后首击即返回；RC29 实机复现）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	# 用例显示了没配切图的设施视图；先收起再还原尺寸，免得重排时取标题切图报 ui_skin.gd SCRIPT ERROR（同 RC-354 用例）。
	host.facility_view.hide()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame
	await super.after_each()


## 两条船（或 ships 条）× 四项；价格：淡水 0、食物 20、资材 8、炮弹 5；现金 100。
func _spec(dumping: bool = false, ships: int = 2) -> SupplyTableSpec:
	var options: Array[MenuOption] = [
		MenuOption.make(SupplyTableSpec.TOGGLE, TextRef.ui("supply.load"))
	]
	var spec: SupplyTableSpec = SupplyTableSpec.make_table(options)
	spec.dumping = dumping
	var prices: Dictionary[StringName, int] = {
		&"water": 0, &"food": 20, &"materials": 8, &"ammunition": 5
	}
	for uid: int in range(2000, 2000 + ships):
		spec.ships.append({"uid": uid, "ship_type": -1, "used": 85, "capacity": 120})
		for kind: StringName in HarborRules.KINDS:
			spec.options.append(MenuOption.make(spec.cells.size(), TextRef.ui("supply." + kind)))
			spec.cells.append(
				{
					"uid": uid,
					"kind": kind,
					"stock_units": 10 + spec.cells.size(),
					"unit": 1,
					"price": prices[kind],
					"max_count": 30,
					"free_space": 35,
					"crew": 10
				}
			)
	spec.money = 100
	spec.spent = 120
	return spec


func _open(spec: SupplyTableSpec, answer: Array) -> SupplyTableView:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	return A3Screens.of(ui).supply_table


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)


func _until(answer: Array) -> void:
	for frame: int in 10:
		if not answer.is_empty():
			return
		await get_tree().process_frame


## RC-470（RC29 实机：码头→补给）：补给表唯一的鼠标返回入口是设施提示条的“返回”格。先用键盘，提示条淡出后
## 指针原地不动首击“Esc 返回”即返回；提示条内容取实机同一份（FacilityChrome.hints），换设备按协调器同一接法。
func test_rc470_faded_hint_back_first_click_returns() -> void:
	var probe: Callable = UiScale.held_probe
	var focus: Callable = UiScale.focus_probe
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	assert_true(view.visible)
	var facility: FacilityView = host.facility_view
	facility.show()
	var hints: HdKeyHints = facility.key_hints
	host.device_changed.connect(hints.set_device)
	FacilityChrome.show_hints(facility, FacilityChrome.hints(host))
	hints.set_device(&"keyboard")
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(1280, 720))
	hints.fit_left(safe, k, safe.position.x + 24.0 * k)
	await wait_process_frames(3)
	var cell: Control = hints.find_child("Back", true, false) as Control
	assert_not_null(cell, "补给表提示条有“返回”格")
	var viewport: Viewport = cell.get_viewport()
	var at: Vector2 = cell.get_global_rect().get_center()
	await RealInput.move(get_tree(), viewport, at)
	await _key(KEY_SHIFT)
	await wait_process_frames(2)
	assert_eq(hints.device, &"keyboard", "点之前是键盘版")
	hints._shown = HdKeyHints.HOLD + HdKeyHints.FADE + 0.1
	await wait_process_frames(2)
	assert_eq(hints.modulate.a, 0.0, "点之前提示条已淡出")
	cell = hints.find_child("Back", true, false) as Control
	assert_true(cell.get_global_rect().has_point(at), "指针在原“Esc 返回”格上")
	var held: Array[bool] = [false]
	UiScale.held_probe = func() -> bool: return held[0]
	UiScale.focus_probe = func() -> bool: return true
	for down: bool in [true, false]:
		held[0] = down
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click)
		await get_tree().process_frame
	await _until(answer)
	UiScale.held_probe = probe
	UiScale.focus_probe = focus
	assert_eq(answer.size(), 1, "首击即作答")
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_true(choice.cancelled, "等同右键返回，补给表收起")


## RC-470（RC32 实机复现 1）：补给表提示条贴安全区右缘（_hints_right=true），由键盘 4 项切到鼠标 2 项时
## 必须收缩自身宽度并触发 FacilityView._align_hints 重贴右缘，不能留旧宽把“返回”格甩到左边。
func test_rc470_right_aligned_supply_hints_shrink_and_keep_back_at_right_edge() -> void:
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	assert_true(view.visible)
	var facility: FacilityView = host.facility_view
	facility.background.texture = ImageTexture.create_from_image(
		Image.create(4, 4, false, Image.FORMAT_RGBA8)
	)
	facility.show()
	facility.covers = [view]
	host.device_changed.connect(facility.key_hints.set_device)
	var hints: HdKeyHints = facility.key_hints
	hints.set_device(&"keyboard")
	FacilityChrome.show_hints(facility, FacilityChrome.hints(host))
	await wait_process_frames(3)
	var kb_rect: Rect2 = hints.get_global_rect()
	var kb_back: Rect2 = (hints.find_child("Back", true, false) as Control).get_global_rect()
	assert_true(kb_back.has_area(), "键盘版提示条有“返回”格")
	# 切到鼠标版：宽度应明显收窄，且右缘保持贴齐原右缘、“返回”格不大幅左移。
	hints.set_device(&"mouse")
	await wait_process_frames(3)
	assert_eq(hints.device, &"mouse", "下一帧切到鼠标版")
	var ms_rect: Rect2 = hints.get_global_rect()
	var ms_back: Rect2 = (hints.find_child("Back", true, false) as Control).get_global_rect()
	assert_lt(ms_rect.size.x, kb_rect.size.x - 40.0, "鼠标 2 项比键盘 4 项更窄，不再留宽空白")
	assert_almost_eq(ms_rect.end.x, kb_rect.end.x, 4.0, "提示条右缘继续贴齐右下角")
	assert_almost_eq(ms_back.end.x, kb_back.end.x, 12.0, "“返回”格右缘留在原地，不大幅左移")


## RC-470（RC32 实机复现 2）：固定指针停在键盘版“Esc 返回”处，即便系统按键探针返回未按住（held_probe=false），
## 首次左键点击也必须先命中原“返回”格并直接关闭补给表，不能同步重建吞掉首击。
func test_rc470_fixed_pointer_first_click_without_held_probe_returns() -> void:
	var probe: Callable = UiScale.held_probe
	var focus: Callable = UiScale.focus_probe
	UiScale.held_probe = func() -> bool: return false
	UiScale.focus_probe = func() -> bool: return false
	var answer: Array = []
	var view: SupplyTableView = await _open(_spec(), answer)
	assert_true(view.visible)
	var facility: FacilityView = host.facility_view
	facility.background.texture = ImageTexture.create_from_image(
		Image.create(4, 4, false, Image.FORMAT_RGBA8)
	)
	facility.show()
	facility.covers = [view]
	var hints: HdKeyHints = facility.key_hints
	host.device_changed.connect(hints.set_device)
	hints.set_device(&"keyboard")
	FacilityChrome.show_hints(facility, FacilityChrome.hints(host))
	await wait_process_frames(3)
	assert_eq(hints.device, &"keyboard", "点之前是键盘版")
	var cell: Control = hints.find_child("Back", true, false) as Control
	var at: Vector2 = cell.get_global_rect().get_center()
	var viewport: Viewport = cell.get_viewport()
	for down: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click)
		await get_tree().process_frame
	await _until(answer)
	UiScale.held_probe = probe
	UiScale.focus_probe = focus
	assert_eq(answer.size(), 1, "不依赖系统按键探针，固定指针首击即返回")
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_true(choice.cancelled, "等同右键返回，补给表收起")
