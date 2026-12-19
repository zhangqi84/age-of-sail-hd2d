# 验收：无（A2 海上 10、11、12 定稿帧：遭遇卡、三选大按钮、侦察情报卡；只换表现）
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var data: GameData
var _size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.5, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	data = GameData.load_from(SyntheticData.write_package())
	await get_tree().process_frame


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_tree().root.size = _size
	await get_tree().process_frame
	await super.after_each()


## 主角舰队之外加一支他国舰队（槽 15，提督人物 1，西班牙）。
func _context() -> FlowContext:
	var state: GameState = GameState.from_dict(data.initial_state())
	var other: Fleet = Fleet.from_dict(state.player_fleet().to_dict())
	other.uid = state.alloc_uid()
	other.slot = 15
	other.admiral_id = 1
	state.fleets.append(other)
	var captain: Person = state.person(1)
	captain.fleet_link = Person.FleetLink.FLEET
	captain.fleet_uid = other.uid
	captain.raw_fleet_index = other.slot
	captain.nation_id = 1
	var events: EventBus = EventBus.new()
	return FlowContext.new(state, data, null, events, null)


func _other(ctx: FlowContext) -> Fleet:
	for fleet: Fleet in ctx.state.fleets:
		if fleet.slot == 15:
			return fleet
	return null


func _event(type: StringName, payload: Dictionary = {}) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = payload
	return event


func _show(ctx: FlowContext, layout: StringName, hostile: bool = false) -> void:
	var payload: Dictionary = {
		"fleet_uid": _other(ctx).uid, "layout": layout, "hostile": hostile, "disguised": true
	}
	host.sea_encounter.on_event(_event(SeaEncounterCue.SHOWN, payload), ctx, host.label)
	await wait_process_frames(2)


func _encounter_menu() -> MenuSpec:
	var options: Array[MenuOption] = []
	for index: int in 3:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var menu: MenuSpec = MenuSpec.new()
	menu.id = &"combat.encounter"
	menu.options = options
	return menu


## 事件带来遭遇卡：写提督名、国名与类别、国旗键；收起事件撤卡，并通知目标船圈。
func test_cue_shows_and_hides_card() -> void:
	var ctx: FlowContext = _context()
	watch_signals(host.sea_encounter)
	await _show(ctx, &"talk")
	var card: HdEncounterCard = host.sea_encounter.card
	assert_true(card.visible)
	assert_false(card.is_column())
	assert_false(card.name_label.text.is_empty(), "写提督姓名")
	assert_false(card.kind_label.text.is_empty(), "写国名与舰队类别")
	assert_eq(card.title.text, "遭遇舰队")
	assert_signal_emitted_with_parameters(
		host.sea_encounter, "target_shown", [_other(ctx).uid, false]
	)
	var view: Rect2 = Rect2(Vector2.ZERO, Vector2(1920, 1080))
	assert_true(view.encloses(card.get_global_rect()), "卡在屏内")
	host.sea_encounter.on_event(_event(SeaEncounterCue.HIDDEN), ctx, host.label)
	assert_false(card.visible)
	assert_signal_emitted(host.sea_encounter, "target_hidden")


## 底边那张卡被内容撑宽时不向左压舰队栏：左边线守住设计值，向右长，仍在屏内。
func test_row_card_keeps_clear_of_fleet_bar() -> void:
	var ctx: FlowContext = _context()
	await _show(ctx, &"row")
	var card: HdEncounterCard = host.sea_encounter.card
	card.name_label.text = "很长很长很长很长很长很长很长很长的提督姓名"
	await wait_process_frames(3)
	var k: float = UiScale.factor / 1.5
	var left: float = SeaEncounterView.CARD_RECTS[&"row"].position.x * k
	assert_gt(card.size.x, SeaEncounterView.CARD_RECTS[&"row"].size.x * k, "卡被撑宽")
	assert_gte(card.position.x, left - 0.5, "不压过设计左边线")
	assert_lte(card.get_global_rect().end.x, 1920.0, "仍在屏内")


## 取数口径：国旗按显示国籍；来袭（不伪装）的海盗挂海盗旗、不写舰队类别。
func test_summary_flags_follow_shown_nation() -> void:
	var ctx: FlowContext = _context()
	var uid: int = _other(ctx).uid
	var shown: Dictionary = EncounterSummary.of(ctx, uid, true, host.label)
	var flag: String = shown["flag"]
	var pirate: bool = shown["pirate"]
	assert_eq(flag, "spain")
	assert_false(pirate)
	ctx.state.person(1).nation_id = EncounterSummary.PIRATE
	var raid: Dictionary = EncounterSummary.of(ctx, uid, false, host.label)
	flag = raid["flag"]
	pirate = raid["pirate"]
	var kind: String = raid["kind"]
	assert_eq(flag, "pirate")
	assert_true(pirate)
	assert_eq(kind, "")
	assert_true(EncounterSummary.of(ctx, -5, true, host.label).is_empty(), "舰队不在时为空")


## 被袭三选：三枚横排大按钮，第一项标“默认”；左右换焦点，点按钮按选项值作答。
func test_encounter_choices_are_three_wide_buttons() -> void:
	var ctx: FlowContext = _context()
	await _show(ctx, &"column", true)
	assert_true(host.sea_encounter.card.is_column())
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(_encounter_menu()))
	ask.call()
	await wait_process_frames(3)
	var view: SeaEncounterView = host.sea_encounter
	assert_true(view.visible)
	assert_false(host._panel.visible, "通用菜单面板不出")
	assert_eq(view.buttons.size(), 3)
	assert_not_null(view.buttons[0].get_node_or_null(^"DefaultTag"), "第一项标默认")
	assert_null(view.buttons[1].get_node_or_null(^"DefaultTag"))
	assert_almost_eq(view.buttons[0].global_position.y, view.buttons[2].global_position.y, 0.5)
	assert_gt(view.buttons[1].global_position.x, view.buttons[0].global_position.x)
	for button: Button in view.buttons:
		assert_false(button.get_global_rect().intersects(view.card.get_global_rect()), "按钮不压遭遇卡")
	assert_true(view.buttons[0].has_focus(), "焦点先落在默认项")
	var right: InputEventAction = InputEventAction.new()
	right.action = &"app_right"
	right.pressed = true
	assert_true(view.handle_input(right))
	assert_true(view.buttons[1].has_focus())
	await RealInput.press(self, view.buttons[2])
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 2)
	assert_false(view.visible)
	assert_true(view.card.visible, "卡留到流程说收起")


## 参谋的话写在按钮上方的纸条里：纸条整个在按钮上沿之上，不压按钮。
func test_prompt_sits_above_choices() -> void:
	var ctx: FlowContext = _context()
	await _show(ctx, &"column", true)
	var menu: MenuSpec = _encounter_menu()
	menu.title = TextRef.ui("common.yes")
	host.choose(menu)
	await wait_process_frames(3)
	var view: SeaEncounterView = host.sea_encounter
	assert_true(view.prompt.visible)
	var bottom: float = view.prompt.get_global_rect().end.y
	assert_lt(bottom, view.buttons[2].get_global_rect().position.y, "纸条在按钮上沿之上")


## 没有遭遇卡（事件没到）或经典皮肤时不接管，沿用通用菜单。
func test_view_steps_aside_without_card() -> void:
	assert_false(host.sea_encounter.present(_encounter_menu()))


## 侦察情报：不出通用情报窗，速度与航向并到卡上；点一下收起。
func test_scout_panel_becomes_card_lines() -> void:
	var ctx: FlowContext = _context()
	await _show(ctx, &"row")
	var panel: InfoPanelSpec = InfoPanelSpec.new()
	panel.id = &"voyage.scout.panel"
	panel.fields.append(InformationText.row(&"kind", TextRef.ui("common.yes")))
	panel.fields.append(InformationText.row(&"speed", TextRef.ui("common.yes")))
	panel.fields.append(InformationText.row(&"heading", TextRef.ui("common.no")))
	panel.fields.append(InformationText.row(&"range", TextRef.ui("sea.attack.out_of_range", [2])))
	panel.fields.append(InformationText.row(&"night", TextRef.ui("sea.attack.night")))
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.choose(panel))
	ask.call()
	await wait_process_frames(3)
	var view: SeaEncounterView = host.sea_encounter
	assert_true(view.visible)
	assert_false(host._panel.visible)
	assert_true(view.card.extra_label.visible)
	assert_string_contains(view.card.extra_label.text, " · ")
	assert_string_contains(view.card.extra_label.text, "超出交战范围")
	assert_string_contains(view.card.extra_label.text, "05:00–19:40")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	assert_true(view.handle_input(click))
	await wait_process_frames(2)
	assert_eq(answers.size(), 1)
	assert_false(answers[0].cancelled)


## 快捷环：三颗圆钮，不能用的置灰；点能用的发 chosen（动作序号、舰队 uid），点别处收起。
func test_quick_ring_buttons_and_reasons() -> void:
	var ring: HdQuickRing = HdQuickRing.new()
	add_child_autofree(ring)
	var entries: Array = [["侦察", ""], ["交涉", ""], ["战斗", "夜间无法开战"]]
	var safe: Rect2 = Rect2(0, 0, 1920, 1080)
	ring.open(77, Vector2(800, 230), entries, ArtResolver.new(), 1.0, safe)
	assert_true(ring.visible)
	assert_eq(ring.buttons.size(), 3)
	assert_false(ring.buttons[0].disabled)
	assert_true(ring.buttons[2].disabled, "夜间战斗置灰")
	for button: TextureButton in ring.buttons:
		assert_true(safe.encloses(button.get_global_rect()), "圆钮在屏内")
	watch_signals(ring)
	await RealInput.press(self, ring.buttons[1])
	assert_signal_emitted_with_parameters(ring, "chosen", [1, 77])
	assert_false(ring.visible)
	ring.open(77, Vector2(800, 900), entries, ArtResolver.new(), 1.0, safe)
	assert_lt(ring.buttons[1].position.y, 900.0, "船在下半屏时环排到上方")
	ring.close()
	assert_signal_emitted(ring, "closed")
	assert_eq(ring.buttons.size(), 0)


## 带值的航行命令（点船快捷环、靠港钮）：海上不在等输入时先记着，下一次等输入按原值提交；暂停时不收。
func test_travel_input_queues_valued_command() -> void:
	var input: TravelInput = TravelInput.new()
	add_child_autofree(input)
	input.sea = true
	var got: Array = []
	input.answered.connect(
		func(action: StringName, value: int) -> void: got.append([action, value])
	)
	input.queue_command(&"fleet_command", 4005)
	assert_eq(got.size(), 0, "没在等输入时先记着")
	input.waiting = true
	await wait_process_frames(2)
	assert_eq(got, [[&"fleet_command", 4005]])
	assert_false(input.waiting)
	input.waiting = true
	input.queue_command(&"port_call", 0)
	assert_eq(got.size(), 2, "正等输入时直接提交")
	input.set_paused(true)
	input.queue_command(&"fleet_command", 1)
	input.set_paused(false)
	input.waiting = true
	await wait_process_frames(2)
	assert_eq(got.size(), 2, "暂停时不收")


func test_attack_refusals_explain_time_and_range_without_replacing_rule_ids() -> void:
	var night: TextRef = SeaPresentationRefs.resolve(SeaAttackFlow.message(781))
	var none: TextRef = SeaPresentationRefs.resolve(SeaAttackFlow.message(778))
	assert_string_contains(host.label(night), "夜间无法开战")
	assert_string_contains(host.label(night), "05:00–19:40")
	assert_string_contains(host.label(none), "2 格")
	assert_string_contains(host.label(TextRef.ui("sea.quick.night")), "05:00–19:40")
