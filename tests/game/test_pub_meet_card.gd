# 验收：无（UX-046 酒馆卡片直接请客，回到原人物；简繁短讯保留全名并兼容旧事件）
extends HdReleaseTest

var host: GameUi
var saved_art: ArtResolver


func before_each() -> void:
	await super.before_each()
	saved_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved_art
	await super.after_each()


func test_card_treat_restores_row_and_formats_guest_in_both_locales() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	state.port(0).drink_selector = 0
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		GameInteraction.new(host, null),
		events,
		Services.for_state(state, data, events)
	)
	for person: Person in state.persons:
		person.pub_visible = person.id in [1, 2, 3]
		if person.pub_visible:
			person.fleet_interaction_eligible = true
			person.port_id = 0
			person.fleet_link = Person.FleetLink.NONE
			person.first_name_text_id = "ui:common.yes"
			person.last_name_text_id = "ui:common.no"
	var guest: Person = state.person(3)
	guest.custom_first_name = "弗朗西斯科"
	guest.custom_last_name = "阿尔瓦雷斯"
	var template: StringName = InformationText.person_name(guest).id
	host.text_service.add_pack_texts(
		{"zh_Hans": {template: "{0:s}·{1:s}"}, "zh_Hant": {template: "{0:s}·{1:s}"}}
	)
	var fees: Array[GameEvent] = []
	events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"economy.fee_paid":
				fees.append(event)
	)
	PubMeetFlow.run(ctx, 0)
	await wait_process_frames(5)
	var view: HdPickList = A3Screens.of(host).pick_list
	await RealInput.press(self, view.rows()[2])
	await RealInput.press(self, view.action_buttons()[0])
	await wait_process_frames(4)
	assert_eq(view.current(), 2)
	assert_eq(view.spec().focus_value, 3)
	assert_eq(fees.size(), 1)
	if fees.is_empty():
		return
	host.cancel()
	var feed: NoticeFeed = NoticeFeed.new()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		host.text_service.set_locale(locale)
		var slip: Dictionary = feed.content(ctx, host.label, fees[0])
		var line: String = slip["title"]
		assert_string_contains(line, "弗朗西斯科·阿尔瓦雷斯")
		assert_string_contains(line, "请" if locale == &"zh_Hans" else "請")
		assert_string_contains(line, host.label(DisplayFormat.purse(3)))
		var painter: ItemSlipPainter = slip["painter"]
		assert_gt(painter.width, ItemSlipPainter.CARD.x)
		var legacy: Dictionary = feed._fee(host.label, {"what": "person_treat", "money": 3})
		var old: String = legacy["title"]
		assert_string_contains(old, "对方" if locale == &"zh_Hans" else "對方")
		assert_false(old.contains("{"))
		var malformed: Dictionary = feed._fee(
			host.label, {"what": "person_treat", "money": 3, "name": "?"}
		)
		assert_eq(str(malformed["title"]), old)
