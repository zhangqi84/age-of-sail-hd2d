# 需求：REQ-M06-TRADE、REQ-M08-EXPLORE   验收：ACC-M06-TRADE、ACC-X-STAGED-CANCEL
# #320 测量仪器2EAA5与地图道具22F76：经 WorldService.run_items 生产入口。
extends GutTest

const CONCAT: String = "show_text:ui:item.concat"


func context(answers: Array[Dictionary], category: int) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var row: Dictionary = data.rows_for_test(&"items")[24]
	row["category"] = category
	state.party.item_ids.assign([24])
	for item: ItemState in state.items:
		if item.id == 24:
			item.rating_or_discovery = 2
	state.world.current_port_id = -1
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = 100
	fleet.world_y = 400
	var hero: Person = ctx.services.economy.hero()
	hero.skills.assign([])
	hero.national_command_modifier = false
	# 合成初态名册为空；放一名非主角人物进首槽（只测选择门，不走招募）。
	for person: Person in state.persons:
		if person.id != hero.id:
			state.party.person_ids[0] = person.id
			break
	state.rng.main.set_trace(true)
	return ctx


func use(answers: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = [
		{"expect": "item.pick", "choose": 0}, {"expect": "item.action", "choose": 1}
	]
	result.append_array(answers)
	result.append({"expect": "item.pick", "cancelled": true})
	return result


## 名册人物ID在建上下文后才知道：重建同序应答，只改第index项的选择值。
func rescript(ctx: FlowContext, index: int, value: int) -> void:
	var old: ScriptedInteraction = ctx.ui._interaction
	var answers: Array[Dictionary] = []
	for answer: Dictionary in old._answers:
		answers.append(answer.duplicate())
	answers[index]["choose"] = value
	ctx.ui = UiPort.new(ScriptedInteraction.new(answers, fail_test), ctx.rng)


func id(code: int) -> String:
	var identifier: String = ItemUseFlow.MEASURE_MESSAGES[code]
	return identifier


func say(code: int) -> Dictionary:
	return {"expect": "show_text:" + id(code)}


func run(ctx: FlowContext) -> FlowResult:
	var world: WorldService = ctx.services.world
	return await world.run_items(ctx)


func texts(ctx: FlowContext) -> Array[TextRef]:
	return (ctx.ui._interaction as ScriptedInteraction).texts


## 读数页两段：[纬度消息ID, 纬度, 经度消息ID, 经度]，统一成字符串便于比较。
func reading(ref: TextRef) -> PackedStringArray:
	var lat: TextRef = ref.args[0]
	var lon: TextRef = ref.args[1]
	return PackedStringArray([String(lat.id), str(lat.args[0]), String(lon.id), str(lon.args[0])])


func finish(ctx: FlowContext) -> void:
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)


## ACC-M06-TRADE-C15
func test_measure_in_port_only_says_use_on_ship() -> void:
	var ctx: FlowContext = context(use([say(756)]), 7)
	ctx.state.world.current_port_id = 0
	var before: Dictionary = ctx.state.to_dict()
	await run(ctx)
	finish(ctx)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M06-TRADE-C15
func test_surveying_hero_reads_quantized_position_without_random() -> void:
	var ctx: FlowContext = context(use([{"expect": CONCAT}]), 7)
	ctx.services.economy.hero().skills.assign(["survey"])
	await run(ctx)
	finish(ctx)
	# (100+1981)%2160=2081>1080→西经79→79/12*2=12；纬度240*8/114*2=32。
	assert_eq(reading(texts(ctx)[0]), PackedStringArray([id(126), "32", id(129), "12"]))
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M06-TRADE-C15
func test_surveying_mate_from_roster_reads_without_error() -> void:
	var ctx: FlowContext = context(
		use([say(757), {"expect": "item.measure.person", "choose": -1}, {"expect": CONCAT}]), 7
	)
	var mate: Person = RosterRules.members(ctx.state)[0]
	mate.skills.assign(["survey"])
	rescript(ctx, 3, mate.id)
	await run(ctx)
	finish(ctx)
	assert_eq(reading(texts(ctx)[1])[1], "32")
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M06-TRADE-C15
func test_wrong_mate_then_cancel_falls_back_to_hero_guess_with_r100() -> void:
	var ctx: FlowContext = context(
		use(
			[
				say(757),
				{"expect": "item.measure.person", "choose": -1},
				say(755),
				{"expect": "item.measure.person", "cancelled": true},
				{"expect": CONCAT},
				{"expect": CONCAT}
			]
		),
		7
	)
	for person: Person in RosterRules.members(ctx.state):
		person.skills.assign([])
	var mate: Person = RosterRules.members(ctx.state)[0]
	rescript(ctx, 3, mate.id)
	await run(ctx)
	finish(ctx)
	var guess: TextRef = texts(ctx)[2]
	var first: TextRef = guess.args[0]
	var second: TextRef = guess.args[1]
	assert_eq(String(first.id), id(759))
	assert_eq(String(second.id), id(761))
	var trace: Array[RngTraceEntry] = ctx.rng.main.trace()
	assert_eq(trace.size(), 1)
	assert_eq(trace[0].tag, &"world.item.measure_error")
	var values: PackedStringArray = reading(texts(ctx)[3])
	assert_eq(values[1], str(32 + trace[0].value + 1))
	assert_eq(values[3], str(12 + trace[0].value + 1))


## ACC-M06-TRADE-C15
func test_map_item_emits_fragment_and_waits_without_writes() -> void:
	var ctx: FlowContext = context(use([{"expect": "continue"}]), 12)
	var site: DiscoveryDef = ctx.data.discovery(2)
	for item: ItemState in ctx.state.items:
		if item.id == 24:
			item.rating_or_discovery = 2
	var before: Dictionary = ctx.state.to_dict()
	await run(ctx)
	var seen: Array[Dictionary] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"world.map_fragment":
			seen.append(event.data)
	finish(ctx)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(seen.size(), 1)
	var origin: Vector2i = ItemUseRules.map_fragment_origin(Vector2i(site.world_x, site.world_y))
	var payload: Dictionary = seen[0]
	var site_id: int = payload["site_id"]
	var column: int = payload["column"]
	var row: int = payload["row"]
	assert_eq(site_id, site.id)
	assert_eq(column, origin.x)
	assert_eq(row, origin.y)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M06-TRADE-C15
func test_fragment_origin_wraps_column_and_keeps_top_row() -> void:
	assert_eq(ItemUseRules.map_fragment_origin(Vector2i(5, 5)), Vector2i(89, 0))
	assert_eq(ItemUseRules.map_fragment_origin(Vector2i(30, 30)), Vector2i(0, 0))
	assert_eq(ItemUseRules.map_fragment_origin(Vector2i(60, 60)), Vector2i(2, 2))
