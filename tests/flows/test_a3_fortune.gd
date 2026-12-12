# 验收：无（A3 ④ 占-03 选伙伴名单＋人物卡、占-04 签文卡，定稿帧 09；规则与扣费不变）
# 四种占卜交费后占卜师只说一句引子，再出一张居中卷轴卡：运势图案、运势名、“项目｜值”两栏（数值取规则层），末尾原版短评；
# 事业运海盗只两行；
# 朋友运选伙伴走名单＋人物卡（detail &"person"）。
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	ctx.state.player.money = 1000
	return ctx


func _cards() -> Array[InfoCardSpec]:
	var result: Array[InfoCardSpec] = []
	for menu: MenuSpec in ui.menus:
		if menu is InfoCardSpec:
			result.append(menu as InfoCardSpec)
	return result


func _pairs(card: InfoCardSpec) -> Array:
	for section: Dictionary in card.sections:
		if section["kind"] == InfoCardSpec.PAIRS:
			return section["rows"]
	return []


func _comment(card: InfoCardSpec) -> TextRef:
	for section: Dictionary in card.sections:
		if section["kind"] == InfoCardSpec.LINES:
			var rows: Array = section["rows"]
			var line: TextRef = rows[0]
			return line
	return null


func _cell(rows: Array, row: int, index: int) -> TextRef:
	var cells: Array = rows[row]
	var ref: TextRef = cells[index]
	return ref


func test_card_spec_shape() -> void:
	var spec: InfoCardSpec = FortuneCard.life({"message": 304})
	assert_eq(spec.placement, InfoCardSpec.PLACE_CENTER, "签文卡居中")
	assert_eq(spec.backdrop, FortuneCard.BACKDROP, "卷轴卡底")
	assert_eq(spec.crest, &"icon_lg.fortune.life", "运势图案")
	assert_eq(spec.title.id, TextRef.ui("facility.fortune.life").id)
	var rows: Array = _pairs(spec)
	assert_eq(rows.size(), 1, "人生运只一行运气")
	assert_eq(_cell(rows, 0, 0).id, TextRef.ui("fortune.card.luck").id)
	assert_eq(_cell(rows, 0, 1).id, TextRef.ui("fortune.card.luck.2").id, "304 是“平”")
	assert_eq(_comment(spec).id, FacilityText.message(304).id, "短评是原句")


func test_career_rows_take_rule_numbers() -> void:
	var gap: Dictionary = {"nav_gap": 1240, "battle_gap": 380, "fame_message": 547, "fame_gap": 500}
	var rows: Array = _pairs(FortuneCard.career(gap))
	assert_eq(rows.size(), 3)
	assert_eq(_cell(rows, 0, 0).id, TextRef.ui("fortune.card.nav").id)
	assert_eq(_cell(rows, 0, 1).id, TextRef.ui("fortune.card.exp_gap").id)
	assert_eq(_cell(rows, 0, 1).args, [1240], "航海差数原样传给千分位格式")
	assert_eq(_cell(rows, 1, 1).args, [380])
	assert_eq(_cell(rows, 2, 1).id, TextRef.ui("fortune.card.fame_gap").id)
	assert_eq(_cell(rows, 2, 1).args, [500])
	assert_null(_comment(FortuneCard.career(gap)), "事业运原版无短评，不编")
	gap["fame_message"] = 754
	rows = _pairs(FortuneCard.career(gap))
	assert_eq(_cell(rows, 2, 1).id, TextRef.ui("fortune.card.fame_enough").id, "名声已够")


func test_love_names_only_high_favor_and_nobody_row() -> void:
	var name: TextRef = TextRef.of(&"test:npc")
	var high: Array = _pairs(FortuneCard.love({"message": 326, "name": name}))
	assert_eq(high.size(), 2, "热恋点名")
	assert_eq(_cell(high, 0, 1).id, name.id)
	assert_eq(_cell(high, 1, 1).id, TextRef.ui("fortune.card.favor.0").id)
	var mid: Array = _pairs(FortuneCard.love({"message": 327, "name": name}))
	assert_eq(mid.size(), 1, "有望不点名")
	assert_eq(_cell(mid, 0, 1).id, TextRef.ui("fortune.card.favor.1").id)
	var nobody: InfoCardSpec = FortuneCard.love({"message": 329, "npc_id": -1})
	assert_eq(_cell(_pairs(nobody), 0, 1).id, TextRef.ui("fortune.card.nobody").id)
	assert_eq(_comment(nobody).id, FacilityText.message(329).id)


func test_mates_rows_and_tier_clamp() -> void:
	var person: Person = Person.new()
	var rows: Array = _pairs(
		FortuneCard.mates({"luck_message": 82, "loyalty_message": 794}, person)
	)
	assert_eq(rows.size(), 3)
	assert_eq(_cell(rows, 1, 1).id, TextRef.ui("fortune.card.luck.4").id, "福星高照是大吉")
	assert_eq(_cell(rows, 2, 1).id, TextRef.ui("fortune.card.loyalty.1").id, "无好感")
	assert_eq(FortuneCard.tier("luck", 9).id, TextRef.ui("fortune.card.luck.4").id, "越档并入最高档")


func test_life_card_after_fee() -> void:
	var ctx: FlowContext = context()
	ui.choices = [Choice.answer(1)]
	await FortuneLifeFlow.run(ctx, 0)
	var cards: Array[InfoCardSpec] = _cards()
	assert_eq(cards.size(), 1, "人生运出一张签文卡")
	# 费用确认后只说一句引子（主导 11-16），不再逐句念 302..306 原句（原句在卡内短评）。
	for said: TextRef in ui.texts:
		for code: int in range(302, 307):
			assert_ne(said.id, FacilityText.message(code).id, "不逐句念原句")
	assert_eq(ui.texts[-1].id, TextRef.ui("fortune.card.intro").id)
	var kind: TextRef = ui.texts[-1].args[0]
	assert_eq(kind.id, TextRef.ui("facility.fortune.life").id, "引子带运势名")
	assert_eq(ctx.state.player.money, 950, "扣费不变")


func test_career_pirate_has_two_lines() -> void:
	var ctx: FlowContext = context()
	ctx.services.economy.hero().nation_id = 6
	ui.choices = [Choice.answer(1)]
	await FortuneCareerFlow.run(ctx, 0)
	var cards: Array[InfoCardSpec] = _cards()
	assert_eq(cards.size(), 1)
	var rows: Array = cards[0].sections[0]["rows"]
	assert_eq(rows.size(), 2, "海盗只念航海、战斗两句")


func test_mates_uses_person_pick_list() -> void:
	var ctx: FlowContext = context()
	var mate: int = -1
	for identifier: int in ctx.state.party.person_ids:
		if ctx.state.person(identifier) != null:
			mate = identifier
			break
	if mate < 0:
		ctx.state.party.person_ids[0] = 1
		mate = 1
	ui.choices = [Choice.answer(1), Choice.answer(mate)]
	await FortuneMatesFlow.run(ctx, 0)
	var pick: PickListSpec = null
	for menu: MenuSpec in ui.menus:
		if menu is PickListSpec:
			pick = menu as PickListSpec
	assert_not_null(pick, "选伙伴是名单＋人物卡")
	if pick != null:
		assert_eq(pick.detail, &"person")
		assert_eq(pick.rows.size(), pick.options.size())
		var tags: Array = pick.row(0)["tags"]
		assert_eq(tags.size(), 3)
	assert_eq(_cards().size(), 1, "朋友运念完出签文卡")


## 签文卡（InfoCardSpec）等待同 show_text：停留再久也不取随机，不改原版随机序列。
func test_card_wait_draws_no_random() -> void:
	var ctx: FlowContext = context()
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	ctx.ui = UiPort.new(ui, ctx.rng)
	var card_answer: Choice = Choice.answer(0)
	card_answer.wait_units = 3
	ui.choices = [Choice.answer(1), card_answer]
	await FortuneLifeFlow.run(ctx, 0)
	assert_eq(_cards().size(), 1)
	assert_eq(rng.bounds, [], "签文卡停留不取随机")
