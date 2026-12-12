# 需求：REQ-M07-PEOPLE   验收：ACC-M07-PEOPLE、ACC-M07-CONDITION
# 期望值按 exports/people-fleet/dos-v1/effective-contracts.json 的
# MOD07-A:harbor-departure 与 MOD07:C:DOS-EN:RULE:loyalty-consumer 手算。
extends GutTest

const DAY_TICK: int = 30  # 19..53之间：不抽前段演员R3。
const STAY: String = "show_text:dos-zh:MESSAGE.DAT:byte:000059DF"
const ASK_KEEP: String = "confirm:dos-zh:MESSAGE.DAT:byte:000059F4"
const SELF_ASK: String = "confirm:dos-zh:MESSAGE.DAT:byte:00005A05"
const RAISE: String = "confirm:dos-zh:MESSAGE.DAT:byte:00005A1A"

var scripted: RecordingInteraction


class RecordingInteraction:
	extends ScriptedInteraction
	var questions: Array[TextRef] = []

	func confirm(question: TextRef) -> Choice:
		questions.append(question)
		return await super.confirm(question)


func context(answers: Array[Dictionary], tick: int = DAY_TICK) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.party.person_ids.fill(-1)
	state.party.wages_tens.fill(0)
	state.calendar.tick = tick
	state.world.current_port_id = data.id_of(&"original:port:7")
	var events: EventBus = EventBus.new()
	scripted = RecordingInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


func mate(
	ctx: FlowContext,
	identity: int,
	slot: int,
	loyalty: int,
	wage: int,
	personality: int = 0,
	post: Person.Post = Person.Post.UNASSIGNED
) -> Person:
	var person: Person = ctx.state.person(identity)
	person.loyalty = loyalty
	person.affinity_group = personality
	person.post = post
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = ctx.state.player_fleet().uid
	ctx.state.party.person_ids[slot] = identity
	ctx.state.party.wages_tens[slot] = wage
	return person


func regular_port(ctx: FlowContext) -> int:
	return ctx.data.id_of(&"original:port:7")


## ACC-M07-PEOPLE-C31
## ACC-M07-CONDITION-C21
func test_loyalty_threshold_29_rolls_30_does_not() -> void:
	var ctx: FlowContext = context([])
	mate(ctx, 1, 0, 30, 5)
	mate(ctx, 2, 1, 29, 5, 1)
	var rng: TestSequenceRng = TestSequenceRng.new([1])
	ctx.rng.main = rng
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await HarborDepartureFlow.run(ctx, regular_port(ctx))
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(rng.bounds, [3], "忠诚30不抽；29抽R(4-1)")
	assert_eq(rng.tags, [&"harbor.departure.personality"])
	assert_eq(ctx.state.to_dict(), before, "随机非0不询问、不写入")
	assert_eq(scripted.remaining(), 0)


## ACC-M07-PEOPLE-C31
## ACC-M07-CONDITION-C21
func test_personality_low_bits_select_bound_in_roster_order() -> void:
	var ctx: FlowContext = context([])
	# 性格低两位0..3，高位不参与；工资19使所有人在随机后被工资门滤掉。
	mate(ctx, 4, 0, 0, 19, 0)
	mate(ctx, 5, 2, 0, 19, 1)
	mate(ctx, 6, 3, 0, 19, 2)
	mate(ctx, 7, 9, 0, 19, 3)
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0, 0, 0])
	ctx.rng.main = rng
	await HarborDepartureFlow.run(ctx, regular_port(ctx))
	assert_eq(rng.bounds, [4, 3, 2, 1], "R(4-(性格&3))，候选按名册槽升序")
	assert_eq(scripted.remaining(), 0, "工资19即使忠诚0也跳过")
	assert_eq(ctx.state.party.wages_tens[0], 19)
	assert_eq(ctx.state.person(4).loyalty, 0)


## ACC-M07-PEOPLE-C31
func test_wage_18_asks_and_both_yes_raise_one_step_and_set_loyalty_30() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": STAY},
			{"expect": ASK_KEEP, "choose": 1},
			{"expect": RAISE, "choose": 1},
		]
	)
	var first_mate: Person = mate(ctx, 3, 0, 80, 5, 0, Person.Post.FIRST_MATE)
	var leaving: Person = mate(ctx, 8, 4, 12, 18, 2)
	mate(ctx, 9, 5, 12, 19, 2)
	var rng: TestSequenceRng = TestSequenceRng.new([0, 0])
	ctx.rng.main = rng
	await HarborDepartureFlow.run(ctx, regular_port(ctx))
	assert_eq(rng.bounds, [2, 2], "第二人工资19仍先抽随机")
	assert_eq(scripted.remaining(), 0)
	assert_eq(ctx.state.party.wages_tens[4], 19, "工资字节+1")
	assert_eq(leaving.loyalty, 30)
	assert_eq(ctx.state.party.person_ids[4], 8)
	assert_eq(leaving.post, Person.Post.UNASSIGNED)
	assert_eq(ctx.state.party.wages_tens[5], 19)
	assert_eq(ctx.state.person(9).loyalty, 12)
	assert_eq(first_mate.loyalty, 80)
	# 799由大副发言，参数是候选人首名；801报价=(18+1)*10。
	var name: TextRef = scripted.questions[0].args[0]
	assert_eq(String(name.id), leaving.first_name_text_id)
	assert_eq(scripted.questions[1].args, [190])
	# A3 码-01：加薪一步带金额卡（现薪 180 → 新薪 190），挽留问句不带卡。
	# confirm_cards 依次记下每次对白与确认带的卡：留港对白、挽留问句都不带卡，加薪带金额卡。
	assert_eq(scripted.confirm_cards.size(), 3)
	assert_null(scripted.confirm_cards[1])
	var card: ConfirmCardSpec = scripted.confirm_cards[2]
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION, "问句卡，左放伙伴头像")
	assert_eq(card.badge_person, leaving)
	assert_eq(card.footnote.args, [180, 190], "现薪 → 新薪")
	assert_eq(card.ask, scripted.questions[1], "正文是原台词")
	var speaker: TextRef = card.title_text
	assert_not_null(speaker, "标题写伙伴名")


## ACC-M07-PEOPLE-C31
func test_first_refusal_dismisses_without_raise_prompt() -> void:
	for answer: Dictionary in [{"choose": 0}, {"cancelled": true}]:
		# 唯一名册成员duty6即是发言者，所以问句是800。
		var first: Dictionary = {"expect": SELF_ASK}
		first.merge(answer)
		var ctx: FlowContext = context([{"expect": STAY}, first])
		var person: Person = mate(ctx, 8, 6, 0, 3, 0)
		ctx.rng.main = TestSequenceRng.new([0])
		var result: FlowResult = await HarborDepartureFlow.run(ctx, regular_port(ctx))
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(scripted.remaining(), 0, "Esc按否，不进入第二次确认")
		assert_eq(ctx.state.party.person_ids[6], -1)
		assert_eq(ctx.state.party.wages_tens[6], 0)
		assert_eq(person.post, Person.Post.UNEMPLOYED)
		assert_eq(person.fleet_link, Person.FleetLink.NONE)
		assert_eq(person.fleet_uid, -1)
		assert_eq(person.port_id, ctx.state.world.current_port_id)
		assert_eq(person.loyalty, 0, "解雇不改忠诚")


## ACC-M07-PEOPLE-C31
func test_second_refusal_dismisses_and_keeps_old_wage_out_of_roster() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": STAY},
			{"expect": SELF_ASK, "choose": 1},
			{"expect": RAISE, "choose": 0},
		]
	)
	# 候选人本人就是发言者（唯一的大副）时用800，不带参数。
	var person: Person = mate(ctx, 8, 0, 29, 0, 3, Person.Post.FIRST_MATE)
	var left: Array[int] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"fleet.person_left":
				var id: int = event.data.get("id", -1)
				left.append(id)
	)
	var rng: TestSequenceRng = TestSequenceRng.new([0])
	ctx.rng.main = rng
	await HarborDepartureFlow.run(ctx, regular_port(ctx))
	assert_eq(rng.bounds, [1], "性格3：R(1)")
	assert_eq(scripted.remaining(), 0)
	assert_eq(scripted.questions[1].args, [10], "工资0报价10")
	assert_eq(ctx.state.party.person_ids[0], -1)
	assert_eq(left, [8], "离队发 fleet.person_left（短讯“离开了船队”）")
	assert_eq(person.post, Person.Post.UNEMPLOYED)
	assert_eq(person.loyalty, 29)


## ACC-M07-PEOPLE-C31
func test_duplicate_roster_slots_are_asked_again_after_dismissal() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": STAY},
			{"expect": SELF_ASK, "choose": 0},
			{"expect": STAY},
			{"expect": ASK_KEEP, "choose": 1},
			{"expect": RAISE, "choose": 1},
		]
	)
	mate(ctx, 8, 2, 10, 4, 0)
	# 第一次询问时8自己是duty6发言者（800）；解雇后8变duty0，第二次由槽9的人发言（799）。
	mate(ctx, 20, 9, 90, 0, 0, Person.Post.ADMIRAL)
	ctx.state.party.person_ids[5] = 8
	ctx.state.party.wages_tens[5] = 7
	# 候选表含两个8：第一次已劝留到30，第二次在忠诚门前跳过。
	var rng: TestSequenceRng = TestSequenceRng.new([0])
	ctx.rng.main = rng
	await HarborDepartureFlow.run(ctx, regular_port(ctx))
	assert_eq(rng.bounds, [4])
	assert_eq(scripted.remaining(), 0)
	assert_eq(ctx.state.party.person_ids[2], -1, "解雇只移除第一个同ID槽")
	assert_eq(ctx.state.party.person_ids[5], 8)
	assert_eq(ctx.state.party.wages_tens[5], 8)
	assert_eq(ctx.state.person(8).loyalty, 30)
	assert_eq(scripted.questions[2].args, [80])


## ACC-M07-PEOPLE-C31
## ACC-M07-CONDITION-C21
func test_no_candidates_draws_nothing_and_hero_captain_and_captains_excluded() -> void:
	var ctx: FlowContext = context([])
	mate(ctx, 3, 0, 0, 0, 0, Person.Post.CAPTAIN)
	mate(ctx, 4, 1, 0, 0, 0, Person.Post.ADMIRAL)
	ctx.state.person(ctx.state.player.hero_id).loyalty = 0
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var before: Dictionary = ctx.state.to_dict()
	assert_eq(RosterRules.auto_captain_candidates(ctx.state), [] as Array[int])
	await HarborDepartureFlow.run(ctx, regular_port(ctx))
	assert_eq(rng.bounds, [], "duty<=2与任船长的主角不入候选")
	assert_eq(ctx.state.to_dict(), before)


## ACC-M07-PEOPLE-C31
func test_hero_without_ship_is_first_candidate_and_only_rolls() -> void:
	var ctx: FlowContext = context([])
	ShipRules.inventory(ctx.state, 2000).captain_id = -1
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	hero.loyalty = 0
	hero.affinity_group = 1
	mate(ctx, 8, 0, 0, 0, 2)
	assert_eq(RosterRules.auto_captain_candidates(ctx.state), [hero.id, 8] as Array[int])
	var rng: TestSequenceRng = TestSequenceRng.new([0, 1])
	ctx.rng.main = rng
	await HarborDepartureFlow.run(ctx, regular_port(ctx))
	assert_eq(rng.bounds, [3, 2], "主角先抽；不在名册所以不询问")
	assert_eq(scripted.remaining(), 0)


## ACC-M07-CONDITION-C21
func test_night_actor_r3_precedes_departure_roll_and_day_skips_it() -> void:
	for tick: int in [0, 18, 19, 53, 54, 71]:
		var ctx: FlowContext = context([], tick)
		mate(ctx, 8, 0, 0, 0, 0)
		# 两次都给1：R3非0不做演员初始化，R(4)非0不询问。
		var rng: TestSequenceRng = TestSequenceRng.new([1, 1])
		ctx.rng.main = rng
		await HarborDepartureFlow.run(ctx, regular_port(ctx))
		if tick <= 18 or tick >= 54:
			assert_eq(rng.bounds, [3, 4], "tick%d：R3在R(4-P)之前" % tick)
			assert_eq(rng.tags, [&"harbor.entry.actor_gate", &"harbor.departure.personality"])
		else:
			assert_eq(rng.bounds, [4], "tick%d：白天不抽R3" % tick)


## ACC-M07-PEOPLE-C31
func test_supply_port_skips_whole_prefix() -> void:
	var ctx: FlowContext = context([], 0)
	mate(ctx, 8, 0, 0, 0, 0)
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	await HarborDepartureFlow.run(ctx, ctx.data.id_of(&"original:port:100"))
	assert_eq(rng.bounds, [])


## ACC-M07-PEOPLE-C31
func test_harbor_facility_runs_departure_before_menu() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": STAY},
			{"expect": SELF_ASK, "choose": 0},
			{"expect": "facility.harbor", "cancelled": true},
		]
	)
	mate(ctx, 8, 0, 0, 0, 0)
	ctx.rng.main = TestSequenceRng.new([0])
	var result: FlowResult = await FacilityMenuFlow.run(ctx, &"harbor", regular_port(ctx))
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(scripted.remaining(), 0)
	assert_eq(ctx.state.party.person_ids[0], -1)


## ACC-M07-PEOPLE-C31
func test_spokesman_order_and_fallback() -> void:
	var ctx: FlowContext = context([])
	assert_eq(RosterRules.spokesman(ctx.state), -1, "空名册无发言者")
	mate(ctx, 10, 1, 50, 0, 0, Person.Post.ADMIRAL)
	mate(ctx, 11, 4, 50, 0, 0, Person.Post.UNEMPLOYED)
	assert_eq(RosterRules.spokesman(ctx.state), 11, "无3/4/5/2/6岗位取最后一个非空槽")
	mate(ctx, 16, 5, 50, 0, 0, Person.Post.UNASSIGNED)
	mate(ctx, 17, 0, 50, 0, 0, Person.Post.UNASSIGNED)
	assert_eq(RosterRules.spokesman(ctx.state), 17, "同岗位取名册首个")
	mate(ctx, 12, 6, 50, 0, 0, Person.Post.CAPTAIN)
	assert_eq(RosterRules.spokesman(ctx.state), 12)
	mate(ctx, 13, 7, 50, 0, 0, Person.Post.CHIEF_NAVIGATOR)
	assert_eq(RosterRules.spokesman(ctx.state), 13)
	mate(ctx, 14, 8, 50, 0, 0, Person.Post.ACCOUNTANT)
	assert_eq(RosterRules.spokesman(ctx.state), 14)
	mate(ctx, 15, 9, 50, 0, 0, Person.Post.FIRST_MATE)
	assert_eq(RosterRules.spokesman(ctx.state), 15)


## 缺口 #12：夜间 R3 抽中 0、港口控制国封锁主角国时，港务所门口的守卫撤回门边；抽不中不动。
func test_night_gate_withdraws_blockade_guards_only_when_roll_is_zero() -> void:
	for roll: int in [0, 1]:
		var ctx: FlowContext = context([], 60)
		var port: int = regular_port(ctx)
		var location: PortLocation = NationDomain.location(ctx.state, port)
		location.nation_id = 1
		ctx.state.person(ctx.state.player.hero_id).nation_id = 0
		var nation: NationState = NationDomain.nation(ctx.state, 1)
		nation.blockaded[0] = true
		var map: CityMapDef = CityMapDef.new()
		map.tiles.resize(96 * 96)
		map.tiles.fill(0)
		map.collision_meta = [0, 10, 20, 30]
		for id: int in 12:
			map.doors.append({"building_id": id, "x": 20 + id * 4, "y": 20})
		var walk: CityWalkState = CityWalkRules.enter(map, port)
		walk.actors = CityActorRules.initial_actors(walk.map, true)
		ctx.services.city._walk = walk
		ctx.rng.main = TestSequenceRng.new([roll])
		await HarborDepartureFlow.run(ctx, port)
		var regular: Array[CityActor] = CityActorRules.initial_actors(walk.map)
		var guarded: Array[CityActor] = CityActorRules.initial_actors(walk.map, true)
		var expected: Array[CityActor] = regular if roll == 0 else guarded
		for slot: int in range(4, 8):
			assert_eq(
				walk.actors[slot].position, expected[slot].position, "roll %d 槽 %d" % [roll, slot]
			)
