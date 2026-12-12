# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE
# #236 王宫邀请公共B17的原生置位：请客（中文2B048）与码头入口（中文2DB31）。
extends GutTest

const HEARD: String = "show_text:dos-zh:MESSAGE.DAT:byte:00002DEE"
## wait_continue 的应答键取页内最后一条：416“好像正在找你”。
const LOOKING: String = "show_text:dos-zh:MESSAGE.DAT:byte:00002E53"
const RULERS: Array[String] = [
	"dos-zh:MESSAGE.DAT:byte:00002DF7",
	"dos-zh:MESSAGE.DAT:byte:00002E08",
	"dos-zh:MESSAGE.DAT:byte:00002E17",
	"dos-zh:MESSAGE.DAT:byte:00002E2C",
	"dos-zh:MESSAGE.DAT:byte:00002E3F",
	"dos-zh:MESSAGE.DAT:byte:00002E4A",
]

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary], nation: int = 0) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	state.port(0).drink_selector = 0
	state.port(0).commerce = 500
	state.person(state.player.hero_id).nation_id = nation
	NationDomain.location(state, 0).nation_id = nation
	state.calendar.tick = 30
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	var services: Services = Services.for_state(state, data, events, StoryService.new())
	return FlowContext.new(state, data, scripted, events, services)


func treat_answers(invited: bool) -> Array[Dictionary]:
	var answers: Array[Dictionary] = [
		{"expect": "input_number:ui:facility.say.pub.treat_ask", "choose": 1},
		{"expect": "show_text:ui:pub.treat_reply"},
	]
	if invited:
		answers.append({"expect": LOOKING})
	return answers


func bank(ctx: FlowContext) -> StoryVars:
	return StoryVars.new(ctx.state.story, "public")


## ACC-M06-SERVICE-C05
func test_treat_arms_flag17_after_reply_without_rng_and_repeats_while_armed() -> void:
	# 中文2B048..2B071：B16（资格）或B17（已邀请）任一置位且B18清零才对白，随后OR D62,2。
	for nation: int in RULERS.size():
		var ctx: FlowContext = context(treat_answers(true), nation)
		bank(ctx).set_flag("flag_16", true)
		var seed_before: int = ctx.rng.main.seed_state
		Diagnostics.clear()
		var result: FlowResult = await PubTreatFlow.run(ctx, 0)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_true(bank(ctx).flag("flag_17"))
		# 契约 29：只有 2AFF1 随机脸抽 R(3FFFh) 与 7CB9 的 R(7)，邀请段本身不抽随机。
		var shadow: GameRng = GameRng.create_main(1)
		shadow.seed_state = seed_before
		shadow.roll(0x3FFF, &"")
		shadow.roll(7, &"")
		assert_eq(ctx.rng.main.seed_state, shadow.seed_state, "请客邀请段不抽随机")
		var ids: Array[String] = []
		for ref: TextRef in scripted.appended:
			# 请客数量卡旁老板的问句（A3 酒-07）不算邀请段。
			if ref.id != &"ui:facility.say.pub.treat_ask":
				ids.append(String(ref.id))
		assert_eq(
			ids,
			["dos-zh:MESSAGE.DAT:byte:00002DEE", RULERS[nation], "dos-zh:MESSAGE.DAT:byte:00002E53"]
		)
		assert_eq(scripted.pages.size(), 1, "三段同页，只等待一次")
		assert_false(
			Diagnostics.history().any(
				func(row: Dictionary) -> bool: return row.get("code") == &"pub.treat_quest_unwired"
			)
		)
		assert_eq(scripted.remaining(), 0)
	# 已置B17而B16已清：每次请客重复宣告，直到谒见开始。
	var again: FlowContext = context(treat_answers(true))
	bank(again).set_flag("flag_17", true)
	await PubTreatFlow.run(again, 0)
	assert_true(bank(again).flag("flag_17"))
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C05
func test_pub_invitation_gate_rejects_offer_active_task_and_no_eligibility() -> void:
	# [B16, B17, B18, public_phase, 期望宣告]
	var rows: Array = [
		[true, false, true, 0, false],
		[false, true, true, 0, false],
		[false, false, false, 0, false],
		[true, false, false, 3, false],
		# 原版只比较D5E字节，即public_phase低8位；高字节不参与。
		[true, false, false, 0x0300, true],
	]
	for row: Array in rows:
		var expected: bool = row[4]
		var had17: bool = row[1]
		var b16: bool = row[0]
		var b18: bool = row[2]
		var phase: int = row[3]
		# R7普通传闻已有独立流程测试；这里保持五个邀请门真值，不要求父请客流程静默。
		var answers: Array[Dictionary] = []
		if expected:
			answers.append({"expect": LOOKING})
		var ctx: FlowContext = context(answers)
		bank(ctx).set_flag("flag_16", b16)
		bank(ctx).set_flag("flag_17", had17)
		bank(ctx).set_flag("flag_18", b18)
		ctx.state.story.public_phase = phase
		var result: FlowResult = await RoyalInvitationFlow.pub(ctx)
		assert_eq(result.kind, FlowResult.Kind.OK, str(row))
		assert_eq(bank(ctx).flag("flag_17"), had17 or expected, str(row))
		assert_eq(scripted.appended.is_empty(), not expected, str(row))
		assert_eq(scripted.remaining(), 0, str(row))


## ACC-M06-SERVICE-C05
func test_treat_cancel_writes_nothing() -> void:
	var ctx: FlowContext = context(
		[{"expect": "input_number:ui:facility.say.pub.treat_ask", "cancelled": true}]
	)
	bank(ctx).set_flag("flag_16", true)
	await PubTreatFlow.run(ctx, 0)
	assert_false(bank(ctx).flag("flag_17"))
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C39
func test_harbor_entry_invitation_requires_port_nation_match() -> void:
	# 中文2DB31..2DBB2：同一门之外再比 (港口+15 AND 7) 与主角+31 低4位；在菜单之前。
	var answers: Array[Dictionary] = [
		{"expect": LOOKING}, {"expect": "facility.harbor", "cancelled": true}
	]
	var ctx: FlowContext = context(answers, 2)
	bank(ctx).set_flag("flag_16", true)
	var seed_before: int = ctx.rng.main.seed_state
	await FacilityMenuFlow.run(ctx, &"harbor", 0)
	assert_true(bank(ctx).flag("flag_17"))
	assert_eq(ctx.rng.main.seed_state, seed_before)
	assert_eq(String(scripted.appended[1].id), RULERS[2])
	assert_eq(scripted.remaining(), 0)
	# 外国港口：不宣告、不置位，直接进菜单。
	var foreign: FlowContext = context([{"expect": "facility.harbor", "cancelled": true}], 2)
	NationDomain.location(foreign.state, 0).nation_id = 3
	bank(foreign).set_flag("flag_16", true)
	await FacilityMenuFlow.run(foreign, &"harbor", 0)
	assert_false(bank(foreign).flag("flag_17"))
	assert_eq(_appended_ids(), [FacilityGreeting.IDS[56]], "只有港务所进门问候（缺口 #4）")
	assert_eq(scripted.remaining(), 0)
	# B18（谒见进行中）拒绝。
	var offer: FlowContext = context([{"expect": "facility.harbor", "cancelled": true}], 2)
	bank(offer).set_flag("flag_17", true)
	bank(offer).set_flag("flag_18", true)
	await FacilityMenuFlow.run(offer, &"harbor", 0)
	assert_eq(_appended_ids(), [FacilityGreeting.IDS[56]], "只有港务所进门问候（缺口 #4）")
	assert_eq(scripted.remaining(), 0)


func _appended_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for ref: TextRef in scripted.appended:
		result.append(ref.id)
	return result
