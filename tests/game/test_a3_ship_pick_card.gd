# 验收：无（A3 ⑧ 修理选船的船况卡与行尾“完好”，定稿帧 13，界面新增）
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


func _spec() -> PickListSpec:
	var entries: Array[MenuOption] = [
		MenuOption.make(1, TextRef.ui("common.yes")), MenuOption.make(2, TextRef.ui("common.no"))
	]
	var spec: PickListSpec = PickListSpec.make_pick(&"shipyard.repair.ship", entries, &"ship")
	spec.rows = [
		{
			"bar": Vector2i(32, 50),
			"value": TextRef.ui("trade.coins", [1600]),
			"ship_type": -1,
			"crew": 48,
			"used_space": 230,
			"cargo_capacity": 450,
		},
		{"bar": Vector2i(50, 50), "value": TextRef.ui("shipyard.repair.intact"), "muted": true},
	]
	return spec


func test_ship_card_lists_durability_crew_and_cargo() -> void:
	var ui: GameUi = host
	var spec: PickListSpec = _spec()
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(3)
	var view: HdPickList = A3Screens.of(ui).pick_list
	assert_true(view.visible)
	var card: HdPickCard = view.card()
	assert_null(card.find_child("Title", true, false), "船况卡不写标题")
	var pairs: GridContainer = card.find_child("Pairs", true, false) as GridContainer
	assert_not_null(pairs)
	var texts: Array[String] = []
	for child: Node in pairs.get_children():
		texts.append((child as Label).text)
	assert_eq(texts.slice(1, 6, 2), ["32/50", "48", "230/450"])
	var muted: Label = view.rows()[1].find_child("Value", true, false) as Label
	assert_eq(muted.get_theme_color(&"font_color"), ParchmentSkin.MUTED, "“完好”淡墨")


## 门槛专项（只用鼠标通关）：点名单行即选船。
func test_mouse_click_row_picks_ship() -> void:
	var ui: GameUi = host
	var spec: PickListSpec = _spec()
	var answer: Array = []
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(3)
	var view: HdPickList = A3Screens.of(ui).pick_list
	assert_true(await RealInput.click_control(get_tree(), view.rows()[0]), "点得到第一行")
	for frame: int in 10:
		if not answer.is_empty():
			break
		await get_tree().process_frame
	assert_eq(answer.size(), 1, "点行作答")
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_false(choice.cancelled)
		assert_eq(choice.value, 1)
