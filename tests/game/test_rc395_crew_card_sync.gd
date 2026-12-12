# 验收：无（RC-395：城内水手编组点 −10／＋10 后右栏与水手池即时变，左栏船卡仍显示改前人数）
# 真实鼠标点船卡、点圆钮、拖滑条：作答中那张船卡的“现有 / 定员”与人数条同右栏、水手池一起变，别的船卡不动。
extends HdReleaseTest

var host: GameUi
var _art: ArtResolver
var _answers: Array[Choice] = []


func before_each() -> void:
	await super.before_each()
	_answers.clear()
	_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child(host)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, HdMenuLayout.art)
	host._root.theme = theme
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if is_instance_valid(host):
		host.release_for_quit()
		host.queue_free()
		await get_tree().process_frame
	HdMenuLayout.art = _art
	await super.after_each()


func _ships() -> FleetPanelSpec:
	var options: Array[MenuOption] = []
	var rows: Array[Dictionary] = []
	var crews: Array[Array] = [[8, 30], [0, 45]]
	for index: int in crews.size():
		var uid: int = 3000 + index
		var label: TextRef = TextRef.ui(
			"fleet.crew.ship_count",
			[TextRef.ui("fleet.ship", ["船%d" % uid]), crews[index][0], crews[index][1]]
		)
		options.append(MenuOption.make(uid, label))
		rows.append({"ship_type": 1, "crew": crews[index][0], "capacity": crews[index][1]})
	var spec: FleetPanelSpec = FleetPanelSpec.make_panel(
		&"fleet.crew.ship", options, FleetPanelSpec.CREW, rows
	)
	spec.title = TextRef.ui("fleet.crew.pool", [12])
	spec.pool = 12
	return spec


func _ask(menu: MenuSpec) -> void:
	var run: Callable = func() -> void:
		var choice: Choice = await host.choose(menu)
		_answers.append(choice)
	run.call()
	await wait_process_frames(4)


func _board() -> FleetCrewBoard:
	return A3Screens.of(host).fleet_crew


func _card_count(index: int) -> String:
	var label: Label = _board().cards()[index].find_child("Count", true, false) as Label
	return label.text


func _card_fill(index: int) -> float:
	var fill: Control = _board().cards()[index].find_child("Fill", true, false) as Control
	return fill.size.x


func _detail_value() -> String:
	var label: Label = _board().shell.find_child("Value", true, false) as Label
	return label.text


func _pool() -> String:
	var label: Label = _board().shell.find_child("Note", true, false) as Label
	return label.text


func _step(delta: int) -> Button:
	var steps: Node = _board().shell.find_child("Steps", true, false)
	return steps.get_child(FleetCrewBoard.STEPS.find(delta)) as Button


## 点了船、人数题就地作答（规则层第二问）。
func _choose_ship(index: int, low: int, high: int) -> void:
	await _ask(_ships())
	assert_true(await click_control(_board().cards()[index]), "点得到船卡 %d" % index)
	await wait_process_frames(2)
	assert_eq(_answers.size(), 1, "选船作答")
	await _ask(A3Screens.of(host).number_spec(TextRef.ui("fleet.crew.count"), low, high))
	assert_not_null(_board().number(), "人数题由本屏作答")


func test_minus_ten_updates_card_with_detail_and_pool() -> void:
	await _choose_ship(0, 0, 20)
	var other: String = _card_count(1)
	var full: float = _card_fill(0)
	assert_string_contains(_card_count(0), "8", "改前船卡 8 人")
	assert_true(await click_control(_step(-10)), "点得到 −10")
	await wait_process_frames(2)
	assert_eq(_board().value(), 0, "减到 0")
	assert_eq(_card_count(0), _detail_value(), "左栏船卡与右栏同一人数")
	assert_string_contains(_card_count(0), "0", "船卡即时显示 0 人")
	assert_lt(_card_fill(0), full, "人数条跟着缩短")
	assert_string_contains(_pool(), "20", "水手池 12＋8")
	assert_eq(_card_count(1), other, "别的船卡不动")


func test_plus_ten_and_slider_drag_update_card() -> void:
	await _choose_ship(1, 0, 12)
	assert_true(await click_control(_step(10)), "点得到 ＋10")
	await wait_process_frames(2)
	assert_eq(_board().value(), 10)
	assert_eq(_card_count(1), _detail_value(), "＋10 后左右一致")
	assert_string_contains(_card_count(1), "10")
	assert_gt(_card_fill(1), 0.0, "人数条从空变长")
	var slider: HSlider = _board().shell.find_child("Slider", true, false) as HSlider
	var rect: Rect2 = slider.get_global_rect()
	await click(Vector2(rect.position.x + 2.0, rect.get_center().y))
	await wait_process_frames(2)
	assert_eq(_board().value(), 0, "点滑条最左端拖回 0")
	assert_eq(_card_count(1), _detail_value(), "滑条改动左右一致")
