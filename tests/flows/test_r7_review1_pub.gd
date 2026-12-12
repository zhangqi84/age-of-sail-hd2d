# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest

var ui: FacilityInteraction
var random: TestSequenceRng


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	# 测试内容提供一件合法礼物，仍经真实GameData getter和送礼流程消费。
	data.rows_for_test(&"items")[0]["category"] = 10
	var state: GameState = GameState.from_dict(data.initial_state())
	state.port(0).drink_selector = 0
	state.player.money = 1000
	state.person(0).luck = 0
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	random = TestSequenceRng.new([])
	state.rng.main = random
	Diagnostics.clear()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func diagnosed(code: StringName) -> bool:
	for row: Dictionary in Diagnostics.history():
		if row["code"] == code:
			return true
	return false


## ACC-M06-SERVICE-C10：未注册袋槽跳过且诊断，后续合法礼物仍可选择。
func test_unknown_bag_item_diagnoses_and_keeps_valid_gift_available() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.item_ids.fill(-1)
	ctx.state.party.item_ids[0] = 9999
	ctx.state.party.item_ids[1] = 0
	ui.choices = [Choice.cancel()]
	await PubWaitressFlow.gifts(FacilityDialog.new(ctx), ctx.state.pub_npcs[0])
	assert_true(diagnosed(&"pub.waitress_item_missing"))
	assert_eq(ui.menus.size(), 1)
	assert_eq(ui.menus[0].options.size(), 1)
	assert_eq(ui.menus[0].options[0].value, 0)
	assert_eq(ctx.state.party.item_ids[0], 9999)


## ACC-M06-SERVICE-C10：已登记ID但定义缺失时同样跳过，不能解引用null。
func test_registered_bag_id_with_missing_definition_diagnoses() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.item_ids.fill(-1)
	ctx.state.party.item_ids[0] = 0
	ctx.data.rows_for_test(&"items").clear()
	await PubWaitressFlow.gifts(FacilityDialog.new(ctx), ctx.state.pub_npcs[0])
	assert_true(diagnosed(&"pub.waitress_item_missing"))
	assert_eq(ui.menus.size(), 0)


## ACC-M06-SERVICE-C10：中文2BD79..2BD8F，双倍且旧好感>=80才325；成功封顶100。
func test_gift_caps_favor_and_message_325_requires_old_favor_and_double_bonus() -> void:
	# [偏好, 旧好感, 新好感, 325条数]，79加后越过80仍不提示。
	var cases: Array[Array] = [
		[0, 79, 99, 0],
		[0, 80, 100, 1],
		[0, 99, 100, 1],
		[0, 100, 100, 1],
		[2, 99, 100, 0],
	]
	for row: Array in cases:
		var preference: int = row[0]
		var initial: int = row[1]
		var expected_favor: int = row[2]
		var expected_text_count: int = row[3]
		var ctx: FlowContext = context()
		var npc: PubNpc = ctx.state.pub_npcs[0]
		npc.level = preference
		npc.favor = initial
		ctx.state.items[0].rating_or_discovery = 100
		ctx.state.party.item_ids.fill(-1)
		ctx.state.party.item_ids[0] = 0
		ctx.state.party.item_ids[2] = 0
		ui.choices = [Choice.answer(0), Choice.answer(1)]
		await PubWaitressFlow.gifts(FacilityDialog.new(ctx), npc)
		assert_eq(npc.favor, expected_favor)
		assert_eq([ctx.state.party.item_ids[0], ctx.state.party.item_ids[2]], [-1, 0])
		assert_eq(ui.texts.size(), expected_text_count)
		if expected_text_count == 1:
			assert_eq(ui.texts[0].id, PubText.message(325).id)
		assert_eq(random.bounds, [])


## ACC-M06-SERVICE-C10：发现状态仍可列出但内容定义缺失时不写好感并诊断。
func test_missing_story_definition_diagnoses_without_favor_change() -> void:
	var ctx: FlowContext = context()
	ctx.state.discoveries[0].discovered = true
	ctx.state.discoveries[0].excluded = false
	ctx.data.rows_for_test(&"discoveries").clear()
	var npc: PubNpc = ctx.state.pub_npcs[0]
	var before: int = npc.favor
	ui.choices = [Choice.answer(0)]
	await PubWaitressFlow.stories(FacilityDialog.new(ctx), npc)
	assert_true(diagnosed(&"pub.waitress_discovery_missing"))
	assert_eq(npc.favor, before)
	assert_false(ctx.state.daily.action_condition_64)


## ACC-M06-SERVICE-C09：非原版港不能映射到港0，不抽港口重试随机。
func test_extension_port_rumor_diagnoses_before_random_draws() -> void:
	var ctx: FlowContext = context()
	ctx.data.rows_for_test(&"ports")[0]["key"] = "fixture:port:extension"
	await PubTreatRumorFlow.port_rumor(FacilityDialog.new(ctx), 0)
	assert_true(diagnosed(&"pub.treat_port_domain_missing"))
	assert_eq(random.bounds, [])
	assert_eq(ui.texts.size(), 0)


## ACC-M06-SERVICE-C09：零/负commerce真实请客仍付款，边界有诊断且不走传闻随机。
func test_nonpositive_commerce_treat_diagnoses_without_rumor_draws() -> void:
	for commerce: int in [0, -1]:
		var ctx: FlowContext = context()
		ctx.services.story = null
		ctx.state.port(0).commerce = commerce
		ui.choices = [Choice.answer(1)]
		await PubTreatFlow.run(ctx, 0)
		assert_true(diagnosed(&"pub.treat_commerce_invalid"))
		assert_eq(ctx.state.player.money, 997)
		assert_eq(random.bounds, [0x3FFF, 7], "请客 2AFF1 随机脸：R(3FFFh)、7CB9 的 R(7)")


## ACC-M06-SERVICE-C09：生产请客路径的strength截断与高值回绕，不能只测辅助函数。
func test_treat_strength_boundaries_reach_real_rumor_branch() -> void:
	# [瓶数, commerce, fallback bound]：0/1、100、10000三个商发展边界。
	var cases: Array[Array] = [[1, 201, 1300], [1, 200, 1288], [50, 100, 100], [50, 1, 12372]]
	for row: Array in cases:
		var bottles: int = row[0]
		var commerce: int = row[1]
		var expected_bound: int = row[2]
		var ctx: FlowContext = context()
		ctx.services.story = null
		ctx.state.port(0).commerce = commerce
		ctx.state.inventories[0].slot = 0
		ctx.state.inventories[0].cargo_goods_ids[0] = 0
		random.values = [0, 199, 0, 0, 0, 1]
		ui.choices = [Choice.answer(bottles)]
		var result: FlowResult = await PubTreatFlow.run(ctx, 0)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.player.money, 1000 - bottles * 3)
		# 契约 29：先抽 2AFF1 随机脸，再走传闻。
		assert_eq(random.bounds.slice(0, 6), [0x3FFF, 7, 200, expected_bound, 10, 5], str(row))
		assert_true(random.tags.has(&"pub.treat.goods_region"))


## ACC-M06-SERVICE-C10：未知objective仅省略该正文，货物/坐标独立且完成后消费请求。
func test_invalid_objective_diagnoses_without_blocking_cargo_coordinates_or_completion() -> void:
	for objective: int in [-1, 10, 255]:
		var ctx: FlowContext = context()
		for slot: int in range(1, 10):
			var member: Fleet = Fleet.from_dict(ctx.state.fleets[0].to_dict())
			member.slot = slot
			member.uid = 5000 + slot
			member.status_condition_0 = false
			ctx.state.fleets.append(member)
		var npc: PubNpc = ctx.state.pub_npcs[0]
		npc.investigation_target = 0
		npc.investigation_class = 1
		npc.investigation_days = 0
		var fleet: Fleet = NationDomain.fleet_at(ctx.state, 5)
		fleet.status_condition_0 = true
		fleet.admiral_id = 1
		fleet.objective = objective
		fleet.goods_id = 0
		fleet.world_x = 0
		fleet.world_y = 583
		var before: Dictionary = fleet.to_dict()
		var world: Dictionary = ctx.state.world.to_dict()
		var result: FlowResult = await ctx.services.fleet.run_pub_investigation(ctx, npc.id)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_true(diagnosed(&"fleet.investigation_objective_invalid"))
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
		assert_eq(npc.investigation_target, -1)
		assert_eq(npc.investigation_days, 255)
		assert_eq(random.bounds, [])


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
