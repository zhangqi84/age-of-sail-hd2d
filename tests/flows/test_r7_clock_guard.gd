# 需求：REQ-M06-SERVICE、REQ-M09-TASKS   验收：ACC-M06-SERVICE、ACC-M09-TASKS、ACC-X-STAGED-CANCEL
# R7时钟替换回归；真实Lodge/Gossip/任务与请客/邀请调用链，不改原规则期望。
extends GutTest


class ClockInteraction:
	extends FacilityInteraction
	var change_clock: Callable
	var trigger: StringName
	var trigger_text: StringName
	var trigger_append: int = 0
	var replaced: bool = false
	var texts_at_swap: int = 0
	var questions_at_swap: int = 0
	var appended_at_swap: int = 0
	var pages_at_swap: int = 0

	func _maybe_replace(kind: StringName, id: StringName = &"") -> void:
		if replaced or kind != trigger:
			return
		if kind in [&"show", &"confirm"] and id != trigger_text:
			return
		if kind == &"append" and appended.size() != trigger_append:
			return
		replaced = true
		texts_at_swap = texts.size()
		questions_at_swap = questions.size()
		appended_at_swap = appended.size()
		pages_at_swap = pages.size()
		change_clock.call()

	func show_text(ref: TextRef) -> Choice:
		var answer: Choice = super.show_text(ref)
		_maybe_replace(&"show", ref.id)
		return answer

	func confirm(ref: TextRef) -> Choice:
		var answer: Choice = super.confirm(ref)
		_maybe_replace(&"confirm", ref.id)
		return answer

	func append_text(ref: TextRef) -> void:
		super.append_text(ref)
		_maybe_replace(&"append", ref.id)

	func wait_continue(page: Array[TextRef]) -> Choice:
		var answer: Choice = super.wait_continue(page)
		_maybe_replace(&"continue")
		return answer


var ui: ClockInteraction
var random: TestSequenceRng


func context(rolls: Array[int] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	var state: GameState = GameState.from_dict(data.initial_state())
	state.port(0).drink_selector = 0
	state.port(0).commerce = 500
	state.party.item_ids.fill(-1)
	state.player.money = 2000
	state.person(0).nation_id = 0
	state.person(0).luck = 30
	for person: Person in state.persons:
		person.fleet_interaction_eligible = false
	var target: Person = state.person(79)
	target.fleet_interaction_eligible = true
	target.pub_visible = false
	target.fleet_link = Person.FleetLink.NONE
	target.port_id = 0
	state.items[80].rating_or_discovery = 7
	state.discoveries[7].discovered = false
	var events: EventBus = EventBus.new()
	ui = ClockInteraction.new()
	random = TestSequenceRng.new(rolls)
	state.rng.main = random
	var services: Services = Services.for_state(state, data, events, StoryService.new())
	var ctx: FlowContext = FlowContext.new(state, data, ui, events, services)
	ui.change_clock = func() -> void:
		ctx.state.calendar = Calendar.from_dict(ctx.state.calendar.to_dict())
	return ctx


func task(ctx: FlowContext, mode: int, item: int) -> void:
	ctx.state.story.public_phase = mode
	var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
	bank.write(&"v6", mode)
	bank.write(&"v17", 79)
	bank.write(&"v18", item)
	bank.write(&"v19", 2)


func assert_no_later_interaction() -> void:
	assert_true(ui.replaced, "必须实际到达目标await并替换Calendar")
	assert_eq(ui.texts.size(), ui.texts_at_swap, "替换之后不能追加消息")
	assert_eq(ui.questions.size(), ui.questions_at_swap, "替换之后不能再确认")
	assert_eq(ui.appended.size(), ui.appended_at_swap, "替换之后不能追加邀请片段")
	assert_eq(ui.pages.size(), ui.pages_at_swap, "替换之后不能再等邀请页")


func assert_map_clock_guard(kind: StringName, code: int) -> void:
	var ctx: FlowContext = context()
	task(ctx, 11, 90)
	ui.trigger = kind
	ui.trigger_text = TaskUi.text(code).id
	# 真实Lodge人物→Meet，随后原生地图确认。
	ui.choices = [Choice.answer(79), Choice.answer(0), Choice.answer(1)]
	var bag: Array[int] = ctx.state.party.item_ids.duplicate()
	var story: Dictionary = ctx.state.story.to_dict()
	var services: Services = ctx.services
	var clock: Calendar = ctx.state.calendar
	var result: FlowResult = await LodgeGossipFlow.run(ctx, 0)
	ui.change_clock = Callable()
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_same(ctx.services, services, "只替换clock，不替换Services")
	assert_ne(ctx.state.calendar, clock)
	assert_eq(ctx.state.party.item_ids, bag, "时钟失效不得新增地图")
	assert_eq(ctx.state.player.money, 2000)
	assert_false(ctx.state.discoveries[7].discovered)
	assert_eq(ctx.state.story.to_dict(), story)
	assert_eq(random.bounds, [])
	assert_no_later_interaction()


## R7:CLOCK01：地图报价消息等待后clock替换，不得继续到确认或成交。
func test_lodge_map_offer_clock_replacement_stops_before_confirm() -> void:
	await assert_map_clock_guard(&"show", 0x25c)


## R7:CLOCK02：真实Lodge/Gossip买图确认等待后clock替换，不得占袋槽/付款。
func test_lodge_map_confirm_clock_replacement_stops_before_commit() -> void:
	await assert_map_clock_guard(&"confirm", 0x25d)


## R7:CLOCK03：成交消息在写袋槽前；等待失效仍须保地图/现金/发现flags。
func test_lodge_map_commit_message_clock_replacement_preserves_state() -> void:
	await assert_map_clock_guard(&"show", 0x25e)


## R7:CLOCK04：收债末消息后失效，已有R100保留，不再付本金或清V18。
func test_lodge_debt_final_message_clock_replacement_keeps_principal_and_v18() -> void:
	var ctx: FlowContext = context([30])
	task(ctx, 5, 1)
	ui.trigger = &"show"
	ui.trigger_text = TaskUi.text(0x266).id
	ui.choices = [Choice.answer(79), Choice.answer(0)]
	var bag: Array[int] = ctx.state.party.item_ids.duplicate()
	var story: Dictionary = ctx.state.story.to_dict()
	var result: FlowResult = await LodgeGossipFlow.run(ctx, 0)
	ui.change_clock = Callable()
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ctx.state.player.money, 2000)
	assert_eq(ctx.state.party.item_ids, bag)
	assert_eq(ctx.state.story.to_dict(), story, "本金未提交，V18仍应为1")
	assert_eq(random.bounds, [100], "原逃跑判断等于luck，不走逃跑，也不重抽")
	assert_no_later_interaction()


func assert_invitation_clock_guard(kind: StringName, append_index: int = 0) -> void:
	var ctx: FlowContext = context()
	var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
	bank.set_flag(&"flag_16", true)
	bank.set_flag(&"flag_17", false)
	bank.set_flag(&"flag_18", false)
	ctx.state.story.public_phase = 0
	ui.trigger = kind
	ui.trigger_append = append_index
	ui.choices = [Choice.answer(1)]
	var bag: Array[int] = ctx.state.party.item_ids.duplicate()
	var result: FlowResult = await PubTreatFlow.run(ctx, 0)
	ui.change_clock = Callable()
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_false(bank.flag(&"flag_17"))
	assert_eq(ctx.state.player.money, 1997, "进入邀请前饮费已提交，不额外扣款或退款")
	assert_eq(ctx.state.party.item_ids, bag)
	assert_eq(random.bounds, [0x3FFF, 7], "请客 2AFF1 随机脸：R(3FFFh)、7CB9 的 R(7)")
	assert_no_later_interaction()


## R7:CLOCK05：实际请客邀请的三个append_text逐一替换clock，均立即退出。
func test_treat_invitation_each_append_clock_replacement_stops_later_fragments() -> void:
	# A3 酒-07：数量卡前先追加一句老板问话（第 1 次 append），邀请的三片段是第 2～4 次。
	for index: int in range(2, 5):
		await assert_invitation_clock_guard(&"append", index)


## R7:CLOCK06：原三片段均追加后，wait_continue失效仍不写flag17。
func test_treat_invitation_continue_clock_replacement_does_not_arm_flag() -> void:
	await assert_invitation_clock_guard(&"continue")
