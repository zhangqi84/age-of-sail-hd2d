# 需求：REQ-M06-SERVICE、REQ-M09-TASKS   验收：ACC-M06-SERVICE、ACC-M09-TASKS
# R6:DOS-CH:PUB-TREAT / WAITRESS:ASK-INFO，共用门族；只改测试，不改冻结研究。
# 中文MAIN SHA5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc。
# 已有R6 evidence：ch-a#treat 2B048 raw803e5e0d00：只cmp BYTE DS:D5E。
# waitress#waitress-chat 2C4E5/2C4EC raw803e5e0d00/803e5f0d00：两BYTE均非0。
# 资料：codex-r6-pub-treat-quests.md:15、codex-r6-waitress-gossip.md:31；
# model_contract.py的public_phase为prefix:BA宽2，即DS0CA4+BA=D5E/D5F。
extends GutTest

var ui: FacilityInteraction
var random: TestSequenceRng


func context(phase: int, mode: int) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	var state: GameState = GameState.from_dict(data.initial_state())
	state.port(0).drink_selector = 0
	state.port(0).commerce = 500
	state.person(0).nation_id = 0
	state.person(0).port_id = 0
	state.party.item_ids.fill(-1)
	state.player.money = 100
	state.story.public_phase = phase
	var bank: StoryVars = StoryVars.new(state.story, &"public")
	bank.write(&"v6", mode)
	bank.write(&"v17", 0)
	bank.write(&"v18", 0)
	bank.set_flag(&"flag_16", true)
	bank.set_flag(&"flag_17", false)
	bank.set_flag(&"flag_18", false)
	for npc: PubNpc in state.pub_npcs:
		npc.eligible = false
	state.pub_npcs[0].eligible = true
	state.pub_npcs[0].excluded = false
	state.pub_npcs[0].port_id = 0
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	random = TestSequenceRng.new([])
	state.rng.main = random
	return FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events, StoryService.new())
	)


## R7:PHASE01：低BYTE section=0应绕过任务提示，高BYTE非0不能阻止邀请。
func test_treat_zero_low_byte_with_high_byte_uses_invitation_not_hint() -> void:
	var ctx: FlowContext = context(0x0300, 5)
	ui.choices = [Choice.answer(1)]
	var result: FlowResult = await PubTreatFlow.run(ctx, 0)
	var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_true(bank.flag(&"flag_17"), "D5E=0，已有资格应执行邀请")
	# 第一句是请客数量卡旁老板的问句（A3 酒-07），其后三句是邀请。
	assert_eq(ui.appended.size(), 4)
	assert_false(
		ui.texts.any(
			func(ref: TextRef) -> bool: return ref.id == &"dos-zh:MESSAGE.DAT:byte:00004231"
		)
	)
	assert_eq(ctx.state.story.public_phase, 0x0300, "只读门不能清高BYTE或改整个phase")
	assert_eq(TaskRules.number(bank, 6), 5)
	assert_eq(ctx.state.player.money, 97)
	assert_eq(random.bounds, [0x3FFF, 7], "请客 2AFF1 随机脸：R(3FFFh)、7CB9 的 R(7)")


## R7:PHASE02：低BYTE section=1执行mode5提示，高BYTE保持3，不进入邀请。
func test_treat_nonzero_low_byte_handles_hint_and_preserves_high_byte() -> void:
	var ctx: FlowContext = context(0x0301, 5)
	ui.choices = [Choice.answer(1)]
	var result: FlowResult = await PubTreatFlow.run(ctx, 0)
	var bank: StoryVars = StoryVars.new(ctx.state.story, &"public")
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_false(bank.flag(&"flag_17"))
	assert_eq(ui.appended.size(), 1, "只有请客数量卡旁老板的问句，没有邀请")
	assert_true(
		ui.texts.any(
			func(ref: TextRef) -> bool: return ref.id == &"dos-zh:MESSAGE.DAT:byte:00004231"
		)
	)
	assert_eq(ctx.state.story.public_phase, 0x0301)
	assert_eq(TaskRules.number(bank, 18), 0, "mode5不额外排除V18=0")
	assert_eq(ctx.state.player.money, 97)
	assert_eq(random.bounds, [0x3FFF, 7], "请客 2AFF1 随机脸：R(3FFFh)、7CB9 的 R(7)")


## R7:PHASE03：AskInfo读D5E及D5F两个BYTE，与V6为0或5无关。
func test_waitress_topic_requires_both_phase_bytes_independently_of_v6() -> void:
	# 字面期望来自2C4E5..2C4F3，非以当前实现计算；覆盖两个门各自为0。
	var cases: Array[Array] = [
		[0x0300, 0, false],
		[0x0300, 5, false],
		[0x0301, 0, true],
		[0x0301, 5, true],
		[0x0001, 0, false],
		[0x0001, 5, false],
	]
	for row: Array in cases:
		var phase: int = row[0]
		var mode: int = row[1]
		var expected_enabled: bool = row[2]
		var ctx: FlowContext = context(phase, mode)
		var story: Dictionary = ctx.state.story.to_dict()
		ui.choices = [Choice.answer(3), Choice.cancel(), Choice.cancel()]
		await PubWaitressFlow.run(ctx, 0)
		assert_eq(ui.menus.size(), 3, str(row))
		if ui.menus.size() < 2:
			continue
		var topics: MenuSpec = ui.menus[1]
		assert_eq(topics.id, &"pub.waitress.topic")
		assert_eq(topics.options[0].enabled, expected_enabled, str(row))
		assert_eq(ctx.state.story.to_dict(), story, "取消话题不改phase高低BYTE或V6")
		assert_eq(ctx.state.story.public_phase, phase)
		assert_eq(ctx.state.player.money, 90, "仅入口一次10元")
		assert_eq(random.bounds, [])
