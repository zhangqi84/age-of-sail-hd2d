# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE
# STORY-27：女侍“工作的情报”（中文2fd9:719f）按公共任务V6分派；docs/research/waitress-job-hint.md §2。
extends GutTest

const CONCAT: StringName = &"ui:item.concat"

var ui: FacilityInteraction
var rng: TestSequenceRng


func context(mode: int, target: int = 1, wanted: int = 0) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	state.story.public_phase = 0x0101
	var bank: StoryVars = StoryVars.new(state.story, &"public")
	bank.write(&"v6", mode)
	bank.write(&"v17", target)
	bank.write(&"v18", wanted)
	var npc: PubNpc = state.pub_npcs[0]
	npc.eligible = true
	npc.excluded = false
	npc.port_id = 0
	npc.favor = 0
	ctx.services.economy.hero().charm = 0
	ctx.services.economy.hero().national_command_modifier = false
	state.party.item_ids.resize(20)
	state.party.item_ids.fill(-1)
	for port: PortState in state.ports:
		port.specialty_goods_id = -1
	rng = TestSequenceRng.new([])
	ctx.rng.main = rng
	return ctx


func hint(ctx: FlowContext) -> FlowResult:
	return await PubWaitressJobHintFlow.run(FacilityDialog.new(ctx), ctx.state.pub_npcs[0], 0)


## 把 ItemUseRules.concat 链展开成各段ID。
func ids(ref: TextRef) -> Array[StringName]:
	var result: Array[StringName] = []
	if ref.id == CONCAT:
		var first: TextRef = ref.args[0]
		var second: TextRef = ref.args[1]
		result.append_array(ids(first))
		result.append_array(ids(second))
	else:
		result.append(ref.id)
	return result


func message(code: int) -> StringName:
	return PubText.message(code).id


func test_fixed_lines_for_alliance_rare_and_debt_modes() -> void:
	for row: Array in [[9, 586], [10, 587], [5, 589]]:
		var mode: int = row[0]
		var code: int = row[1]
		var ctx: FlowContext = context(mode)
		await hint(ctx)
		assert_eq(ui.texts.size(), 1, str(row))
		assert_eq(ui.texts[0].id, message(code), str(row))
		assert_eq(rng.bounds, [])


## 地图（宝物号-10）与宝物：原版只追加不等键，话题菜单打开时看不到；现代化改动改为单独说一句
## （藏宝图调查缺口 2，同 RC-173）。宝物加10好感并置共享令牌，令牌已置则不再加。
func test_treasure_mode_map_then_item_then_fallbacks() -> void:
	var ctx: FlowContext = context(11, 1, 30)
	ctx.state.party.item_ids[0] = 20
	await hint(ctx)
	assert_eq(ui.appended.size(), 0, "不再追加到收起的对白框")
	assert_eq(ui.texts.size(), 1)
	assert_eq(ui.texts[0].id, message(1018))
	assert_eq(ctx.state.pub_npcs[0].favor, 0)

	ctx = context(11, 1, 30)
	ctx.state.party.item_ids[3] = 30
	ctx.state.pub_npcs[0].favor = 95
	await hint(ctx)
	assert_eq(ui.texts[0].id, message(1019))
	assert_eq(ctx.state.pub_npcs[0].favor, 100, "加10封顶100")
	assert_true(ctx.state.daily.action_condition_64)
	await hint(ctx)
	assert_eq(ctx.state.pub_npcs[0].favor, 100)
	ctx.state.pub_npcs[0].favor = 50
	await hint(ctx)
	assert_eq(ctx.state.pub_npcs[0].favor, 50, "令牌已置不再加")

	ctx = context(11, 255, 30)
	await hint(ctx)
	assert_eq(ui.texts[0].id, message(588))
	ctx = context(11, 1, 30)
	await hint(ctx)
	assert_eq(ui.texts[0].id, message(589))
	assert_eq(rng.bounds, [])


## mode 1：目标是当前港直接585不抽；否则先R150，魅力+好感严格大于才说地区。
func test_port_mode_draws_once_and_names_region() -> void:
	var ctx: FlowContext = context(1, 0)
	await hint(ctx)
	assert_eq(ui.texts[0].id, message(585))
	assert_eq(rng.bounds, [])

	ctx = context(1, 0)
	ctx.state.pub_npcs[0].favor = 10
	ctx.state.port(0).trade_region_id = 4
	rng.values = [9]
	await PubWaitressJobHintFlow.run(FacilityDialog.new(ctx), ctx.state.pub_npcs[0], 1)
	assert_eq(ids(ui.texts[0]), [message(401), message(389), message(402)])
	assert_eq(rng.bounds, [150])
	assert_eq(rng.tags, [&"pub.waitress.job_hint"])

	ctx = context(1, 0)
	ctx.state.pub_npcs[0].favor = 10
	rng.values = [10]
	await PubWaitressJobHintFlow.run(FacilityDialog.new(ctx), ctx.state.pub_npcs[0], 1)
	assert_eq(ui.texts[0].id, message(399), "相等不算知道")

	ctx = context(1, 0)
	ctx.services.economy.hero().national_command_modifier = true
	rng.values = [149]
	await PubWaitressJobHintFlow.run(FacilityDialog.new(ctx), ctx.state.pub_npcs[0], 1)
	assert_eq(ids(ui.texts[0])[0], message(401), "bit10必知，但仍先抽签")
	assert_eq(rng.bounds, [150])


## mode 2/6：首个“特产=V18且经济够”的港；否则号最小的含该商品地区；都没有说不知道。
func test_goods_modes_port_then_region_then_unknown() -> void:
	var ctx: FlowContext = context(2, 1, 5)
	ctx.state.pub_npcs[0].favor = 100
	ctx.state.port(2).specialty_goods_id = 5
	ctx.state.port(2).specialty_threshold_tens = 10
	ctx.state.port(2).commerce = 99
	ctx.state.port(3).specialty_goods_id = 5
	ctx.state.port(3).specialty_threshold_tens = 10
	ctx.state.port(3).commerce = 100
	await hint(ctx)
	assert_eq(ui.texts[0].id, message(400))
	var port: TextRef = ui.texts[0].args[1]
	assert_eq(port.id, TaskUi.port(ctx, 3).id, "port 2 经济不够，取 port 3")
	assert_eq(rng.bounds, [150])

	ctx = context(6, 1, 0)
	ctx.state.pub_npcs[0].favor = 100
	await hint(ctx)
	assert_eq(ids(ui.texts[0]), [message(202), message(385), message(203)])

	ctx = context(2, 1, 7)
	ctx.state.pub_npcs[0].favor = 100
	await hint(ctx)
	assert_eq(ui.texts[0].id, message(399))


## mode 3/7/8：目标港坐标同框（测量同式），7/8按国家号<4说皇宫、否则总督府。
func test_location_modes_append_port_reading() -> void:
	var ctx: FlowContext = context(3, 1)
	await hint(ctx)
	var parts: Array[StringName] = ids(ui.texts[0])
	assert_eq(parts[0], message(590))
	var last: StringName = parts.back()
	assert_eq(last, message(594))
	assert_eq(parts.size(), 4, "590 + 纬度 + 经度 + 594")
	for row: Array in [[7, 2, 591], [8, 5, 592]]:
		var mode: int = row[0]
		var nation: int = row[1]
		ctx = context(mode, 1, nation)
		await hint(ctx)
		var code: int = row[2]
		parts = ids(ui.texts[0])
		last = parts.back()
		assert_eq(parts[0], message(code), str(row))
		assert_eq(parts[1], message(593), str(row))
		assert_eq(last, message(594), str(row))
	ctx = context(7, 0, 0)
	await hint(ctx)
	assert_eq(ui.texts[0].id, message(585), "目标即当前港")
	assert_eq(rng.bounds, [])


## mode 4/12：直接进委托调查，不经好感门（中文2fd9:6e4c）。
func test_investigation_modes_open_request_without_favor_gate() -> void:
	for mode: int in [4, 12]:
		var ctx: FlowContext = context(mode)
		ui.choices = [Choice.cancel()]
		await hint(ctx)
		assert_eq(ui.menus.size(), 1, str(mode))
		assert_eq(ui.menus[0].id, &"pub.investigation.nation", str(mode))


## 探听情报循环到取消（2fd9:7535）；CITY-10：特殊位只列后两项。
func test_ask_info_loops_until_cancel_and_special_menu_rows() -> void:
	var ctx: FlowContext = context(9)
	ctx.state.player.money = 100
	ui.choices = [Choice.answer(3), Choice.answer(0), Choice.answer(2), Choice.cancel()]
	await PubWaitressFlow.run(ctx, 0)
	var keys: Array[StringName] = []
	for menu: MenuSpec in ui.menus:
		keys.append(menu.id)
	assert_eq(
		keys,
		[
			&"pub.waitress",
			&"pub.waitress.topic",
			&"pub.waitress.topic",
			&"pub.waitress.topic",
			&"pub.waitress"
		]
	)
	# A3 酒-10（主导 11-18）：入口费改走左下短讯，不进对白。主导 11-21：进门先说原版 146，再是女侍的话。
	assert_eq(ui.texts[0].id, PubText.message(146).id)
	assert_eq(ui.texts[1].id, &"ui:facility.say.pub.waitress_greet")
	assert_eq(ui.texts[2].id, message(586))
	assert_eq(PubWaitressFlow.actions(true), [2, 3] as Array[int])
	assert_eq(PubWaitressFlow.actions(false), [0, 1, 2, 3] as Array[int])
