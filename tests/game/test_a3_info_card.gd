# 验收：无（A3 ②b T5 信息卡／结果卡，定稿帧 07 版式，界面新增）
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


func _card(where: int) -> InfoCardSpec:
	var rows: Array[Dictionary] = [
		{"icon": &"commission.seal.story", "name": "西班牙", "value": "友好"},
		{"name": "英格兰", "value": "敌对", "warn": true, "tags": [TextRef.ui("modern.blockaded")]},
	]
	var spec: InfoCardSpec = InfoCardSpec.card(TextRef.ui("confirm.crew"), &"", where)
	spec.pairs([[TextRef.ui("confirm.repair"), 86200], [TextRef.ui("confirm.crew"), "信任"]])
	spec.rule().table(rows).lines([TextRef.ui("confirm.ask")])
	return spec


func _open(spec: InfoCardSpec, answer: Array) -> InfoCardView:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(2)
	return A3Screens.of(ui).info_card


func test_sections_render_in_order_with_warn_ink_and_tags() -> void:
	var answer: Array = []
	var view: InfoCardView = await _open(_card(InfoCardSpec.PLACE_PANEL), answer)
	assert_true(view.visible)
	assert_not_null(view.find_child("HdTitle", true, false), "顶部卷轴标题")
	var pairs: GridContainer = view.find_child("Pairs", true, false)
	assert_eq(pairs.get_child_count(), 4, "两行两栏")
	var table: VBoxContainer = view.find_child("Table", true, false)
	assert_eq(table.get_child_count(), 2)
	var first: Node = table.get_child(0)
	assert_not_null(first.find_child("Icon", false, false), "行首小图")
	var hostile: Label = table.get_child(1).find_child("Value", false, false)
	assert_eq(hostile.get_theme_color(&"font_color"), InfoCardView.WARN_INK, "敌对红字")
	var tags: HBoxContainer = table.get_child(1).find_child("Tags", false, false)
	assert_eq(tags.get_child_count(), 1, "行尾纸签")
	var column: VBoxContainer = view._column
	assert_lt(column.get_children().find(pairs), column.get_children().find(table), "按添加顺序排")


func test_panel_card_sits_right_of_the_command_list() -> void:
	var answer: Array = []
	var view: InfoCardView = await _open(_card(InfoCardSpec.PLACE_PANEL), answer)
	await wait_process_frames(1)
	var k: float = UiScale.factor / 1.5
	assert_almost_eq(view._panel.global_position.x, InfoCardView.PANEL.position.x * k, 1.0)


func test_center_card_is_centered() -> void:
	var answer: Array = []
	var view: InfoCardView = await _open(_card(InfoCardSpec.PLACE_CENTER), answer)
	await wait_process_frames(1)
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var middle: float = view._panel.global_position.x + view._panel.size.x * 0.5
	assert_almost_eq(middle, screen.x * 0.5, 2.0)


func test_any_key_dismisses() -> void:
	var answer: Array = []
	var view: InfoCardView = await _open(_card(InfoCardSpec.PLACE_PANEL), answer)
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.physical_keycode = KEY_RIGHT
	key.pressed = true
	Input.parse_input_event(key)
	await wait_process_frames(3)
	var release: InputEventKey = key.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	await wait_process_frames(1)
	assert_eq(answer.size(), 1, "方向键也能收起")
	assert_false(view.visible)


func test_mouse_click_dismisses() -> void:
	var answer: Array = []
	var view: InfoCardView = await _open(_card(InfoCardSpec.PLACE_CENTER), answer)
	var point: Vector2 = view._panel.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.position = point
		click.global_position = point
		get_viewport().push_input(click)
		await get_tree().process_frame
	await wait_process_frames(2)
	assert_eq(answer.size(), 1, "只用鼠标也能收起")
	assert_false(view.visible)


func test_backdrop_swaps_the_card_paper() -> void:
	var spec: InfoCardSpec = _card(InfoCardSpec.PLACE_CENTER)
	spec.backdrop = &"notice.major.decree"
	var answer: Array = []
	var view: InfoCardView = await _open(spec, answer)
	var style: StyleBoxTexture = view._panel.get_theme_stylebox(&"panel")
	var paper: StyleBoxTexture = ParchmentSkin.panel(HdMenuLayout.art, UiScale.factor / 1.5)
	assert_ne(style.texture, paper.texture, "填了卡底就换底")


func test_key_hints_only_offer_close_while_card_is_up() -> void:
	var answer: Array = []
	await _open(_card(InfoCardSpec.PLACE_PANEL), answer)
	var sets: Dictionary = FacilityChrome.hints(host)
	var keys: Array = sets.get(&"keyboard", [])
	assert_eq(keys.size(), 1, "信息卡在场时提示条只有一项")
	var row: Array = keys[0]
	var word: String = row[2]
	assert_eq(word, host.label(TextRef.ui("hud.hint.close")))


func test_crest_sits_left_of_the_first_pairs() -> void:
	var spec: InfoCardSpec = _card(InfoCardSpec.PLACE_PANEL)
	spec.crest = &"flag.portugal"
	var answer: Array = []
	var view: InfoCardView = await _open(spec, answer)
	var row: HBoxContainer = view.find_child("CrestRow", true, false)
	assert_not_null(row, "国旗与第一组两栏同一行（定稿帧 07）")
	assert_eq(row.get_child(0).name, &"Crest")
	assert_eq(row.get_child(1).name, &"Pairs")


## 用户 11-15：设施根层提示条与数量框一样带键帽图（键帽键名非空），按设备换。
func test_facility_hints_use_keycaps_for_every_device() -> void:
	var ui: GameUi = host
	var menu: MenuSpec = MenuSpec.make(
		&"facility.bank", [MenuOption.make(0, TextRef.ui("common.yes"))]
	)
	var ask: Callable = func() -> void: await ui.choose(menu)
	ask.call()
	await wait_process_frames(2)
	var sets: Dictionary = FacilityChrome.hints(host)
	var expect: Dictionary = {
		&"mouse": ["mouse_left", "mouse_right"],
		&"keyboard": ["enter", "esc"],
		&"controller": ["a", "b"],
	}
	for device: StringName in expect:
		var caps: Array = []
		for item: Variant in sets.get(device, []):
			var row: Array = item
			caps.append(row[0])
		for cap: String in expect[device]:
			assert_has(caps, cap, "%s 提示条带 %s 键帽" % [device, cap])
	host.cancel()
	await wait_process_frames(2)


# A3 酒-13（主导 11-19）：卡旁留着的命令列快照比根菜单宽（女侍菜单）时，卡贴它右侧让开，不压菜单。
func test_panel_card_clears_a_wide_menu_ghost() -> void:
	var ghost: TextureRect = TextureRect.new()
	ghost.name = HdNumberGhost.NAME
	ghost.position = Vector2(20, 60)
	ghost.size = Vector2(480, 300)
	# 女侍菜单照根菜单画：快照记为 root_like，信息卡出现时留着它（HdNumberGhost.keep_for）。
	ghost.set_meta(&"root_like", true)
	host.facility_view.add_child(ghost)
	var answer: Array = []
	var view: InfoCardView = await _open(_card(InfoCardSpec.PLACE_PANEL), answer)
	await wait_process_frames(1)
	var k: float = UiScale.factor / 1.5
	assert_almost_eq(
		view._panel.global_position.x, ghost.get_global_rect().end.x + HdNumberGhost.GAP * k, 1.0
	)
