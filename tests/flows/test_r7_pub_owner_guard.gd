# 需求：REQ-M06-SERVICE、REQ-M09-TASKS   验收：ACC-M06-SERVICE、ACC-M09-TASKS、ACC-X-STAGED-CANCEL
# R7：同族真实Pub/Lodge任务与邀请服务所有权，三个入口批量向量。
extends GutTest


class GuardUi:
	extends FacilityInteraction
	var replace_owner: Callable
	var trigger: StringName
	var text_id: StringName
	var append_index: int = 0
	var changed: bool = false
	var counts_at_change: Array[int] = []

	func counts() -> Array[int]:
		return [menus.size(), texts.size(), questions.size(), appended.size(), pages.size()]

	func maybe_replace(kind: StringName, identifier: StringName = &"") -> void:
		if changed or kind != trigger:
			return
		if kind in [&"show", &"confirm"] and identifier != text_id:
			return
		if kind == &"append" and appended.size() != append_index:
			return
		changed = true
		counts_at_change = counts()
		replace_owner.call()

	func show_text(ref: TextRef) -> Choice:
		var answer: Choice = super.show_text(ref)
		maybe_replace(&"show", ref.id)
		return answer

	func confirm(ref: TextRef) -> Choice:
		var answer: Choice = super.confirm(ref)
		maybe_replace(&"confirm", ref.id)
		return answer

	func append_text(ref: TextRef) -> void:
		super.append_text(ref)
		maybe_replace(&"append", ref.id)

	func wait_continue(page: Array[TextRef]) -> Choice:
		var answer: Choice = super.wait_continue(page)
		maybe_replace(&"continue")
		return answer


var ui: GuardUi
var random: TestSequenceRng


func context(pub: bool, replace_service: bool, rolls: Array[int]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	var state: GameState = GameState.from_dict(data.initial_state())
	state.player.money = 2000
	state.party.item_ids.fill(-1)
	state.person(0).nation_id = 0
	state.person(0).luck = 30
	for person: Person in state.persons:
		person.fleet_interaction_eligible = false
	var person: Person = state.person(79)
	person.fleet_interaction_eligible = true
	person.pub_visible = pub
	person.fleet_link = Person.FleetLink.NONE
	person.port_id = 0
	state.items[80].rating_or_discovery = 7
	state.discoveries[7].discovered = false
	var events: EventBus = EventBus.new()
	ui = GuardUi.new()
	random = TestSequenceRng.new(rolls)
	state.rng.main = random
	var services: Services = Services.for_state(state, data, events, StoryService.new())
	var ctx: FlowContext = FlowContext.new(state, data, ui, events, services)
	ui.replace_owner = func() -> void:
		if replace_service:
			ctx.services.calendar = CalendarService.new(ctx.state)
		else:
			ctx.state.calendar = Calendar.from_dict(ctx.state.calendar.to_dict())
	return ctx


func set_task(ctx: FlowContext, mode: int) -> void:
	ctx.state.story.public_phase = mode
	var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
	bank.write("v6", mode)
	bank.write("v17", 79)
	bank.write("v18", 90 if mode == 11 else 1)
	bank.write("v19", 2)


func assert_stopped() -> void:
	assert_true(ui.changed, "必须实际到达指定等待并替换所有权")
	assert_eq(ui.counts(), ui.counts_at_change, "替换后不能重开菜单或追加后续交互")


func assert_task_vector(
	pub: bool, replace_service: bool, mode: int, trigger: StringName, code: int
) -> void:
	var rolls: Array[int] = []
	if mode == 5:
		rolls.append(30)
	var ctx: FlowContext = context(pub, replace_service, rolls)
	set_task(ctx, mode)
	ui.trigger = trigger
	ui.text_id = TaskUi.text(code).id
	# 原人物→Gossip：Pub动作1，Lodge动作0。余下确认仅地图路径使用。
	ui.choices = [Choice.answer(79), Choice.answer(1 if pub else 0), Choice.answer(1)]
	var bag: Array[int] = ctx.state.party.item_ids.duplicate()
	var story: Dictionary = ctx.state.story.to_dict()
	var owner: GameState = ctx.state
	var services: Services = ctx.services
	var calendar: CalendarService = ctx.services.calendar
	var clock: Calendar = ctx.state.calendar
	var result: FlowResult
	if pub:
		result = await PubMeetFlow.run(ctx, 0)
	else:
		result = await LodgeGossipFlow.run(ctx, 0)
	ui.replace_owner = Callable()
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_same(ctx.state, owner)
	assert_same(ctx.services, services)
	if replace_service:
		assert_same(ctx.state.calendar, clock, "此向量只替换CalendarService")
		assert_ne(ctx.services.calendar, calendar)
	else:
		assert_same(ctx.services.calendar, calendar)
		assert_ne(ctx.state.calendar, clock)
	assert_eq(ctx.state.player.money, 2000)
	assert_eq(ctx.state.party.item_ids, bag)
	assert_false(ctx.state.discoveries[7].discovered)
	assert_eq(ctx.state.story.to_dict(), story)
	var expected_bounds: Array[int] = []
	if mode == 5:
		expected_bounds.append(100)
	assert_eq(random.bounds, expected_bounds)
	assert_stopped()


## R7:OWNER01：真实Pub调用链不应将Task的LOAD转换成void后重开人物菜单。
func test_pub_task_clock_replacement_propagates_load_and_stops_interaction() -> void:
	await assert_task_vector(true, false, 11, &"show", 0x25c)
	await assert_task_vector(true, false, 11, &"confirm", 0x25d)
	await assert_task_vector(true, false, 11, &"show", 0x25e)
	await assert_task_vector(true, false, 5, &"show", 0x266)


## R7:OWNER02：原Calendar保留，仅日历服务换代仍在地图/收债提交前卸栈。
func test_task_calendar_service_replacement_prevents_commit() -> void:
	await assert_task_vector(false, true, 11, &"show", 0x25c)
	await assert_task_vector(false, true, 11, &"confirm", 0x25d)
	await assert_task_vector(false, true, 11, &"show", 0x25e)
	await assert_task_vector(false, true, 5, &"show", 0x266)


## R7:OWNER03：邀请三个片段及末等待的日历服务替换都不得写flag17或追加。
func test_invitation_calendar_service_replacement_prevents_flag_commit() -> void:
	for boundary: int in range(1, 5):
		var ctx: FlowContext = context(false, true, [])
		ctx.state.story.public_phase = 0
		var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
		bank.set_flag("flag_16", true)
		bank.set_flag("flag_17", false)
		bank.set_flag("flag_18", false)
		ui.trigger = &"continue" if boundary == 4 else &"append"
		# A3 酒-07（主导 11-19）：请客前老板先在对白框追加一句问份数，邀请片段的追加序号顺延一位。
		ui.append_index = boundary + 1
		ui.choices = [Choice.answer(1)]
		var clock: Calendar = ctx.state.calendar
		var services: Services = ctx.services
		var result: FlowResult = await PubTreatFlow.run(ctx, 0)
		ui.replace_owner = Callable()
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
		assert_same(ctx.services, services)
		assert_same(ctx.state.calendar, clock)
		assert_false(bank.flag("flag_17"))
		assert_eq(ctx.state.player.money, 1997, "仅保留邀请前已经支付的饮费")
		assert_eq(random.bounds, [0x3FFF, 7], "只有 2AFF1 随机脸：R(3FFFh)、7CB9 的 R(7)")
		assert_stopped()


## R7:OWNER04：聘用确认后clock/service换代，保留已抽R20/R3但不提交名册或工资。
func test_pub_hire_confirm_owner_replacement_prevents_recruitment() -> void:
	for replace_service: bool in [false, true]:
		var ctx: FlowContext = context(true, replace_service, [0, 0])
		ctx.state.party.person_ids.fill(-1)
		ctx.state.party.wages_tens.fill(0)
		var hero: Person = ctx.state.person(0)
		hero.leadership = 100
		hero.nav_level = 10
		hero.battle_level = 10
		var candidate: Person = ctx.state.person(79)
		candidate.post = Person.Post.UNEMPLOYED
		candidate.loyalty = 90
		candidate.leadership = 1
		candidate.nav_level = 1
		candidate.battle_level = 1
		ui.trigger = &"confirm"
		ui.text_id = &"ui:pub.confirm"
		ui.choices = [Choice.answer(79), Choice.answer(2), Choice.answer(1)]
		var roster: Array[int] = ctx.state.party.person_ids.duplicate()
		var wages: Array[int] = ctx.state.party.wages_tens.duplicate()
		var person_before: Dictionary = candidate.to_dict()
		var clock: Calendar = ctx.state.calendar
		var result: FlowResult = await PubMeetFlow.run(ctx, 0)
		ui.replace_owner = Callable()
		assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
		if replace_service:
			assert_same(ctx.state.calendar, clock)
		else:
			assert_ne(ctx.state.calendar, clock)
		assert_eq(ctx.state.party.person_ids, roster)
		assert_eq(ctx.state.party.wages_tens, wages)
		assert_eq(candidate.to_dict(), person_before)
		assert_eq(ctx.state.player.money, 2000)
		assert_eq(random.bounds, [20, 3], "合法的确认前资格和工资抽签保留，不重抽")
		var joined: int = 0
		for event: GameEvent in ctx.events.history():
			if event.type == &"fleet.person_joined":
				joined += 1
		assert_eq(joined, 0)
		assert_stopped()
