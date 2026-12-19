# 验收：无（A3 设施界面只读接口第②批，主导 11-12 派：酒馆招募卡、女侍调查结果卡、旅馆人物卡；女侍 404 句补年龄）
# 核对：招募卡数字与 PubRecruitCrewFlow 同一套 PubRules；调查结果卡与报告同一分组和经纬度，只读不清请求；
# 人物卡取原始的国籍、年龄、航海与战斗水平；女侍“她的芳龄”好感超过 80 时 404 句带上年龄。
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	for slot: int in range(1, 10):
		var fleet: Fleet = Fleet.from_dict(state.fleets[0].to_dict())
		fleet.slot = slot
		fleet.uid = 5000 + slot
		fleet.status_condition_0 = false
		state.fleets.append(fleet)
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var npc: PubNpc = state.pub_npcs[0]
	npc.eligible = true
	npc.excluded = false
	npc.port_id = 0
	npc.investigation_target = -1
	npc.investigation_class = -1
	npc.investigation_days = 255
	return ctx


func test_recruit_offer_matches_pub_rules() -> void:
	var ctx: FlowContext = context()
	var economy: EconomyService = ctx.services.economy
	ctx.state.port(0).commerce = 400
	ctx.state.player.money = 5000
	var session: PubSession = economy.begin_pub(0)
	session.atmosphere = 60
	var offer: Dictionary = economy.pub_recruit_offer(0)
	var rank: int = economy.hero_rank()
	var space: int = _int(offer, "space")
	assert_eq(_int(offer, "atmosphere"), 60, "取当前酒馆会话的气氛")
	assert_eq(_int(offer, "pool"), PubRules.recruit_pool(60, 400, rank), "候选池")
	assert_eq(_int(offer, "price"), PubRules.recruit_price(400), "单价")
	assert_eq(_int(offer, "limit"), PubRules.recruit_limit(60, 400, rank, space, 5000), "数量框上限")
	var few: bool = offer["few"]
	assert_eq(few, _int(offer, "pool") < 20, "不到 20 人由参谋说")
	ctx.state.daily.action_condition_1 = true
	var blocked: StringName = economy.pub_recruit_offer(0)["blocked"]
	assert_eq(blocked, &"done_today", "今天招过了")
	ctx.state.daily.action_condition_1 = false
	ctx.state.player.money = 5
	blocked = economy.pub_recruit_offer(0)["blocked"]
	assert_true(blocked in [&"no_money", &"no_space"], "钱不够或没空位时不能招")


func test_investigation_snapshot_states_and_fleets() -> void:
	var ctx: FlowContext = context()
	var economy: EconomyService = ctx.services.economy
	var npc: PubNpc = ctx.state.pub_npcs[0]
	var none: StringName = economy.investigation_report(npc.id)["state"]
	assert_eq(none, &"none", "没有委托")
	npc.investigation_target = 0
	npc.investigation_class = 1
	npc.investigation_days = 3
	var pending: Dictionary = economy.investigation_report(npc.id)
	var state: StringName = pending["state"]
	assert_eq([state, _int(pending, "days")], [&"pending", 3], "还没到期，带天数")
	npc.investigation_days = 0
	var fleet: Fleet = NationDomain.fleet_at(ctx.state, NationDomain.fleet_slot(0, 5))
	fleet.status_condition_0 = true
	fleet.admiral_id = 1
	fleet.objective = 10
	fleet.goods_id = 0
	fleet.world_x = 0
	fleet.world_y = 583
	var before: Dictionary = npc.to_dict()
	var ready: Dictionary = economy.investigation_report(npc.id)
	state = ready["state"]
	assert_eq(state, &"ready", "到期可报告")
	var fleets: Array = ready["fleets"]
	assert_eq(fleets.size(), 2, "第 1 类是 5、6 两槽")
	var first: Dictionary = fleets[0]
	var destroyed: bool = first["destroyed"]
	assert_false(destroyed, "第一支在役")
	assert_eq(_int(first, "index"), 1, "类内序号从 1 起")
	assert_eq(_int(first, "admiral_id"), 1, "提督")
	assert_eq(_int(first, "goods_id"), 0, "货物")
	assert_eq(_int(first, "objective_message"), 0, "未知目的不报")
	var north: bool = first["north"]
	var west: bool = first["west"]
	assert_eq([_int(first, "latitude"), north], [8, true], "纬度同报告（北纬 8）")
	assert_eq([_int(first, "longitude"), west], [29, true], "经度同报告（西经 29）")
	var second: Dictionary = fleets[1]
	destroyed = second["destroyed"]
	assert_true(destroyed, "第二支已全歼（556 句）")
	assert_eq(npc.to_dict(), before, "只读，不清请求")


func test_objective_message_matches_report() -> void:
	var expected: Dictionary = {0: 542, 2: 542, 3: 550, 9: 548, 4: 551, 5: 543, 8: 549, 10: 0}
	for objective: int in expected:
		var code: int = expected[objective]
		assert_eq(PubInvestigationFlow.objective_message(objective), code, "目的 %d 的句子" % objective)


func test_person_card_stats_carry_raw_fields() -> void:
	var ctx: FlowContext = context()
	var person: Person = ctx.state.person(ctx.state.player.hero_id)
	person.nation_id = 2
	person.nav_level = 7
	person.battle_level = 4
	var info: Dictionary = ctx.services.fleet.get_person_info(person.id, false)
	var stats: Dictionary = info["stats"]
	assert_eq(_int(stats, "nation_id"), 2, "国籍")
	assert_eq(_int(stats, "age"), person.age, "年龄")
	assert_eq(_int(stats, "nav_level"), 7, "航海水平")
	assert_eq(_int(stats, "battle_level"), 4, "战斗水平")


func test_waitress_age_line_carries_age() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.age = 19
	npc.favor = 90
	ctx.services.economy.begin_pub(0)
	var d: FacilityDialog = FacilityDialog.new(ctx)
	ui.choices = [Choice.answer(2), Choice.cancel()]
	await PubWaitressFlow.ask_info(d, npc, 0)
	var line: TextRef = null
	for said: TextRef in ui.texts:
		if said.id == PubText.message(404).id:
			line = said
	assert_not_null(line, "好感超过 80 说 404")
	if line != null:
		assert_eq(line.args, [19], "404“我今年{0:d}岁”带女侍年龄")
	npc.favor = 50
	ui.texts.clear()
	ui.choices = [Choice.answer(2), Choice.cancel()]
	await PubWaitressFlow.ask_info(d, npc, 0)
	var said_403: bool = false
	for said: TextRef in ui.texts:
		said_403 = said_403 or said.id == PubText.message(403).id
	assert_true(said_403, "好感不超过 80 说 403")


func _int(row: Dictionary, key: String) -> int:
	var value: int = row[key]
	return value


func test_dismiss_defaults_to_current_and_refocuses_ship() -> void:
	var ctx: FlowContext = context()
	var scripted: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "pub.crew.ship", "choose": 2000},
			{"expect": "input_number:ui:facility.say.pub.dismiss_ask", "cancelled": true},
			{"expect": "pub.crew.ship", "cancelled": true}
		],
		fail_test
	)
	ctx.ui = UiPort.new(scripted, ctx.rng)
	ctx.services.fleet.descriptor(2000).crew = 10
	await PubDismissCrewFlow.run(ctx, 0)
	assert_eq(scripted.number_initials, [10])
	var result: TextRef = scripted.number_results[0].call(0)
	assert_eq(result.args, [0, 10])
	var list: PickListSpec = scripted.menus[1] as PickListSpec
	assert_eq(list.focus_value, 2000)
