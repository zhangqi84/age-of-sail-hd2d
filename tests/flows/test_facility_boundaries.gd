# gdlint: disable=max-public-methods
# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


## ACC-M06-SERVICE-C32
func test_defection_preserves_high_identity_rank_and_gift_count() -> void:
	var ctx: FlowContext = context()
	ui.choices = [Choice.answer(1)]
	var hero: Person = ctx.services.economy.hero()
	hero.nation_id = 1
	hero.national_command_modifier = true
	var nation: NationState = ctx.state.nations[0]
	nation.capital_port_id = 0
	nation.target_nation = 7
	nation.gold_aid_thousands = 5
	nation.aid_accumulator = 9
	nation.aid_ship_type_id = 1
	nation.aid_ship_count = 4
	var fame: HeroFame = BattleWorldCommit.fame(ctx.state)
	fame.relations[0] = 0
	fame.relations[1] = 40
	fame.rank = 3
	await PalaceDefectFlow.run(ctx, 0)
	assert_eq([hero.nation_id, hero.national_command_modifier], [0, true])
	assert_eq([fame.relations[0], fame.relations[1], fame.rank], [100, 10, 3])
	assert_eq(
		[
			nation.target_nation,
			nation.gold_aid_thousands,
			nation.aid_accumulator,
			nation.aid_ship_type_id,
			nation.aid_ship_count
		],
		[6, 0, 0, -1, 4]
	)
	assert_eq(ctx.state.player_fleet().home_port_id, 0)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M06-SERVICE-C32
func test_defection_no_keeps_everything() -> void:
	var ctx: FlowContext = context()
	ctx.state.nations[0].capital_port_id = 0
	ui.choices = [Choice.cancel()]
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await PalaceDefectFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.to_dict(), before)


## ACC-M06-BANK-C12
func test_gold_load_during_display_cannot_pay_either_state() -> void:
	var ctx: FlowContext = context()
	ctx.state.nations[0].capital_port_id = 0
	ctx.state.nations[0].gold_aid_thousands = 2
	var old: GameState = ctx.state
	var before: int = old.player.money
	ui.on_show = func() -> void: ctx.state = GameState.from_dict(old.to_dict())
	var result: FlowResult = await PalaceGoldFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(old.player.money, before)
	assert_eq(ctx.state.player.money, before)
	assert_eq(old.nations[0].gold_aid_thousands, 2)
	ui.on_show = Callable()


func prepare_gift(ctx: FlowContext) -> void:
	ctx.state.nations[0].capital_port_id = 0
	ctx.state.nations[0].aid_ship_count = 2
	ctx.state.nations[0].aid_ship_type_id = 1
	ctx.state.party.person_ids[0] = 1
	ctx.state.person(1).post = Person.Post.FIRST_MATE
	ctx.state.port(0).order_days = 255


## ACC-M06-SHIPYARD-C20、ACC-X-STAGED-CANCEL-C18（RC-353 起命名框预填船型名，键盘改名照常生效）
func test_gift_name_rename_after_default_prompt_without_second_gift_or_payment() -> void:
	var ctx: FlowContext = context()
	prepare_gift(ctx)
	var named: Choice = Choice.answer()
	named.text = "赠船"
	# A3 ⑥ 王-13：船交付后先出船舶援助卡（收起即可），再进命名。
	ui.choices = [Choice.answer(0), named]
	var count: int = ctx.state.ships.size()
	var money: int = ctx.state.player.money
	var result: FlowResult = await PalaceShipFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.ships.size(), count + 1)
	assert_eq(ctx.state.nations[0].aid_ship_count, 1)
	assert_eq(ctx.state.ship(result.value).custom_name, "赠船")
	assert_eq(ctx.services.fleet.descriptor(result.value).activity, 2)
	assert_eq(ShipRules.inventory(ctx.state, result.value).delivery_port_id, 0)
	assert_eq(ShipRules.inventory(ctx.state, result.value).captain_id, -1)
	assert_eq(ctx.state.player.money, money)
	assert_eq(ctx.state.port(0).order_days, 0)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))
	assert_eq(ui.texts.size(), 3)
	assert_eq(ui.texts[0].id, FacilityText.message(464).id)
	assert_eq(ui.texts[0].args.size(), 1)
	var type_ref: TextRef = ui.texts[0].args[0] if not ui.texts[0].args.is_empty() else null
	assert_not_null(type_ref)
	if type_ref != null:
		assert_eq(type_ref.id, StringName(ctx.data.ship_type(1).name_text_id))
	assert_eq(ui.texts[1].id, FacilityText.message(552).id)
	assert_eq(ui.texts[2].id, FacilityText.message(463).id)
	assert_eq(ui.name_prompts.size(), 1)
	assert_eq(ui.name_prompts[0].id, FacilityText.message(555).id)
	assert_true(ui.menus[0] is InfoCardSpec, "命名前出船舶援助卡")
	var acquisitions: int = 0
	for event: GameEvent in ctx.events.history():
		if event.type == &"fleet.ship_acquired":
			acquisitions += 1
			var source: StringName = event.data.source
			assert_eq(source, &"palace")
	assert_eq(acquisitions, 1)


## ACC-M06-SHIPYARD-C20、ACC-X-STAGED-CANCEL-C18
## RC-353（P0，DEC-SHIP-NAME-DEFAULT）：命名框预填船型名；“返回”或没改就确认（空提交）都沿用默认名放行，
## custom_name 不写、显示回退船型名；只问一次，不二次赠船、不扣钱。原版 555 强制命名重问，只用鼠标出不去。
func test_gift_name_back_or_empty_submit_keeps_type_name() -> void:
	for answer: Choice in [Choice.cancel(), _empty_submit()]:
		var ctx: FlowContext = context()
		prepare_gift(ctx)
		ui.choices = [Choice.answer(0), answer]
		var money: int = ctx.state.player.money
		var result: FlowResult = await PalaceShipFlow.run(ctx, 0)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var ship: Ship = ctx.state.ship(result.value)
		assert_not_null(ship)
		if ship == null:
			continue
		assert_eq(ship.custom_name, "", "沿用默认名，不写自定义名")
		var shown: TextRef = RenameShipFlow.current_name(ship, ctx.data)
		assert_not_null(shown, "显示回退船型名")
		if shown != null:
			assert_eq(shown.id, StringName(ctx.data.ship_type(1).template_name_text_id))
		assert_eq(ui.name_prompts.size(), 1, "只问一次")
		assert_eq(ui.name_initials.size(), 1)
		var initial: TextRef = ui.name_initials[0]
		assert_not_null(initial, "命名框预填船型名")
		if initial != null:
			assert_eq(initial.id, StringName(ctx.data.ship_type(1).template_name_text_id))
		assert_eq(ctx.state.nations[0].aid_ship_count, 1, "不二次赠船")
		assert_eq(ctx.state.player.money, money)
		assert_eq(ui.texts.size(), 3, "接着照常说 552、463")


static func _empty_submit() -> Choice:
	var choice: Choice = Choice.answer(RenameShipFlow.EMPTY_SUBMIT)
	choice.text = ""
	return choice


## ACC-M07-SHIPS-C24、ACC-M06-SHIPYARD-C21
func test_gift_no_captain_same_port_pending_or_no_quota_do_not_allocate() -> void:
	for cause: int in 3:
		var ctx: FlowContext = context()
		prepare_gift(ctx)
		if cause == 0:
			ctx.state.party.person_ids.fill(-1)
		elif cause == 1:
			ctx.state.inventories[0].delivery_port_id = 0
		else:
			ctx.state.nations[0].aid_ship_count = 0
		var count: int = ctx.state.ships.size()
		var quota: int = ctx.state.nations[0].aid_ship_count
		await PalaceShipFlow.run(ctx, 0)
		assert_eq(ctx.state.ships.size(), count)
		assert_eq(ctx.state.nations[0].aid_ship_count, quota)
		assert_eq(ui.texts[-1].id, FacilityText.message(532 if cause == 0 else 461).id)


## ACC-M06-SERVICE-C27
func test_church_new_visit_resets_prayer_and_wrong_religion_has_no_rng() -> void:
	var ctx: FlowContext = context()
	ctx.services.economy.hero().nation_id = 0
	var rng: TestSequenceRng = TestSequenceRng.new([0, 1])
	ctx.rng.main = rng
	await ChurchPrayFlow.run(ctx, 0)
	await ChurchPrayFlow.run(ctx, 0)
	ctx.services.economy.end_facility()
	await ChurchPrayFlow.run(ctx, 0)
	assert_eq(rng.bounds, [2, 2])
	ctx.services.economy.hero().nation_id = 2
	await ChurchPrayFlow.run(ctx, 0)
	assert_eq(rng.bounds, [2, 2])


## ACC-M06-SERVICE-C28
func test_donation_zero_cancel_q11_and_subthreshold_keep_exact_rng() -> void:
	for case: int in 4:
		var ctx: FlowContext = context()
		ctx.services.economy.hero().nation_id = 0
		ctx.services.economy.hero().luck = 30
		ctx.state.player.money = 1100 if case == 2 else 1000
		var answer: Choice = Choice.answer(0 if case == 0 else 100)
		answer.cancelled = case == 1
		ui.choices = [answer]
		var rolls: Array[int] = []
		if case == 3:
			rolls.append(1)
		var rng: TestSequenceRng = TestSequenceRng.new(rolls)
		ctx.rng.main = rng
		await ChurchDonateFlow.run(ctx, 0)
		assert_eq(ctx.services.economy.hero().luck, 30)
		assert_eq(rng.bounds, [5] if case == 3 else [])
		assert_eq(ctx.state.player.money, 900 if case == 3 else 1000)


## ACC-M06-SERVICE-C29
## 中文592A/5597：原版金额框只认回车，Esc不处理，不能取消；现代取消与输入0回车结果相同。
func test_donation_cancel_matches_entering_zero_without_diagnostic() -> void:
	var states: Array[Dictionary] = []
	var codes: Array[String] = []
	for cancelled: bool in [false, true]:
		var ctx: FlowContext = context()
		ctx.state.player.money = 1000
		var answer: Choice = Choice.answer(0 if not cancelled else 100)
		answer.cancelled = cancelled
		ui.choices = [answer]
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		Diagnostics.clear()
		await ChurchDonateFlow.run(ctx, 0)
		assert_eq(rng.bounds, [] as Array[int])
		assert_eq(ctx.state.player.money, 1000)
		var seen: Array = Diagnostics.history().map(
			func(row: Dictionary) -> Variant: return row["code"]
		)
		assert_false(seen.has(&"church.amount_cancel_unverified"), "取消不再报未核诊断")
		codes.append(str(seen))
		states.append(ctx.state.to_dict())
	assert_eq(codes[1], codes[0], "取消与输入0回车诊断一致")
	assert_eq(states[1], states[0], "取消与输入0回车状态一致")


## ACC-M06-SERVICE-C30
func test_fortune_rejected_or_poor_never_charges() -> void:
	for poor: bool in [false, true]:
		var ctx: FlowContext = context()
		ctx.state.player.money = 49 if poor else 50
		ui.choices = [Choice.answer(1 if poor else 0)]
		var result: FlowResult = await FortuneLifeFlow.run(ctx, 0)
		assert_eq(ctx.state.player.money, 49 if poor else 50)
		var leave: bool = result.data.leave_facility
		assert_eq(leave, poor)


## ACC-M06-SERVICE-C31
func test_fortune_career_byte_level_and_rank9_read_adjacent_word() -> void:
	var ctx: FlowContext = context()
	ctx.state.player.money = 50
	ui.choices = [Choice.answer(1)]
	var hero: Person = ctx.services.economy.hero()
	hero.nav_level = 255
	hero.nav_exp = 9721
	hero.battle_level = 0
	hero.battle_exp = 1
	hero.nation_id = 0
	var fame: HeroFame = BattleWorldCommit.fame(ctx.state)
	fame.rank = 9
	fame.trade = 40000
	fame.piracy = 0
	fame.adventure = 0
	await FortuneCareerFlow.run(ctx, 0)
	# 主导 11-16（DEC-MODERNIZE，用户 11-16 对签文卡的意见）：原句不再逐句念，参数改在签文卡两栏里逐项核。
	var rows: Array = _fortune_rows()
	assert_eq(rows.size(), 3, "航海、战斗、爵位三行")
	assert_eq(_fortune_value(rows, 0).args, [65535], "航海按字节等级")
	assert_eq(_fortune_value(rows, 1).args, [65535], "战斗按字节等级")
	assert_eq(_fortune_value(rows, 2).args, [14400], "爵位9读相邻字")
	assert_eq(ctx.state.player.money, 0)


## ACC-M06-SERVICE-C31
func test_fortune_love_uses_first_eligible_and_only_high_favor_name() -> void:
	for favor: int in [49, 50, 79, 80]:
		var ctx: FlowContext = context()
		ctx.state.player.money = 50
		ui.choices = [Choice.answer(1)]
		ctx.state.pub_npcs.clear()
		var npc: PubNpc = PubNpc.new()
		npc.port_id = 0
		npc.eligible = true
		npc.favor = favor
		npc.name_text_id = "test:npc"
		ctx.state.pub_npcs.append(npc)
		await FortuneLoveFlow.run(ctx, 0)
		# 签文卡：末尾短评仍是原句（高好感带名字），两栏只在热恋时点名（主导 11-16，见上）。
		var message: int = 326 if favor >= 80 else 327 if favor >= 50 else 328
		var card: InfoCardSpec = _fortune_card()
		var comment: TextRef = _fortune_comment(card)
		assert_eq(comment.id, FacilityText.message(message).id)
		assert_eq(comment.args.size(), 1 if favor >= 80 else 0)
		var rows: Array = _fortune_rows()
		assert_eq(rows.size(), 2 if favor >= 80 else 1, "只有热恋点名")
		assert_eq(
			_fortune_value(rows, rows.size() - 1).id,
			FortuneCard.tier("favor", message - 326).id,
			"好感档"
		)


## ACC-M06-TRADE-C48
func test_shop_secret_hours_and_duplicate_category_seven_boundary() -> void:
	var ctx: FlowContext = context()
	ctx.state.port(0).shop_item_ids = [0, -1, 1]
	ctx.state.port(0).secret_item_id = 2
	for tick: int in [5, 6, 11, 12]:
		ctx.state.calendar.tick = tick
		assert_eq(ctx.services.economy.item_shop_offers(0), [2] if tick in [6, 11] else [0, 1])
	ctx.state.party.item_ids[0] = 0
	var rows: Array = ctx.data.rows_for_test(&"items")
	rows[0].category = 6
	assert_eq(ctx.services.economy.item_purchase_failure(0), &"duplicate")
	rows[0].category = 7
	rows[0].price_hundreds = 0
	assert_eq(ctx.services.economy.item_purchase_failure(0), &"")


## ACC-M06-TRADE-C47
func test_shop_reject_counter_exact_luck_and_second_no_preserve_item_and_rng() -> void:
	for second: bool in [false, true]:
		var ctx: FlowContext = context()
		ctx.state.party.item_ids.fill(-1)
		ctx.state.party.item_ids[4] = 0
		ctx.state.items[0].equipped = false
		ctx.state.items[0].rating_or_discovery = 1
		var rows: Array = ctx.data.rows_for_test(&"items")
		rows[0].price_hundreds = 3
		ctx.services.economy.hero().luck = 25
		ctx.services.economy.hero().charm = 200
		ctx.state.player.money = 0
		ui.choices = [
			Choice.answer(0), Choice.answer(0), Choice.answer(1 if second else 0), Choice.cancel()
		]
		var rng: TestSequenceRng = TestSequenceRng.new([25])
		ctx.rng.main = rng
		await ItemShopSellFlow.run(ctx, 0)
		assert_eq(rng.bounds, [100])
		assert_eq(ctx.state.player.money, 200 if second else 0)
		assert_eq(ctx.state.party.item_ids[4], -1 if second else 0)
		assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M06-SERVICE-C25
func test_lodge_opposite_pub_filter_no_duel_and_nested_cancel() -> void:
	var ctx: FlowContext = context()
	for person: Person in ctx.state.persons:
		person.fleet_interaction_eligible = false
	var target: Person = ctx.state.person(1)
	target.fleet_interaction_eligible = true
	target.pub_visible = false
	target.port_id = 0
	target.fleet_link = Person.FleetLink.NONE
	ui.choices = [Choice.answer(1), Choice.cancel(), Choice.cancel()]
	await LodgeGossipFlow.run(ctx, 0)
	assert_eq(ui.menus.size(), 3)
	assert_eq(ui.menus[1].options.size(), 2)
	assert_eq(ui.menus[1].options[0].value, 0)
	assert_eq(ui.menus[1].options[1].value, 1)


## DEC-LODGE-EMPTY-NOTICE（RC-159）：名单为空时说一句提示、等确认后回根菜单，不出菜单、不改状态。
func test_lodge_gossip_empty_list_says_nobody_and_returns() -> void:
	var ctx: FlowContext = context()
	for person: Person in ctx.state.persons:
		person.fleet_interaction_eligible = false
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await LodgeGossipFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ui.menus.size(), 0, "名单为空不出菜单")
	assert_eq(ui.texts.size(), 1)
	assert_eq(ui.texts[0].id, &"ui:lodge.nobody")
	assert_eq(ctx.state.to_dict(), before)


## ACC-M06-SERVICE-C26
func test_lodge_port_info_never_charges_or_requires_free_roster() -> void:
	var ctx: FlowContext = context()
	for nation: NationState in ctx.state.nations:
		nation.capital_port_id = 1
	ctx.state.party.person_ids.fill(0)
	ctx.state.player.money = 0
	var before: Dictionary = ctx.state.to_dict()
	await LodgePortInfoFlow.run(ctx, 0)
	# A3 旅-07：支持度改为一张信息卡（任意键收起），不再进对白框。
	assert_eq(ui.menus.size(), 1)
	assert_eq(ui.menus[0].id, InfoCardSpec.MENU)
	assert_eq(ctx.state.to_dict(), before)


## ACC-M06-SERVICE-C26
## RC-108（RCW-0053）：海港支持度是一页、一次确认（中文 2DE53 一窗画完两行标题与六国支持，
## 末尾只调继续标记 1fea:490B），看完立即回到旅馆菜单，下一项照常可选；不推进时间、不取随机。
func test_lodge_port_info_returns_to_lodge_menu_after_single_confirm() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "facility.lodge", "choose": 1},
			{"expect": "info.card"},
			{"expect": "facility.lodge", "choose": 1},
			{"expect": "info.card"},
			{"expect": "facility.lodge", "cancelled": true}
		],
		fail_test
	)
	var ctx: FlowContext = FlowContext.new(
		state, data, input, events, Services.for_state(state, data, events)
	)
	for nation: NationState in ctx.state.nations:
		nation.capital_port_id = 1
	ctx.rng.main.set_trace(true)
	# RC-151：补给定价港在存档里，夹具当作已进港 0。
	ctx.services.economy.begin_harbor_supply(0)
	var before: Dictionary = ctx.state.to_dict()
	var result: FlowResult = await FacilityMenuFlow.run(ctx, &"lodge", 0)
	assert_eq(input.remaining(), 0, "每次支持度只等一次确认，随后回到旅馆菜单")
	assert_ne(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(input.menus.size(), 5, "旅馆菜单三次，中间两张支持度卡")
	for menu: MenuSpec in input.menus:
		if menu.id == &"facility.lodge":
			assert_true(menu.options[1].enabled)
	assert_true(ctx.rng.main.trace().is_empty())
	assert_eq(ctx.state.to_dict(), before)


## ACC-M07-PEOPLE-C23、ACC-M07-PEOPLE-C25、ACC-M06-SERVICE-C25
func test_lodge_hire_ignores_pub_loyalty_gate_and_keeps_committed_roster() -> void:
	var ctx: FlowContext = context()
	var target: Person = ctx.state.person(1)
	target.post = Person.Post.UNEMPLOYED
	target.fleet_link = Person.FleetLink.NONE
	target.port_id = 0
	target.loyalty = 0
	target.nav_level = 0
	target.battle_level = 0
	ctx.state.party.person_ids.fill(-1)
	ctx.services.economy.hero().nav_level = 10
	ctx.services.economy.hero().battle_level = 10
	ctx.services.economy.hero().leadership = 100
	var rng: TestSequenceRng = TestSequenceRng.new([0, 2])
	ctx.rng.main = rng
	ui.choices = [Choice.answer(1)]
	var money: int = ctx.state.player.money
	var accepted: bool = await LodgeGossipFlow.hire(FacilityDialog.new(ctx), 1, 0)
	assert_true(accepted)
	assert_eq(rng.bounds, [20, 3])
	assert_eq(ctx.state.party.person_ids[0], 1)
	assert_eq(ctx.state.party.wages_tens[0], 3)
	assert_eq(ctx.state.player.money, money)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M07-PEOPLE-C23、ACC-M06-SERVICE-C25
func test_lodge_full_roster_rejects_before_random() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.person_ids.fill(0)
	ctx.state.person(1).post = Person.Post.UNEMPLOYED
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	assert_false(await LodgeGossipFlow.hire(FacilityDialog.new(ctx), 1, 0))
	assert_eq(rng.bounds.size(), 0)
	assert_eq(ui.texts[-1].id, FacilityText.message(140).id)


## ACC-M06-TRADE-C46
func test_shop_insufficient_price_is_checked_after_confirmation() -> void:
	var ctx: FlowContext = context()
	ctx.state.party.item_ids.fill(-1)
	ctx.state.port(0).shop_item_ids = [0, -1, -1]
	ctx.state.calendar.tick = 30
	ctx.state.player.money = 1
	var rows: Array = ctx.data.rows_for_test(&"items")
	rows[0].price_hundreds = 1
	ui.choices = [Choice.answer(0), Choice.answer(1), Choice.cancel()]
	await ItemShopBuyFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 1)
	assert_eq(ctx.state.party.item_ids[0], -1)
	# 中文2ECFB 的 240＋价格＋241：A3 问题 12 起对白只留一句（物品名），价格在金额卡上。
	var question: TextRef = ui.questions[0]
	assert_eq(question.id, &"ui:facility.say.item_shop.price")
	assert_eq(question.args.size(), 1, "对白不带价格")
	assert_eq(ui.texts[1].id, FacilityText.message(239).id)


## ACC-M06-SERVICE-C30
func test_fortune_no_confirmation_when_poor_does_not_exit_parent() -> void:
	var ctx: FlowContext = context()
	ctx.state.player.money = 0
	ui.choices = [Choice.answer(0)]
	var result: FlowResult = await FortuneLifeFlow.run(ctx, 0)
	var leave: bool = result.data.leave_facility
	assert_false(leave)
	assert_eq(ctx.state.player.money, 0)


## ACC-M06-BANK-C12
func test_gold_hint_uses_thousands_and_defection_wait_precedes_commit() -> void:
	var ctx: FlowContext = context()
	ctx.state.nations[0].capital_port_id = 0
	ctx.state.nations[0].gold_aid_thousands = 2
	await PalaceGoldFlow.run(ctx, 0)
	assert_eq(ui.texts[0].id, FacilityText.message(462).id)
	assert_eq(ui.texts[0].args, [2])
	assert_eq(ui.texts[1].id, FacilityText.message(463).id)
	ui.texts.clear()
	ui.choices = [Choice.answer(1)]
	ctx.services.economy.hero().nation_id = 1
	var old: GameState = ctx.state
	ui.on_show = func() -> void:
		if ui.texts[-1].id == FacilityText.message(460).id:
			ctx.state = GameState.from_dict(old.to_dict())
	var result: FlowResult = await PalaceDefectFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(old.person(old.player.hero_id).nation_id, 1)
	ui.on_show = Callable()


## ACC-M06-SHIPYARD-C22
func test_gift_acquired_event_load_cannot_modify_new_state() -> void:
	var ctx: FlowContext = context()
	prepare_gift(ctx)
	var old: GameState = ctx.state
	var replacement: GameState = GameState.from_dict(old.to_dict())
	var before: Dictionary = replacement.to_dict()
	var on_acquired: Callable = func(event: GameEvent) -> void:
		if event.type == &"fleet.ship_acquired":
			ctx.state = replacement
			ctx.services = Services.for_state(replacement, ctx.data, ctx.events)
	ctx.events.emitted.connect(on_acquired)
	var result: FlowResult = await PalaceShipFlow.run(ctx, 0)
	ctx.events.emitted.disconnect(on_acquired)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(replacement.to_dict(), before)
	assert_eq(old.nations[0].aid_ship_count, 2)
	assert_eq(old.port(0).order_days, 255)


## ACC-M07-SHIPS-C24、ACC-M06-SHIPYARD-C21
func test_gift_full_active_fleet_rejects_with_531_without_reservation() -> void:
	var ctx: FlowContext = context()
	prepare_gift(ctx)
	for slot: int in ShipRules.ACTIVE_CAPACITY:
		var desc: FleetShip = FleetShip.new()
		desc.slot = slot
		desc.activity = 1
		ctx.state.player_fleet().ships.append(desc)
	var before: Dictionary = ctx.state.to_dict()
	await PalaceShipFlow.run(ctx, 0)
	assert_eq(ui.texts[-1].id, FacilityText.message(531).id)
	assert_eq(ctx.state.to_dict(), before)
	assert_eq(ui.name_prompts.size(), 0)


## ACC-M06-SHIPYARD-C22
func test_gift_464_wait_load_precedes_all_allocation_and_quota_writes() -> void:
	var ctx: FlowContext = context()
	prepare_gift(ctx)
	var old: GameState = ctx.state
	var before: Dictionary = old.to_dict()
	ui.on_show = func() -> void: ctx.state = GameState.from_dict(before)
	var result: FlowResult = await PalaceShipFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(ui.texts[0].id, FacilityText.message(464).id)
	assert_eq(old.to_dict(), before)
	assert_eq(ctx.state.to_dict(), before)
	ui.on_show = Callable()


## ACC-M06-TRADE-C46
func test_shop_buy_empty_money_full_bag_and_confirmation_no_never_commit() -> void:
	for cause: int in 3:
		var ctx: FlowContext = context()
		ctx.state.player.money = 0 if cause == 0 else 1000
		ctx.state.party.item_ids.fill(0 if cause == 1 else -1)
		ctx.state.port(0).shop_item_ids = [0, -1, -1]
		ctx.state.calendar.tick = 30
		ui.choices = [Choice.answer(0), Choice.answer(0), Choice.cancel()]
		var before: Dictionary = ctx.state.to_dict()
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		await ItemShopBuyFlow.run(ctx, 0)
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(rng.bounds, [])
		if cause < 2:
			assert_eq(ui.texts[-1].id, FacilityText.message(236 + cause).id)
			assert_eq(ui.menus.size(), 0)
		else:
			assert_eq(ui.questions.size(), 1)
			assert_eq(ui.questions[0].id, &"ui:facility.say.item_shop.price")


## ACC-M06-TRADE-C47
func test_shop_sell_empty_bag_equipped_and_zero_rating_never_quote_or_commit() -> void:
	for cause: int in 3:
		var ctx: FlowContext = context()
		ctx.state.party.item_ids.fill(-1)
		if cause != 0:
			ctx.state.party.item_ids[0] = 0
		ctx.state.items[0].equipped = cause == 1
		ctx.state.items[0].rating_or_discovery = 0 if cause == 2 else 1
		ui.choices = [Choice.answer(0), Choice.cancel()]
		var before: Dictionary = ctx.state.to_dict()
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		await ItemShopSellFlow.run(ctx, 0)
		var message: int = [243, 333, 929][cause]
		var found: bool = false
		for ref: TextRef in ui.texts:
			found = found or ref.id == FacilityText.message(message).id
		assert_true(found)
		assert_eq(ui.questions.size(), 0)
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(rng.bounds, [])
		if cause == 1:
			# RC-177 现代化改动（DEC-MODERNIZE）：佩戴中的灰显并附注，说明沿用 333；界面点不动，选中路径仍拒卖。
			var row: MenuOption = ui.menus[0].options[0]
			assert_false(row.enabled)
			assert_eq(row.note.id, &"ui:item_shop.equipped")
			assert_eq(row.hint[0].id, FacilityText.message(333).id)


## ACC-M06-BANK-C14
func test_guild_no_and_poor_keep_money_and_cached_information() -> void:
	for poor: bool in [false, true]:
		var ctx: FlowContext = context()
		ctx.state.player.money = 99 if poor else 100
		ui.choices = [Choice.answer(0), Choice.answer(1 if poor else 0)]
		var before: Dictionary = ctx.state.to_dict()
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		await GuildCountryInfoFlow.run(ctx, 0)
		assert_eq(ui.texts[-1].id, FacilityText.message(163 if poor else 87).id)
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(rng.bounds, [])


## ACC-M07-PEOPLE-C25、ACC-M06-SERVICE-C25
func test_lodge_hire_no_and_qualification_failure_keep_roster_and_wage() -> void:
	for qualified: bool in [false, true]:
		var ctx: FlowContext = context()
		var target: Person = ctx.state.person(1)
		target.post = Person.Post.UNEMPLOYED
		target.fleet_link = Person.FleetLink.NONE
		target.nav_level = 0
		target.battle_level = 0
		ctx.state.party.person_ids.fill(-1)
		var hero: Person = ctx.services.economy.hero()
		hero.nav_level = 10 if qualified else 0
		hero.battle_level = 10 if qualified else 0
		hero.leadership = 100
		var rolls: Array[int] = [0]
		if qualified:
			rolls.append(2)
		var rng: TestSequenceRng = TestSequenceRng.new(rolls)
		ctx.rng.main = rng
		ui.choices = [Choice.answer(0)]
		var before: Dictionary = ctx.state.to_dict()
		assert_false(await LodgeGossipFlow.hire(FacilityDialog.new(ctx), 1, 0))
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(ui.texts[-1].id, FacilityText.message(143 if qualified else 145).id)
		assert_eq(rng.bounds, [20, 3] if qualified else [20])


## 本用例最后一张签文卡（占卜 A3 ④）。
func _fortune_card() -> InfoCardSpec:
	var found: InfoCardSpec = null
	for menu: MenuSpec in ui.menus:
		if menu is InfoCardSpec:
			found = menu as InfoCardSpec
	return found


func _fortune_rows() -> Array:
	var card: InfoCardSpec = _fortune_card()
	if card == null:
		return []
	for section: Dictionary in card.sections:
		if section["kind"] == InfoCardSpec.PAIRS:
			return section["rows"]
	return []


func _fortune_value(rows: Array, row: int) -> TextRef:
	var cells: Array = rows[row]
	var value: TextRef = cells[1]
	return value


func _fortune_comment(card: InfoCardSpec) -> TextRef:
	for section: Dictionary in card.sections:
		if section["kind"] == InfoCardSpec.LINES:
			var lines: Array = section["rows"]
			var line: TextRef = lines[0]
			return line
	return null
