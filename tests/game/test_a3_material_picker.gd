# 验收：无（A3 ⑧ 造新船选材一屏，定稿帧 11，界面新增；作答仍是材质号）
extends GutTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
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
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame


func _spec() -> MaterialPickSpec:
	var entries: Array[MenuOption] = []
	for index: int in 4:
		entries.append(MenuOption.make(index, ShipyardNewFlow.material_name(index)))
	var spec: MaterialPickSpec = MaterialPickSpec.make_materials(
		entries, TextRef.ui("facility.shipyard.new_ship")
	)
	spec.ship_type = -1
	spec.cargo = 600
	spec.crew_min = 20
	spec.crew_max = 120
	spec.cannons = 40
	spec.prices.assign([38000, 36800, 38800, 40400])
	spec.durabilities.assign([70, 60, 75, 85])
	return spec


func _open(answer: Array) -> MaterialPickerView:
	var ui: GameUi = host
	var spec: MaterialPickSpec = _spec()
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	return A3Screens.of(ui).material_picker


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		await wait_process_frames(2)


func test_cards_show_price_and_durability() -> void:
	var answer: Array = []
	var view: MaterialPickerView = await _open(answer)
	assert_true(view.visible)
	assert_eq(view.cards().size(), 4)
	var price: Label = view.cards()[3].find_child("Price", true, false) as Label
	assert_string_contains(price.text, "40,400")
	assert_eq(view.current(), 0)
	assert_eq(view.compare_text(), "", "第一种不比")
	var swatch: Control = view.cards()[0].find_child("Swatch", true, false) as Control
	assert_true(swatch is TextureRect, "材料小图用 D3 切图")
	assert_not_null(swatch.get_node_or_null(^"Outline"), "小图描深色细边（浅色材料不融进卡面）")


func test_keys_move_and_compare_with_first() -> void:
	var answer: Array = []
	var view: MaterialPickerView = await _open(answer)
	await _key(KEY_RIGHT)
	assert_eq(view.current(), 1)
	await _key(KEY_LEFT)
	await _key(KEY_DOWN)
	assert_eq(view.current(), 3, "↓ 到第二行同列")
	assert_string_contains(view.compare_text(), "▲ 2,400")
	assert_string_contains(view.compare_text(), "▲ 15")
	await _key(KEY_ENTER)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_eq(choice.value, 3, "交回材质号")


func test_down_from_last_row_reaches_buttons_and_back_cancels() -> void:
	var answer: Array = []
	var view: MaterialPickerView = await _open(answer)
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	assert_eq(get_viewport().gui_get_focus_owner(), view.pick_button(), "最后一行再往下到“选定”")
	await _key(KEY_RIGHT)
	assert_eq(get_viewport().gui_get_focus_owner(), view.back_button())
	await _key(KEY_ENTER)
	var choice: Choice = answer[0]
	assert_true(choice.cancelled, "返回即取消")


func test_hints_name_material_moves() -> void:
	var answer: Array = []
	await _open(answer)
	var words: Array[String] = []
	for item: Variant in FacilityChrome.hints(host).get(&"keyboard", []):
		var row: Array = item
		words.append(str(row[2]))
	assert_has(words, host.label(TextRef.ui("hud.hint.material")), "提示条写“换材料”")
	assert_has(words, host.label(TextRef.ui("shipyard.material.pick")), "确认键写“选定”")


func test_bench_covers_facility_dialogue() -> void:
	var answer: Array = []
	var view: MaterialPickerView = await _open(answer)
	assert_has(host.facility_view.covers, view, "整屏选材盖住对白框：台词、名牌收起")
	assert_eq(host.facility_view.dialogue.modulate.a, 0.0, "对白框底也不露")


# RC-420：按下“返回”与松开之间来了界面倍率通知（倍率也变了），这次点击照样作答。
func test_rc420_back_click_survives_scale_announce() -> void:
	var answer: Array = []
	var view: MaterialPickerView = await _open(answer)
	await ScaleClick.press_through_announce(self, view.back_button(), 125)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1, "按着时来的倍率通知不吞点击")
	if not answer.is_empty():
		var choice: Choice = answer[0]
		assert_true(choice.cancelled)


func test_hover_previews_material_and_enter_confirms() -> void:
	var answer: Array = []
	var view: MaterialPickerView = await _open(answer)
	await RealInput.move(get_tree(), get_viewport(), view.cards()[2].get_global_rect().get_center())
	assert_eq(view.current(), 2)
	assert_false(view.compare_text().is_empty())
	assert_true(answer.is_empty())
	await _key(KEY_ENTER)
	var choice: Choice = answer[0]
	assert_eq(choice.value, 2)
