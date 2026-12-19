# 需求：REQ-M05-CITY   验收：ACC-M05-CITY
extends GutTest

const WalkInput = preload("res://tests/support/city_walk_fixture_input.gd")


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var input: WalkInput = WalkInput.new(answers, fail_test)
	var ctx: FlowContext = FlowContext.new(
		GameState.from_dict(SyntheticData.state_dict()),
		GameData.load_from(SyntheticData.write_package()),
		input,
		EventBus.new(),
		Services.new()
	)
	input.bind_context(ctx)
	return ctx


## ACC-M05-CITY-C16
func test_all_prompt_ids_match_original_index() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/city/prompt_index.json")
	)
	for row: Dictionary in oracle["texts"]:
		var expected: String = row["text_id"]
		var mid: int = row["message_id"]
		assert_eq(String(CityText.message(mid).id), expected)


## ACC-M05-CITY-C16
func test_basic_selector_ports_dates_and_two_message_order() -> void:
	var ctx: FlowContext = context()
	for port: int in [0, 99, 100, 129]:
		var messages: Array[TextRef] = CityPromptFlow.messages(ctx, port, 1)
		assert_eq(messages[0].id, CityText.message(642 + port).id)
		messages = CityPromptFlow.messages(ctx, port, 6)
		assert_eq(messages[0].id, CityText.message(619 + port % 3).id)
	for day: int in [0, 1, 9, 10, 29]:
		ctx.state.calendar.day = day
		assert_eq(CityPromptFlow.messages(ctx, 0, 2)[0].id, CityText.message(630 + day % 10).id)
	var port_state: PortState = NationDomain.port(ctx.state, 0)
	port_state.specialty_goods_id = -1
	var pair: Array[TextRef] = CityPromptFlow.messages(ctx, 0, 8)
	assert_eq(pair.size(), 2)
	assert_eq(pair[0].id, CityText.message(616).id)
	assert_eq(pair[1].id, CityText.message(618).id)
	port_state.specialty_goods_id = 0
	pair = CityPromptFlow.messages(ctx, 0, 8)
	assert_eq(pair[1].id, CityText.message(617).id)
	var goods: TextRef = pair[1].args[0]
	assert_eq(goods.id, ctx.data.goods(0).name.id)
	assert_eq(CityPromptFlow.messages(ctx, 100, 8).size(), 1, "no fabricated economic record")


## ACC-M05-CITY-C16
func test_ship_stock_uses_instance_slot_not_type_and_empty_is_641() -> void:
	var ctx: FlowContext = context()
	var stock: UsedShipStock = UsedShipStock.new()
	stock.id = 0
	stock.ship_type_ids = [-1, 3, 4, -1, -1]
	ctx.state.used_ship_stock = [stock]
	var ship: Ship = ctx.state.ships[0]
	ship.slot = 43
	ship.custom_name = "instance-name"
	var message: TextRef = CityPromptFlow.messages(ctx, 0, 3)[0]
	assert_eq(message.id, CityText.message(640).id)
	var name: String = message.args[0]
	assert_eq(name, "instance-name")
	stock.ship_type_ids.fill(-1)
	assert_eq(CityPromptFlow.messages(ctx, 0, 3)[0].id, CityText.message(641).id)


## ACC-M05-CITY-C16
func test_port_description_gates_and_current_person_nation() -> void:
	var ctx: FlowContext = context()
	var location: PortLocation = NationDomain.location(ctx.state, 1)
	location.nation_id = 2
	location.custom_name = "port-name"
	for nation: NationState in ctx.state.nations:
		nation.capital_port_id = 0
	assert_eq(CityPromptFlow.messages(ctx, 100, 5)[0].id, CityText.message(578).id)
	var nation0: NationState = NationDomain.nation(ctx.state, 0)
	nation0.capital_port_id = 1
	var capital: TextRef = CityPromptFlow.messages(ctx, 1, 5)[0]
	assert_eq(capital.id, CityText.message(579).id, "all nations checked before pirate gate")
	var nation_name: TextRef = capital.args[0]
	var expected: TextRef = CombatText.nation(2)
	assert_eq(nation_name.id, expected.id)
	nation0.capital_port_id = 0
	location.nation_id = 6
	assert_eq(CityPromptFlow.messages(ctx, 1, 5)[0].id, CityText.message(581).id)
	location.nation_id = 2
	var plain: TextRef = CityPromptFlow.messages(ctx, 1, 5)[0]
	assert_eq(plain.id, CityText.message(580).id)
	var qualifier: TextRef = plain.args[1]
	assert_eq(qualifier.id, &"dos-zh:MAIN.EXE:byte:00048403")
	location.colonial_label = true
	qualifier = CityPromptFlow.messages(ctx, 1, 5)[0].args[1]
	assert_eq(qualifier.id, &"dos-zh:MAIN.EXE:byte:00045E5C")
	ctx.state.person(ctx.state.player.hero_id).nation_id = 4
	var hero_name: TextRef = CityPromptFlow.messages(ctx, 1, 7)[0].args[0]
	expected = CombatText.nation(4)
	assert_eq(hero_name.id, expected.id)


## ACC-M05-CITY-C21
func test_hint_exit_does_not_move_or_update_random() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 0},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:000047FE"},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	ctx.state.calendar.tick = 12
	var walk: CityWalkState = CityWalkState.new()
	walk.port_id = 0
	walk.map = CityMapDef.new()
	walk.map.tiles.resize(96 * 96)
	walk.relative = Vector2i(10, 10)
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = Vector2i(10, 9)
	walk.actors = [actor]
	var before: int = ctx.rng.main.seed_state
	await CityWalkFlow.new().run(ctx, walk)
	assert_eq(walk.position(), Vector2i(10, 10))
	assert_eq(ctx.rng.main.seed_state, before)
	assert_eq(walk.prompt_counter, 0)


class LoadingUi:
	extends ScriptedInteraction
	var ctx: FlowContext

	func city_input() -> CityCommand:
		ctx.state = GameState.from_dict(SyntheticData.state_dict())
		return CityCommand.new()


## ACC-M05-CITY-C21、ACC-M05-SEAMS-C01
func test_load_during_input_interrupts_without_random_or_actor_update() -> void:
	var ctx: FlowContext = context()
	var ui: LoadingUi = LoadingUi.new([], fail_test)
	ui.ctx = ctx
	ctx.ui = UiPort.new(ui, ctx.rng)
	var walk: CityWalkState = CityWalkState.new()
	var before: int = ctx.rng.main.seed_state
	var result: CityExit = await CityWalkFlow.new().run(ctx, walk)
	assert_eq(result.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ctx.rng.main.seed_state, before)
	ui.ctx = null


## RC-149 / DEC-MODERNIZE：奥斯曼港口的路人问候改为土耳其语现代文案，其他国家仍用原文 623+国家号。
func test_ottoman_greeting_is_modernized_others_keep_original() -> void:
	var ctx: FlowContext = context()
	var location: PortLocation = NationDomain.location(ctx.state, 0)
	for nation: int in 7:
		location.nation_id = nation
		var greeting: TextRef = CityPromptFlow.messages(ctx, 0, 4)[0]
		if 623 + nation == CityPromptFlow.OTTOMAN_GREETING:
			assert_eq(greeting.id, &"ui:city.greeting.ottoman")
		else:
			assert_eq(greeting.id, CityText.message(623 + nation).id)


## RC-072 / DEC-MODERNIZE：城里人物的提示台词挂名牌：台词本身不动，出台词前发 city.prompt_speaker 给称呼，
## 出完再发空称呼收起；路人写“路人”，站位人物按类型，狗不挂。
func test_rc072_prompt_speaker_names() -> void:
	var walk: CityWalkState = CityWalkState.new()
	assert_null(CityPromptFlow.speaker(walk), "没有提示人物时不挂名牌")
	walk.prompt_slot = 2
	assert_eq(CityPromptFlow.speaker(walk).id, &"ui:city.speaker.passerby")
	var expected: Dictionary[int, StringName] = {
		0: &"ui:city.speaker.boy", 2: &"ui:city.speaker.guard", 3: &"ui:city.speaker.elder"
	}
	for type: int in 4:
		walk.prompt_slot = 4 + type
		walk.prompt_type = type
		var who: TextRef = CityPromptFlow.speaker(walk)
		if type == 1:
			assert_true(who == null, "狗的“汪汪！”不挂名牌")
		else:
			assert_eq(who.id, expected[type])


## RC-072：撞到路人时先发说话人事件，台词照原样，出完收起名牌。
func test_rc072_prompt_emits_speaker_around_unchanged_lines() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "city_input", "action": "move", "choose": 0},
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:000047FE"},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var seen: Array[TextRef] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"city.prompt_speaker":
				var who: TextRef = null
				if event.data["name"] is TextRef:
					who = event.data["name"]
				seen.append(who)
	)
	ctx.state.calendar.tick = 12
	var walk: CityWalkState = CityWalkState.new()
	walk.port_id = 0
	walk.map = CityMapDef.new()
	walk.map.tiles.resize(96 * 96)
	walk.relative = Vector2i(10, 10)
	var actor: CityActor = CityActor.new()
	actor.slot = 0
	actor.position = Vector2i(10, 9)
	walk.actors = [actor]
	await CityWalkFlow.new().run(ctx, walk)
	assert_eq(seen.size(), 2, "出台词前一次、出完一次")
	assert_eq(seen[0].id, &"ui:city.speaker.passerby")
	assert_true(seen[1] == null, "出完收起名牌")


## DEC-CITY-ACTOR-1X1-DOOR-CLEARANCE：城内跨过拂晓（如旅馆过夜返街，daylight 由假转真）时，
## 在首帧等待输入前同步清离门前 2 格内的 0..3 号漫步路人。
func test_dawn_transition_clears_door_zones_before_first_day_input() -> void:
	var ctx: FlowContext = context([{"expect": "city_input", "stop_walk": true}])
	ctx.state.calendar.tick = 16
	var map: CityMapDef = CityMapDef.new()
	map.tiles.resize(96 * 96)
	map.tiles.fill(0)
	map.collision_meta = [0, 10, 20, 30]
	for id: int in 12:
		map.doors.append({"building_id": id, "x": 20 + id * 6, "y": 20})
	map.doors[3]["x"] = 30
	map.doors[3]["y"] = 30
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	walk.daylight = false
	walk.actors = CityActorRules.initial_actors(map)
	await CityWalkFlow.new().run(ctx, walk)
	assert_true(walk.daylight, "拂晓返回街面已转为白天")
	for slot: int in 4:
		assert_gt(
			CityActorRules.nearest_door_distance(map, walk.actors[slot].position),
			CityActorRules.DOOR_KEEP_OUT_RADIUS,
			"跨拂晓后槽 %d 不滞留门前 2 格内" % slot
		)
