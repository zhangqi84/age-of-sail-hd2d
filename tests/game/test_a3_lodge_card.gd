# 验收：无（A3 ④ 旅-03 名单人物卡，定稿帧 05；酒馆 ⑦ 名单共用这张卡）
# 1280×720、1920×1080：右卡有头像方框、全名、国籍／年龄／航海水平三签，整张在画面内；
# 已在船队的行挂纸签；鼠标点“雇用”、手柄 → 再按 A（会面）都按卡内钮作答。
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	window_size = get_window().size
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	await super.after_each()
	if is_instance_valid(host) and host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	UiScale.configure(1.0, 100, Vector2(window_size))
	await get_tree().process_frame


func _host(window: Vector2i) -> void:
	get_window().size = window
	await get_tree().process_frame
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func _spec() -> PickListSpec:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
	)
	for person: Person in state.persons:
		person.fleet_interaction_eligible = false
	for index: int in [1, 2]:
		var person: Person = state.person(index)
		person.fleet_interaction_eligible = true
		person.pub_visible = false
		person.port_id = 0
		person.fleet_link = Person.FleetLink.NONE
	state.person(2).fleet_link = Person.FleetLink.FLEET
	state.person(2).fleet_uid = state.player_fleet().uid
	return LodgeGossipFlow.roster(ctx, 0)


func _open(spec: PickListSpec, answer: Array) -> HdPickList:
	var ui: GameUi = host
	var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
	ask.call()
	await wait_process_frames(4)
	return A3Screens.of(ui).pick_list


func test_person_card_fits_both_sizes() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await _host(window)
		var answer: Array = []
		var spec: PickListSpec = _spec()
		var view: HdPickList = await _open(spec, answer)
		var why: String = str(window)
		var card: HdPickCard = view.card()
		var title: Label = card.find_child("Title", true, false) as Label
		assert_not_null(title, "%s 卡头有全名" % why)
		var full_name: TextRef = spec.row(0)["title"]
		assert_eq(title.text, host.label(full_name))
		var tags: Node = card.find_child("Tags", true, false)
		assert_not_null(tags, "%s 有三签" % why)
		if tags != null:
			assert_eq(tags.get_child_count(), 3)
		assert_not_null(card.find_child("Picture", true, false), "%s 有头像" % why)
		assert_eq(view.action_buttons().size(), 2, "会面、雇用两钮")
		var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(0.5)
		assert_true(screen.encloses(card.get_global_rect()), "%s 卡在画面内" % why)
		var in_fleet: int = spec.options.find_custom(
			func(option: MenuOption) -> bool: return option.value == 2
		)
		assert_not_null(view.rows()[in_fleet].find_child("Tag", true, false), "已在船队挂纸签")
		host.cancel()
		await wait_process_frames(2)
		host.queue_free()
		await get_tree().process_frame


func test_mouse_clicks_hire() -> void:
	await _host(Vector2i(1280, 720))
	var answer: Array = []
	var view: HdPickList = await _open(_spec(), answer)
	var hire: Button = view.action_buttons()[1]
	assert_true(await RealInput.click_control(get_tree(), hire), "点得到“雇用”")
	await wait_process_frames(2)
	assert_eq(answer.size(), 1)
	var choice: Choice = answer[0]
	assert_eq(PickListSpec.action_of(choice), 1, "雇用")


func test_gamepad_right_then_a_meets() -> void:
	await _host(Vector2i(1280, 720))
	var answer: Array = []
	await _open(_spec(), answer)
	for button: JoyButton in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_A]:
		for pressed: bool in [true, false]:
			var event: InputEventJoypadButton = InputEventJoypadButton.new()
			event.button_index = button
			event.pressed = pressed
			Input.parse_input_event(event)
			await wait_process_frames(2)
	assert_eq(answer.size(), 1, "手柄作答")
	if answer.is_empty():
		return
	var choice: Choice = answer[0]
	assert_eq(PickListSpec.action_of(choice), 0, "→ 到卡内第一个钮“会面”，A 确认")


## A3 旅-07：海港支持度卡在子面板区，两档都在画面内，任意键收起。
func test_port_support_card_fits_and_closes() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await _host(window)
		var data: GameData = GameData.load_from(SyntheticData.write_package())
		var state: GameState = GameState.from_dict(data.initial_state())
		var events: EventBus = EventBus.new()
		var ctx: FlowContext = FlowContext.new(
			state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
		)
		var answer: Array = []
		var ui: GameUi = host
		var spec: InfoCardSpec = LodgePortInfoFlow.card(ctx, 0)
		var ask: Callable = func() -> void: answer.append(await ui.choose(spec))
		ask.call()
		await wait_process_frames(4)
		var view: InfoCardView = A3Screens.of(host).info_card
		assert_true(view.visible, "%s 出支持度卡" % window)
		var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(0.5)
		for child: Node in view.get_children():
			var part: Control = child as Control
			if part != null and part.visible:
				assert_true(screen.encloses(part.get_global_rect()), "%s 卡在画面内" % window)
		for pressed: bool in [true, false]:
			var event: InputEventJoypadButton = InputEventJoypadButton.new()
			event.button_index = JOY_BUTTON_A
			event.pressed = pressed
			Input.parse_input_event(event)
			await wait_process_frames(2)
		assert_eq(answer.size(), 1, "%s 按键收起" % window)
		host.queue_free()
		await get_tree().process_frame
