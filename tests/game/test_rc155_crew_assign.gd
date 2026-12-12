# 验收：无（RC-155 C 打磨 V2：酒馆水手分配画面，DEC-CREW-ASSIGN-SCREEN，效果图 11_C打磨_V2）
# HD 皮肤下 CrewAssignView 接管 CrewAssignSpec：总人数在本视图里调（夹在可设范围内），确认作答总人数；
# ↑↓ 选岗位行后 ←→ 只回比例作答，规则层再问同一条船时留住调到一半的总人数与选中行；
# 换一条船从现有人数起；取消照常；经典皮肤不接管（GameInteraction 退回原版面板加输数）。
extends GutTest

var host: GameUi
var view: CrewAssignView
var original_size: Vector2i
var art: ArtResolver


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = host.crew_assign


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	HdMenuLayout.art = art
	await get_tree().process_frame


func test_takes_over_and_confirm_answers_current_total() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	assert_true(view.visible, "HD 皮肤下由分配画面接管")
	assert_false(host._panel.visible, "通用菜单收起")
	assert_eq(view.total(), 20, "从这条船现有人数起")
	assert_eq(view.selected_row(), 0, "默认选中总人数")
	assert_eq(get_viewport().gui_get_focus_owner(), view._confirm, "默认焦点在“确认”")
	_press(&"app_confirm")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_false(answer[0].cancelled)
	assert_eq(answer[0].value, 20)


func test_left_right_adjust_total_within_range() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_right")
	_press(&"app_right")
	assert_eq(view.total(), 22)
	for _i: int in 80:
		_press(&"app_right")
	assert_eq(view.total(), 60, "不超过 min(船容量, 现有 + 待分配)")
	for _i: int in 80:
		_press(&"app_left")
	assert_eq(view.total(), 0, "不低于下限")
	assert_true(answer.is_empty(), "调总人数不作答")


func test_ratio_arrow_answers_and_keeps_total_for_same_ship() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_left")
	_press(&"app_down")
	_press(&"app_down")
	assert_eq(view.selected_row(), 2, "选到瞭望")
	_press(&"app_right")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	var decoded: Array[int] = CrewAssignSpec.ratio_of(answer[0].value)
	assert_eq(decoded, [1, 1] as Array[int], "瞭望 +1")
	var again: CrewAssignSpec = _spec(7)
	again.ratios.assign([49, 26, 25])
	_open(again, answer)
	await wait_process_frames(2)
	assert_eq(view.total(), 19, "同一条船再问时留住调到一半的人数")
	assert_eq(view.selected_row(), 2, "选中行不变")
	var ratios: Array[int] = view.spec().ratios
	assert_eq(ratios, [49, 26, 25] as Array[int])


func test_other_ship_starts_from_its_current_crew() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_down")
	_press(&"app_right")
	await wait_process_frames(1)
	var other: CrewAssignSpec = _spec(8)
	other.current = 5
	_open(other, answer)
	await wait_process_frames(2)
	assert_eq(view.total(), 5)
	assert_eq(view.selected_row(), 0)


func test_cancel_answers_cancelled() -> void:
	var answer: Array[Choice] = []
	_open(_spec(7), answer)
	await wait_process_frames(2)
	_press(&"app_cancel")
	await wait_process_frames(1)
	assert_eq(answer.size(), 1)
	assert_true(answer[0].cancelled)
	assert_false(view.visible)


func test_covers_only_crew_assign_spec() -> void:
	assert_true(CrewAssignView.covers(_spec(7)))
	assert_false(CrewAssignView.covers(MenuSpec.make(&"pub.crew.ship")))


## §6.5.1：小刻度取 1、2、5 × 10ⁿ 里使“上限 ÷ 刻度 ≤ 20”的最小值。
func test_tick_step_keeps_at_most_twenty_ticks() -> void:
	for row: Array in [[200], [20], [60], [30], [8], [500], [1]]:
		var capacity: int = row[0]
		var step: int = CrewAssignView.tick_step(capacity)
		assert_lte(capacity, step * 20, str(row))
	assert_eq(CrewAssignView.tick_step(200), 10)
	assert_eq(CrewAssignView.tick_step(20), 1)
	assert_eq(CrewAssignView.tick_step(60), 5)
	assert_eq(CrewAssignView.tick_step(30), 2)
	assert_eq(CrewAssignView.tick_step(500), 50)


func _spec(uid: int) -> CrewAssignSpec:
	var spec: CrewAssignSpec = CrewAssignSpec.make_assign(TextRef.ui("shipyard.detail_cargo"))
	spec.ship_uid = uid
	spec.ship_type = 10
	spec.ship_type_name = TextRef.ui("shipyard.detail_cargo")
	spec.captain = TextRef.ui("common.confirm")
	spec.current = 20
	spec.minimum = 0
	spec.maximum = 60
	spec.capacity = 200
	spec.required = 45
	spec.pool = 40
	spec.ratios.assign([50, 25, 25])
	spec.prompt = TextRef.ui("common.back")
	return spec


func _open(spec: CrewAssignSpec, sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(spec)
		sink.append(choice)
	task.call()


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host._unhandled_input(event)
