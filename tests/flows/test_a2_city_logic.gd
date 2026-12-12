# 验收：无（A2 城市对账甲，主导 11-18：销毁到只剩旗舰自动返回、销毁与粮食分配的结果短讯事件；规则不变）
extends GutTest

var data: GameData
var scripted: ScriptedInteraction


func before_each() -> void:
	data = GameData.load_from(SyntheticData.write_package())


func _state(extra_ships: int) -> GameState:
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = 0
	state.party.person_ids.fill(-1)
	state.party.wages_tens.fill(0)
	ShipRules.inventory(state, 2000).captain_id = state.player.hero_id
	for index: int in extra_ships:
		var uid: int = ShipRules.acquire(state, data, 0)
		ShipRules.descriptor(state, uid).activity = 1
		var person: Person = state.person(index + 1)
		person.post = Person.Post.CAPTAIN
		state.party.person_ids[index] = person.id
		ShipRules.inventory(state, uid).captain_id = person.id
	return state


func _ctx(state: GameState, answers: Array[Dictionary]) -> FlowContext:
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state, data, _scripted(answers), events, Services.for_state(state, data, events)
	)


func _scripted(answers: Array[Dictionary]) -> ScriptedInteraction:
	scripted = ScriptedInteraction.new(answers, fail_test)
	return scripted


func _events(ctx: FlowContext, type: StringName) -> Array[GameEvent]:
	var found: Array[GameEvent] = []
	for event: GameEvent in ctx.events.history():
		if event.type == type:
			found.append(event)
	return found


func test_scrapping_down_to_flagship_returns_and_reports() -> void:
	var state: GameState = _state(1)
	var other: int = -1
	for desc: FleetShip in SupplyRules.active(state):
		if desc.ship_uid != 2000:
			other = desc.ship_uid
	var asked: TextRef = ScrapShipFlow.question(
		state, state.ship(other), ShipRules.inventory(state, other)
	)
	var ctx: FlowContext = _ctx(
		state,
		[
			{"expect": "city.sidebar.scrap.ship", "choose": other},
			{"expect": "confirm:" + String(asked.id), "choose": 1},
		]
	)
	var result: FlowResult = await ScrapShipFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(SupplyRules.active(state).size(), 1, "只剩旗舰")
	assert_eq(scripted.remaining(), 0, "销毁后不再出只剩旗舰的选船表，直接回子菜单")
	var reported: Array[GameEvent] = _events(ctx, &"fleet.ship_scrapped")
	assert_eq(reported.size(), 1, "出一次“已销毁”短讯")
	assert_true(reported[0].data.has("name"))


func test_rations_report_only_when_changed() -> void:
	var state: GameState = _state(0)
	var ctx: FlowContext = _ctx(
		state,
		[
			{"expect": "city.sidebar.rations", "choose": RationFlow.SET_WATER + 80},
			{"expect": "city.sidebar.rations", "cancelled": true},
		]
	)
	await RationFlow.run(ctx)
	var reported: Array[GameEvent] = _events(ctx, &"fleet.rations_set")
	assert_eq(reported.size(), 1)
	var payload: Dictionary = reported[0].data
	var expected: Dictionary = {"water": 80, "food": state.party.food_percent}
	assert_eq(payload, expected)
	var quiet: FlowContext = _ctx(state, [{"expect": "city.sidebar.rations", "cancelled": true}])
	await RationFlow.run(quiet)
	assert_true(_events(quiet, &"fleet.rations_set").is_empty(), "没改动不出短讯")


func test_notice_cards_for_scrap_and_rations() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	var label: Callable = func(ref: TextRef) -> String: return text.format(ref).text
	var feed: NoticeFeed = NoticeFeed.new()
	var scrapped: GameEvent = GameEvent.new()
	scrapped.type = &"fleet.ship_scrapped"
	scrapped.data = {"name": "白鸥号"}
	var card: Dictionary = feed.content(null, label, scrapped)
	var title: String = card.get("title", "")
	var expected: String = label.call(TextRef.ui("notice.scrapped"))
	assert_eq(title, expected)
	var lines: Array = card.get("detail", [])
	var first: Array = lines[0]
	var ship_name: String = first[0]
	assert_eq(ship_name, "白鸥号")
	var rations: GameEvent = GameEvent.new()
	rations.type = &"fleet.rations_set"
	rations.data = {"water": 80, "food": 100}
	var ration_card: Dictionary = feed.content(null, label, rations)
	var detail: Array = ration_card.get("detail", [])
	var row: Array = detail[0]
	var shown: String = row[0]
	assert_string_contains(shown.replace(String.chr(0x2060), ""), "80")
