# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest

var ui: FacilityInteraction
var random: TestSequenceRng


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
	random = TestSequenceRng.new([2])
	state.rng.main = random
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var npc: PubNpc = state.pub_npcs[0]
	npc.investigation_target = -1
	npc.investigation_class = -1
	npc.investigation_days = 255
	npc.favor = 80
	npc.role = 0
	return ctx


## R7:M06-SERVICE-R7-INV-01：阈值40/80按role，不用level；新请求仅一次R3。
## ACC-M06-SERVICE-C10
func test_request_threshold_and_single_delay_draw() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.role = 1
	npc.level = 0
	npc.favor = 40
	ui.choices = [Choice.answer(6), Choice.answer(2)]
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	assert_eq(npc.investigation_target, 6)
	assert_eq(npc.investigation_class, 2)
	assert_eq(npc.investigation_days, 16)
	assert_eq(random.bounds, [3])
	assert_eq(ui.menus.size(), 2)
	assert_gt(ui.texts.size(), 0)
	if not ui.texts.is_empty():
		var last: TextRef = ui.texts.back()
		assert_eq(last.args, [16])


## R7:M06-SERVICE-R7-INV-02：第一取消保全态，第二取消仅清两选择、不改旧days。
## ACC-M06-SERVICE-C10
func test_nation_and_class_cancel_have_no_delay_draw() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	var before: Dictionary = npc.to_dict()
	ui.choices = [Choice.cancel()]
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	assert_eq(npc.to_dict(), before)
	npc.investigation_days = 23
	ui.choices = [Choice.answer(0), Choice.cancel()]
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	assert_eq(npc.investigation_target, -1)
	assert_eq(npc.investigation_class, -1)
	assert_eq(npc.investigation_days, 23)
	assert_eq(random.bounds, [])


## R7:M06-SERVICE-R7-INV-03：请求未完成只537；等待不走业务随机。
func test_pending_request_only_shows_pending() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.investigation_target = 0
	npc.investigation_class = 0
	npc.investigation_days = 1
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	assert_eq(ui.texts.size(), 1)
	if not ui.texts.is_empty():
		assert_eq(ui.texts[0].id, &"dos-zh:MESSAGE.DAT:byte:00003CB0")
	assert_eq(npc.investigation_days, 1)
	assert_eq(random.bounds, [])


## R7:M06-SERVICE-R7-INV-04：原十槽类1..4，数组反序不改变逐舰次序；失踪仍清请求。
## ACC-M06-SERVICE-C10
func test_completed_inactive_class_reports_all_and_clears() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.investigation_target = 0
	npc.investigation_class = 0
	npc.investigation_days = 0
	for fleet: Fleet in ctx.state.fleets:
		fleet.status_condition_0 = false
	ctx.state.fleets.reverse()
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	var ordinals: Array[int] = []
	for ref: TextRef in _report_refs():
		if ref.id == &"dos-zh:MESSAGE.DAT:byte:00003E45":
			ordinals.append(ref.args[0])
	assert_eq(ordinals, [1, 2, 3, 4])
	assert_eq(npc.investigation_target, -1)
	assert_eq(npc.investigation_class, -1)
	assert_eq(npc.investigation_days, 255)
	assert_eq(random.bounds, [])


## R7:M06-SERVICE-R7-INV-05：货物独立于未知objective，真实坐标原式，无改派/揭图。
func test_active_unknown_objective_keeps_cargo_and_exact_coordinates() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.investigation_target = 0
	npc.investigation_class = 1
	npc.investigation_days = 0
	var fleet: Fleet = NationDomain.fleet_at(ctx.state, 5)
	fleet.status_condition_0 = true
	fleet.admiral_id = 1
	fleet.objective = 10
	fleet.goods_id = 0
	fleet.world_x = 0
	fleet.world_y = 583
	var before: Dictionary = fleet.to_dict()
	var world: Dictionary = ctx.state.world.to_dict()
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	var cargo: bool = false
	var north: bool = false
	var west: bool = false
	for ref: TextRef in _report_refs():
		cargo = cargo or ref.id == &"dos-zh:MESSAGE.DAT:byte:00003D21"
		if ref.id == &"dos-zh:MESSAGE.DAT:byte:00001455":
			north = ref.args == [8]
		if ref.id == &"dos-zh:MESSAGE.DAT:byte:00001470":
			west = ref.args == [29]
	assert_true(cargo)
	assert_true(north)
	assert_true(west)
	assert_eq(fleet.to_dict(), before)
	assert_eq(ctx.state.world.to_dict(), world)
	assert_eq(random.bounds, [])


## R7:X-STAGED-CANCEL-R7-INV-06：报告任一步LOAD优先，不清旧请求也不写新状态。
## ACC-M06-SERVICE-C10
func test_replacement_during_report_returns_load_without_clearing_request() -> void:
	var ctx: FlowContext = context()
	var owner: GameState = ctx.state
	var npc: PubNpc = owner.pub_npcs[0]
	npc.investigation_target = 0
	npc.investigation_class = 0
	npc.investigation_days = 0
	ui.on_show = func() -> void: ctx.state = GameState.from_dict(SyntheticData.state_dict())
	var result: FlowResult = await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	ui.on_show = Callable()
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(npc.investigation_target, 0)
	assert_eq(npc.investigation_days, 0)
	assert_eq(random.bounds, [])


## R7:M06-SERVICE-R7-INV-07：低favor不开始；special人物位仅放宽门和原分母，不加随机。
func test_special_hero_bypasses_threshold_with_original_mask_multiplier() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.favor = 0
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	assert_eq(ui.menus.size(), 0)
	ctx.state.person(ctx.state.player.hero_id).national_command_modifier = true
	ui.choices = [Choice.answer(1), Choice.answer(0)]
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	assert_eq(npc.investigation_days, 3)
	assert_eq(random.bounds, [3])


## A3 酒-13：报告并进一张信息卡，原版各句以参数形式嵌在卡的正文行里；连同对白一起摊平取出。
func _report_refs() -> Array[TextRef]:
	var result: Array[TextRef] = []
	for ref: TextRef in ui.texts:
		_flatten(ref, result)
	for menu: MenuSpec in ui.menus:
		var card: InfoCardSpec = menu as InfoCardSpec
		if card == null:
			continue
		for section: Dictionary in card.sections:
			var rows: Array = section["rows"]
			for row: Variant in rows:
				if row is TextRef:
					var line: TextRef = row
					_flatten(line, result)
	return result


func _flatten(ref: TextRef, into: Array[TextRef]) -> void:
	into.append(ref)
	for arg: Variant in ref.args:
		if arg is TextRef:
			var nested: TextRef = arg
			_flatten(nested, into)


## A3 酒-13（主导 11-19 定 A）：女侍只说开头一句 538，其余在一张信息卡上，每支舰队一行。
func test_report_is_one_card_after_opening_line() -> void:
	var ctx: FlowContext = context()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	npc.investigation_target = 0
	npc.investigation_class = 0
	npc.investigation_days = 0
	for fleet: Fleet in ctx.state.fleets:
		fleet.status_condition_0 = false
	await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
	assert_eq(ui.texts.size(), 1, "女侍只说开头一句")
	if not ui.texts.is_empty():
		assert_eq(ui.texts[0].id, &"dos-zh:MESSAGE.DAT:byte:00003CC5")
	var cards: Array[InfoCardSpec] = []
	for menu: MenuSpec in ui.menus:
		if menu is InfoCardSpec:
			cards.append(menu as InfoCardSpec)
	assert_eq(cards.size(), 1, "一张信息卡")
	if not cards.is_empty():
		var title: TextRef = cards[0].title
		assert_eq(title.id, &"ui:pub.investigation.title")
		var rows: Array = cards[0].sections[0]["rows"]
		assert_eq(rows.size(), 4, "这一类四支舰队各一行")
