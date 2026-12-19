# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest


class RecordingPubInput:
	extends ScriptedInteraction
	var prompts: Array[TextRef] = []
	var panels: Array[InfoPanelSpec] = []

	func set_prompt_panel(panel: InfoPanelSpec) -> void:
		panels.append(panel)

	func input_number(prompt: TextRef, minimum: int, maximum: int) -> Choice:
		prompts.append(prompt)
		return await super.input_number(prompt, minimum, maximum)


var scripted: RecordingPubInput


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	data._facilities = {"drinks": [{"id": 0, "price": 3, "name_text_id": "ui:drink"}]}
	state.port(0).drink_selector = 0
	state.port(0).commerce = 500
	state.person(0).charm = 90
	state.daily.action_condition_1 = false
	var events: EventBus = EventBus.new()
	scripted = RecordingPubInput.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


## ACC-M07-CONDITION-C05、ACC-M06-SERVICE-C01、ACC-X-STAGED-CANCEL-C25
func test_recruit_full_refund_still_sets_daily_flag_and_does_not_reset_visit_mood() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_number:ui:facility.say.pub.recruit_ask", "choose": 10},
			{"expect": "pub.crew.ship", "cancelled": true},
			{"expect": "confirm:ui:pub.confirm", "choose": 1},
		]
	)
	ctx.state.ship(2000).crew_capacity = 40
	ctx.services.fleet.descriptor(2000).crew = 0
	ctx.services.economy.begin_pub(0).atmosphere = 70
	var fees: Array[Dictionary] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"economy.fee_paid":
				fees.append(event.data)
	)
	var before: int = ctx.state.player.money
	await PubRecruitCrewFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, before)
	# A3 酒-05（分镜 4.7）：剩人确认卡带参谋头像、默认“否”，附注写未分配人数与退款额；退款走左下短讯。
	var price: int = PubRules.recruit_price(500)
	var card: ConfirmCardSpec = scripted.confirm_cards[-1]
	assert_true(card.default_no, "默认否")
	assert_not_null(card.caption, "附注行")
	if card.caption != null:
		assert_eq(String(card.caption.id), "ui:pub.crew.refund_note")
		var count: int = card.caption.args[0]
		assert_eq(count, 10)
	assert_eq(fees, [{"what": "recruit_refund", "money": price * 10}])
	assert_true(ctx.state.daily.action_condition_1)
	assert_eq(ctx.services.economy.pub_session(0).atmosphere, 70)
	ctx.services.economy.end_pub()
	assert_eq(ctx.services.economy.pub_session(0).atmosphere, 30)
	# RC-153：中文2AA11 余池退出问 23h“还剩下一些水手，不用了吗？”，不是解雇句 858。
	assert_eq(scripted.confirm_questions[-1].args, [35])
	assert_eq(scripted.remaining(), 0)


## RC-155 中文2AA6C/2A8EB：招募分配选船后直接进分配画面（DEC-CREW-ASSIGN-SCREEN），不弹参谋；
## 经典皮肤退回的面板仍按原版 2A8EB 画。
func test_recruit_distribution_assign_screen_without_advisor() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_number:ui:facility.say.pub.recruit_ask", "choose": 1},
			{"expect": "pub.crew.ship", "choose": 2000},
			{"expect": "pub.crew.assign", "choose": 11},
			{"expect": "pub.crew.ship", "cancelled": true},
		]
	)
	ctx.state.ship(2000).crew_capacity = 40
	ctx.state.ship(2000).custom_name = "法尔孔"
	ctx.services.fleet.descriptor(2000).crew = 10
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	inventory.sailing_crew_percent = 55
	inventory.secondary_crew_percent = 25
	inventory.captain_id = 0
	ctx.services.economy.begin_pub(0).atmosphere = 70
	await PubRecruitCrewFlow.run(ctx, 0)
	var spec: CrewAssignSpec = scripted.menus[-2] as CrewAssignSpec  # 最后一个是退出时的选船
	assert_eq(spec.id, CrewAssignSpec.MENU)
	assert_eq(spec.title.id, &"dos-zh:MAIN.EXE:byte:00048242")
	assert_eq(spec.title.args, ["法尔孔"])
	assert_eq(spec.ship_type, ctx.state.ship(2000).type_id)
	assert_eq(spec.captain.id, &"dos-zh:MAIN.EXE:byte:00048248")
	var person: TextRef = spec.captain.args[0]
	assert_eq(person.id, InformationText.person_name(ctx.state.person(0)).id)
	assert_eq(
		[spec.current, spec.pool, spec.minimum, spec.maximum, spec.capacity], [10, 1, 0, 11, 40]
	)
	assert_eq(spec.required, ctx.data.ship_type(ctx.state.ship(2000).type_id).min_crew)
	assert_eq(spec.ratios, [55, 25, 20])
	# 4826D：驾驶 10×55÷100=5，瞭望 10×25÷100=2，甲板余 3；总数改 11 时 6、2、3，待分配 0。
	assert_eq(spec.counts(10), [5, 2, 3])
	assert_eq(spec.counts(11), [6, 2, 3])
	assert_eq(spec.remaining(11), 0)
	assert_eq(spec.prompt.args, ["法尔孔", 11])
	# 经典皮肤退回的面板：船图位按船型键，船长行无条件画（2A96A），人数按选船时的原有人数画。
	var panel: InfoPanelSpec = spec.panel
	assert_eq(panel.picture, StringName("original:ship_type:%d:card" % spec.ship_type))
	var counts: Array = []
	for field: Dictionary in panel.fields:
		if field.has("columns"):
			var cells: Array = field["columns"]
			var first: TextRef = cells[0]
			if first.id == &"ui:pub.crew.panel.count":
				for cell: TextRef in cells:
					counts.append(cell.args[0])
	assert_eq(counts, [5, 2, 3])
	# 只有候选池不足 20 人时 7Ah“只募集了”由参谋说；分配时（2AA6C）不再走 909B。
	var shows: int = 0
	for entry: Array in scripted.portraits:
		if entry[0] != DialogPortrait.Kind.NONE:
			shows += 1
	# 气氛 70：候选池满 20 人，没有“只招到这么些人”那句，也就没有参谋（A3 酒-04 后不再有 121 句）。
	assert_eq(scripted.texts, scripted.appended, "只有追加的问句，没有等键的对白")
	assert_eq(shows, 0, "招募模式分配不弹参谋")
	assert_eq(ctx.services.fleet.descriptor(2000).crew, 11)
	assert_eq(scripted.remaining(), 0)


## DEC-CREW-ASSIGN-SCREEN：比例箭头即时写回（同 F49D，CrewRules.adjust_ratio 的轮转），画面再问一次；
## 取消回选船、人数不变，已改的比例保留。
func test_assign_ratio_arrows_write_back_and_cancel_keeps_ratio() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_number:ui:facility.say.pub.recruit_ask", "choose": 1},
			{"expect": "pub.crew.ship", "choose": 2000},
			{"expect": "pub.crew.assign", "choose": CrewAssignSpec.ratio_answer(1, 1)},
			{"expect": "pub.crew.assign", "choose": CrewAssignSpec.ratio_answer(2, -1)},
			{"expect": "pub.crew.assign", "cancelled": true},
			{"expect": "pub.crew.ship", "cancelled": true},
			{"expect": "confirm:ui:pub.confirm", "choose": 1},
		]
	)
	ctx.state.ship(2000).crew_capacity = 40
	ctx.services.fleet.descriptor(2000).crew = 10
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, 2000)
	inventory.sailing_crew_percent = 50
	inventory.secondary_crew_percent = 50
	ctx.services.economy.begin_pub(0).atmosphere = 70
	await PubRecruitCrewFlow.run(ctx, 0)
	var ratios: Array = []
	for menu: MenuSpec in scripted.menus:
		if menu is CrewAssignSpec:
			ratios.append((menu as CrewAssignSpec).ratios)
	# 瞭望 +1：甲板为 0，扣第三组驾驶 → [49,51,0]；甲板 −1 无效（已为 0）→ 不变。
	assert_eq(ratios, [[50, 50, 0], [49, 51, 0], [49, 51, 0]])
	assert_eq(CrewRules.ratios(inventory), [49, 51, 0])
	assert_eq(ctx.services.fleet.descriptor(2000).crew, 10)
	assert_eq(scripted.remaining(), 0)


func test_assign_ratio_answer_round_trips() -> void:
	for row: int in CrewAssignSpec.ROWS:
		for direction: int in [-1, 1]:
			var value: int = CrewAssignSpec.ratio_answer(row, direction)
			assert_lt(value, 0)
			assert_eq(CrewAssignSpec.ratio_of(value), [row, direction])
	assert_eq(CrewAssignSpec.ratio_of(0), [])
	assert_eq(CrewAssignSpec.ratio_of(7), [])
	assert_eq(CrewAssignSpec.ratio_of(-1), [])
	assert_eq(CrewAssignSpec.ratio_of(-8), [])


## ACC-M07-CONDITION-C04、ACC-M06-SERVICE-C01
func test_recruit_input_cancel_preserves_daily_flag_money_and_crew() -> void:
	var ctx: FlowContext = context(
		[
			{
				"expect": "input_number:ui:facility.say.pub.recruit_ask",
				"choose": 10,
				"cancelled": true
			}
		]
	)
	ctx.state.ship(2000).crew_capacity = 40
	ctx.services.fleet.descriptor(2000).crew = 0
	var before: Dictionary = ctx.state.to_dict()
	await PubRecruitCrewFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)


## ACC-M07-CONDITION-C05、ACC-M06-SERVICE-C03
func test_dismiss_cancel_input_retains_previous_ship_change() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "pub.crew.ship", "choose": 2000},
			{"expect": "input_number:ui:facility.say.pub.dismiss_ask", "choose": 5},
			{"expect": "confirm:ui:pub.confirm", "choose": 1},
			{"expect": "pub.crew.ship", "choose": 2000},
			{"expect": "input_number:ui:facility.say.pub.dismiss_ask", "cancelled": true},
			{"expect": "pub.crew.ship", "cancelled": true},
		]
	)
	ctx.state.ship(2000).crew_capacity = 40
	ctx.state.ship(2000).custom_name = "晨星"
	ctx.services.fleet.descriptor(2000).crew = 10
	ShipRules.inventory(ctx.state, 2000).crew_health = 80
	var before: int = ctx.state.player.money
	await PubDismissCrewFlow.run(ctx, 0)
	# A3 酒-06（主导 11-19）：问句去掉“(0-N)”范围，只带船名；上限由卡上滑条给。
	assert_eq(scripted.prompts[0].args, ["晨星"])
	assert_eq(scripted.panels.size(), 0, "解雇模式仍问 857，不画面板")
	# RC-154：中文2AAA8..2AAD2 解雇前先确认 35Ah，参数为减少的人数；列表退出直接返回不再问。
	assert_eq(scripted.confirm_questions.size(), 1)
	assert_eq(scripted.confirm_questions[0].args, [858, 5])
	assert_eq(ctx.services.fleet.descriptor(2000).crew, 5)
	assert_eq(ShipRules.inventory(ctx.state, 2000).crew_health, 80)
	assert_eq(ctx.state.player.money, before)
	assert_eq(scripted.remaining(), 0)


## RC-154：解雇确认选“否”不提交，回到选船；人数不变时不问。
func test_dismiss_declined_confirm_keeps_crew_and_unchanged_count_skips_confirm() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "pub.crew.ship", "choose": 2000},
			{"expect": "input_number:ui:facility.say.pub.dismiss_ask", "choose": 3},
			{"expect": "confirm:ui:pub.confirm", "choose": 0},
			{"expect": "pub.crew.ship", "choose": 2000},
			{"expect": "input_number:ui:facility.say.pub.dismiss_ask", "choose": 10},
			{"expect": "pub.crew.ship", "cancelled": true},
		]
	)
	ctx.state.ship(2000).crew_capacity = 40
	ctx.services.fleet.descriptor(2000).crew = 10
	await PubDismissCrewFlow.run(ctx, 0)
	assert_eq(scripted.confirm_questions.size(), 1)
	assert_eq(scripted.confirm_questions[0].args, [858, 7])
	assert_eq(ctx.services.fleet.descriptor(2000).crew, 10)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C04、ACC-X-STAGED-CANCEL-C25
func test_treat_cancel_then_payment_preserves_mood_and_missing_waitress_is_safe() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "input_number:ui:facility.say.pub.treat_ask", "cancelled": true},
			{"expect": "input_number:ui:facility.say.pub.treat_ask", "choose": 10},
			{"expect": "show_text:ui:pub.treat_reply"},
			{"expect": "show_text:" + String(PubText.message(37).id)},
			{"expect": "show_text:" + String(PubText.message(40).id)},
		]
	)
	ctx.state.person(0).luck = 100
	ctx.state.nations[0].strategy_mode = 3
	var rumor_rng: TestSequenceRng = TestSequenceRng.new([5, 2, 0, 1])
	ctx.rng.main = rumor_rng
	var before: int = ctx.state.player.money
	await PubTreatFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, before)
	assert_eq(rumor_rng.bounds, [] as Array[int])
	await PubTreatFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, before - 30)
	assert_eq(ctx.services.economy.pub_session(0).atmosphere, 66)
	# 契约 29（portrait-callsites.md 2AFF1）：扣款后先抽随机脸 R(3FFFh)、7CB9 零件组 R(7)，再走传闻随机。
	assert_eq(rumor_rng.bounds, [0x3FFF, 7, 200, 3] as Array[int])
	# 末位是当时已出的对白数：每次请客先追加一句老板问份数（A3 酒-07），所以比原来多 1、2。
	assert_eq(
		scripted.portraits,
		[
			[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, 1],
			[
				DialogPortrait.Kind.RANDOM,
				5 | 0xC000 | (2 << 16),
				DialogPortrait.Slot.LOWER_RIGHT,
				2
			],
			[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, 5]
		],
		"取消时只收起；成交时随机脸留到请客尾部结束"
	)
	Diagnostics.clear()
	assert_eq((await PubWaitressFlow.run(ctx, 0)).kind, FlowResult.Kind.CANCELLED)
	assert_eq((await PubWaitressFlow.run(ctx, 0)).kind, FlowResult.Kind.CANCELLED)
	assert_eq(Diagnostics.history().size(), 0)
	assert_eq(rumor_rng.bounds, [0x3FFF, 7, 200, 3] as Array[int])
	assert_eq(ctx.state.player.money, before - 30)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C06
func test_person_drink_stays_in_submenu_and_insufficient_cash_does_not_change_loyalty() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "pub.person", "choose": 1},
			{"expect": "pub.person.action", "choose": 0},
			{"expect": "pub.person.action", "choose": 0},
			{"expect": "show_text:ui:pub.treat_short"},
			{"expect": "pub.person.action", "cancelled": true},
			{"expect": "pub.person", "cancelled": true},
		]
	)
	var person: Person = ctx.state.person(1)
	person.pub_visible = true
	person.fleet_interaction_eligible = true
	person.fleet_link = Person.FleetLink.NONE
	person.port_id = 0
	person.loyalty = 90
	ctx.state.player.money = 5
	var fees: Array[Dictionary] = []
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"economy.fee_paid":
				fees.append(event.data)
	)
	await PubMeetFlow.run(ctx, 0)
	assert_eq(ctx.state.player.money, 2)
	assert_eq(person.loyalty, 100)
	# A3 酒-09（分镜 4.7）：请客花了多少走左下短讯，不进对白。
	assert_eq(fees.size(), 1)
	var guest: TextRef = fees[0]["name"]
	assert_eq(guest.id, InformationText.person_name(person).id)
	var first: TextRef = guest.args[0]
	assert_eq(first.id, person.first_name.id)
	var last: TextRef = guest.args[1]
	assert_eq(last.id, StringName(person.last_name_text_id))
	assert_eq(str(fees[0]["what"]), "person_treat")
	var paid: int = fees[0]["money"]
	assert_eq(paid, 3)
	assert_eq(scripted.remaining(), 0)
	# RC-168 现代化改动（DEC-MODERNIZE）：“请客”标价，钱不够时说明一杯的价钱。
	var treat: TextRef = scripted.menus[1].options[0].note
	assert_eq(treat.id, &"ui:pub.treat_price")
	var price: int = treat.args[0]
	assert_eq(price, 3)
	var short: TextRef = scripted.texts[-1]
	assert_eq(short.id, &"ui:pub.treat_short")
	assert_eq(short.args, [3])


## A3 酒-08（分镜 4.7，同旅-03）：闲聊名单是名单＋人物卡，卡上三个钮（请客附一杯价钱、交谈、雇用）；
## 按卡上的“请客”钮直接付一杯、回名单。
func test_meet_roster_card_actions() -> void:
	var ctx: FlowContext = context([])
	var person: Person = ctx.state.person(1)
	person.pub_visible = true
	person.fleet_interaction_eligible = true
	person.fleet_link = Person.FleetLink.NONE
	person.port_id = 0
	var listed: Array[int] = PubMeetFlow.candidates(ctx, 0)
	var options: Array[MenuOption] = [MenuOption.make(1, person.first_name)]
	var spec: PickListSpec = PubMeetFlow.roster(ctx, 0, listed, options)
	assert_eq(spec.detail, &"person")
	assert_eq(spec.rows.size(), listed.size())
	assert_eq(spec.actions.size(), 3)
	var first: MenuOption = spec.actions[0]
	assert_not_null(first.note, "请客附一杯价钱")
	ctx.state.player.money = 50
	var outcome: FlowResult = await PubMeetFlow._card_action(ctx, 0, 1, 0)
	assert_eq(outcome.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.player.money, 47)


## ACC-M07-PEOPLE-C32、ACC-M06-SERVICE-C07
func test_person_pool_requires_explicit_extension_declaration() -> void:
	var ctx: FlowContext = context([])
	ctx.data._owners["persons:1"] = &"extra"
	ctx.state.person(1).pub_visible = true
	ctx.state.person(1).fleet_interaction_eligible = true
	ctx.state.person(1).port_id = 0
	ctx.state.person(1).fleet_link = Person.FleetLink.NONE
	assert_false(PubMeetFlow.candidates(ctx, 0).has(1))
	ctx.services.economy.begin_pub(0, [1])
	assert_true(PubMeetFlow.candidates(ctx, 0).has(1))
	ctx.state.person(1).pub_visible = false
	assert_false(PubMeetFlow.candidates(ctx, 0).has(1))


## RC-179 现代化改动（DEC-MODERNIZE）：名单里同名的人附注姓氏，名字独一无二的照原版只列名。
func test_person_list_notes_surname_only_for_shared_first_names() -> void:
	var ctx: FlowContext = context([{"expect": "pub.person", "cancelled": true}])
	for identifier: int in [1, 2, 3]:
		var person: Person = ctx.state.person(identifier)
		person.pub_visible = true
		person.fleet_interaction_eligible = true
		person.fleet_link = Person.FleetLink.NONE
		person.port_id = 0
		# 两个不同的文本 ID、原文相同（如热那亚两位安德鲁），按原文算同名。
		person.first_name_text_id = "test:first_%d" % identifier
		ctx.data._source_names[person.first_name_text_id] = "安德鲁" if identifier < 3 else "格廷"
		person.last_name_text_id = "test:surname_%d" % identifier
	await PubMeetFlow.run(ctx, 0)
	var notes: Dictionary = {}
	for option: MenuOption in scripted.menus[0].options:
		notes[option.value] = option.note
	var first: TextRef = notes[1]
	var second: TextRef = notes[2]
	assert_eq(first.id, &"ui:pub.person_surname")
	var surname: TextRef = first.args[0]
	assert_eq(surname.id, &"test:surname_1")
	var other_surname: TextRef = second.args[0]
	assert_eq(other_surname.id, &"test:surname_2")
	var plain: TextRef = notes[3]
	assert_null(plain, "名字独一无二的不加")
	assert_eq(scripted.remaining(), 0)


## ACC-M07-CONDITION-C03、ACC-M06-SERVICE-C02
func test_recruit_foreign_port_uses_hero_rank_and_pool_messages() -> void:
	# services-contracts pub.recruit：E30，发展2000，爵位2 => min(120,90)=90；外国港仍90。
	for mood: int in [0, 10, 30]:
		var answers: Array[Dictionary] = []
		if mood < 30:
			answers.append({"expect": "confirm:ui:facility.say.pub.recruit_confirm", "choose": 1})
		# A3 酒-04：人数与单价进招募卡；只有 0 人（123）与不满 20 人（参谋提醒，去数字）还有对白。
		if mood == 0:
			answers.append({"expect": "show_text:ui:pub.message"})
		if mood == 10:
			answers.append({"expect": "show_text:ui:facility.say.pub.recruit_few"})
		if mood > 0:
			answers.append(
				{"expect": "input_number:ui:facility.say.pub.recruit_ask", "cancelled": true}
			)
		var ctx: FlowContext = context(answers)
		ctx.state.ship(2000).crew_capacity = 200
		ctx.services.fleet.descriptor(2000).crew = 0
		ctx.state.port(0).commerce = 2000 if mood == 30 else 500
		ctx.state.port_locations[0].nation_id = 1
		ctx.state.person(0).nation_id = 0
		ctx.state.hero_fame[0].rank = 2
		ctx.state.player.money = 100000
		ctx.services.economy.begin_pub(0).atmosphere = mood
		var before: Dictionary = ctx.state.to_dict()
		await PubRecruitCrewFlow.run(ctx, 0)
		if mood < 30:
			# A3 酒-03（主导 11-18）：卡上另写纯问句，默认焦点“否”。
			var card: ConfirmCardSpec = scripted.confirm_cards[0]
			assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
			assert_eq(card.ask.id, &"ui:facility.say.pub.recruit_confirm")
			assert_true(card.default_no)
			# 头像旁照原版 31 句提醒。
			assert_eq(card.caption.id, &"ui:pub.confirm", "31 句挂在 pub.confirm 下")
			assert_eq(card.caption.args, [31])
		var said: Array[TextRef] = []
		for ref: TextRef in scripted.texts:
			if not scripted.appended.has(ref):
				said.append(ref)
		if mood == 0:
			var code: int = said[0].args[0]
			assert_eq(code, 123)
		assert_eq(said.size(), 0 if mood == 30 else 1)
		assert_eq(scripted.number_limits.size(), 0 if mood == 0 else 1)
		if mood > 0:
			var pool: int = 10 if mood == 10 else 90
			assert_eq(scripted.number_limits[0].y, pool)
			# 招募卡说明行：来了 N 人（候选池，原 121/122 的数）、每人单价（原 124）。
			var offer: TextRef = scripted.number_statuses[0]
			assert_eq(offer.id, &"ui:pub.recruit_offer")
			var come: int = offer.args[0]
			assert_eq(come, pool)
			var price: TextRef = offer.args[1]
			var coins: int = price.args[-1] if not price.args.is_empty() else -1
			assert_eq(coins, PubRules.recruit_price(ctx.state.port(0).commerce))
			var total: TextRef = scripted.number_results[0].call(3)
			assert_eq(total.id, &"ui:pub.recruit_total")
			var space: int = total.args[1]
			assert_gt(space, 0)
			assert_eq(scripted.prompts[0].args, [])
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(scripted.remaining(), 0)


## ACC-M07-CONDITION-C04、ACC-M07-CONDITION-C29、ACC-M06-SERVICE-C02
func test_recruit_full_or_cash_below_ten_rejects_without_input_or_random() -> void:
	for full: bool in [true, false]:
		var ctx: FlowContext = context([{"expect": "show_text:ui:pub.message"}])
		ctx.state.ship(2000).crew_capacity = 10
		ctx.services.fleet.descriptor(2000).crew = 10 if full else 0
		ctx.state.player.money = 10000 if full else 9
		ctx.rng.main.set_trace(true)
		var before: Dictionary = ctx.state.to_dict()
		var result: FlowResult = await PubRecruitCrewFlow.run(ctx, 0)
		var code: int = scripted.texts[0].args[0]
		assert_eq(code, 29 if full else 30)
		assert_eq(result.kind, FlowResult.Kind.CANCELLED)
		assert_eq(ctx.state.to_dict(), before)
		assert_eq(scripted.number_limits.size(), 0)
		assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M07-PEOPLE-C24、ACC-M07-PEOPLE-C25、ACC-M06-SERVICE-C06
func test_pub_hire_accepts_or_declines_then_returns_to_correct_menu() -> void:
	for accept: bool in [true, false]:
		var answers: Array[Dictionary] = [
			{"expect": "pub.person", "choose": 1},
			{"expect": "pub.person.action", "choose": 2},
			{"expect": "show_text:ui:pub.message"},
			{"expect": "confirm:ui:pub.confirm", "choose": 1 if accept else 0},
			{"expect": "show_text:ui:pub.message"}
		]
		if not accept:
			answers.append({"expect": "pub.person.action", "cancelled": true})
		answers.append({"expect": "pub.person", "cancelled": true})
		var ctx: FlowContext = context(answers)
		var person: Person = ctx.state.person(1)
		person.post = Person.Post.UNEMPLOYED
		person.pub_visible = true
		person.fleet_interaction_eligible = true
		person.fleet_link = Person.FleetLink.NONE
		person.port_id = 0
		person.loyalty = 90
		person.nav_level = 1
		person.battle_level = 1
		ctx.state.party.person_ids.fill(-1)
		for attribute: StringName in GrowthRules.ATTRIBUTES:
			person.set(attribute, 40)
			ctx.state.person(0).set(attribute, 100)
		ctx.state.person(0).nav_level = 1
		ctx.state.person(0).battle_level = 1
		ctx.rng.main.set_trace(true)
		await PubMeetFlow.run(ctx, 0)
		assert_eq(ctx.state.party.person_ids.has(1), accept)
		assert_eq(ctx.state.player.money, 10000, "聘用不预扣工资")
		# RC-434：工资按月付、当场不扣钱，确认卡是纯问句卡只写月薪，不用写“付款后剩余”的金额卡。
		var cards: Array = scripted.confirm_cards.filter(
			func(each: ConfirmCardSpec) -> bool: return each != null
		)
		assert_eq(cards.size(), 1, "聘请只问一次")
		if cards.is_empty():
			continue
		var card: ConfirmCardSpec = cards[-1]
		assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION, "纯问句卡")
		assert_eq(card.ask.id, &"ui:confirm.wage_month", "写月薪")
		assert_lt(card.money, 0, "不带现有与付后现金")
		var wage: int = card.ask.args[0]
		if accept:
			assert_eq(WageRules.total(ctx.state.party), wage, "卡上月薪即月结实扣")
		assert_eq(ctx.rng.main.trace().size(), 2)
		assert_eq(ctx.rng.main.trace()[0].bound, 20)
		assert_eq(ctx.rng.main.trace()[1].bound, 3)
		# 2B95B 主角先说 30h（第 48 号），再问是否雇用。
		var greeting: int = scripted.texts[0].args[0]
		assert_eq(greeting, 48)
		var code: int = scripted.texts[1].args[0]
		assert_eq(code, 144 if accept else 143)
		assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C37
func test_daily_recruit_mask_survives_save_but_visit_flags_do_not() -> void:
	# services-contracts pub.recruit：e34 bit1 当日屏蔽招募；church.pray 访问旗标重入即重置。
	var ctx: FlowContext = context([])
	ctx.services.economy.finish_pub_recruit()
	ctx.services.economy.begin_facility(&"church", 0).prayed = true
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	var resumed: FlowContext = FlowContext.new(
		loaded, ctx.data, scripted, ctx.events, Services.for_state(loaded, ctx.data, ctx.events)
	)
	resumed.state.world.current_port_id = 0
	assert_false(FacilityMenuFlow.command_enabled(resumed, &"pub", &"recruit_crew", 0))
	assert_false(resumed.services.economy.begin_facility(&"church", 0).prayed)
	resumed.services.economy.clear_daily_flags()
	assert_true(FacilityMenuFlow.command_enabled(resumed, &"pub", &"recruit_crew", 0))


## RC-068（DEC-MODERNIZE）：酒馆名单里已在我方舰队的人标出来，点了说一句，不取随机、不开动作菜单。
func test_meet_crew_mate_gets_note_and_reply() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "pub.person", "choose": 1},
			{"expect": "show_text:" + String(LodgeGossipFlow.CREW_REPLIES[0])},
			{"expect": "pub.person", "cancelled": true},
		]
	)
	var person: Person = ctx.state.person(1)
	person.pub_visible = true
	person.fleet_interaction_eligible = true
	person.port_id = 0
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = ctx.state.player_fleet().uid
	await PubMeetFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0, "点了有回话，不开动作菜单")
	var option: MenuOption = scripted.menus[0].options[0]
	assert_eq(option.note.id, &"ui:lodge.in_fleet", "名单写明已在船队")


## UX-046：卡上动作的选择值是人物 id，动作号只存在 Choice.text；最后一人离表时落到前一行。
func test_card_actions_restore_person_or_nearest_remaining_row() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "pub.person", "choose": 3, "text": "0"},
			{"expect": "pub.person", "choose": 3, "text": "1"},
			{"expect": "show_text:" + String(PubText.message(47).id)},
			{"expect": "pub.person", "choose": 3, "text": "2"},
			{"expect": "show_text:ui:pub.message"},
			{"expect": "confirm:ui:pub.confirm", "choose": 1},
			{"expect": "show_text:ui:pub.message"},
			{"expect": "pub.person", "cancelled": true},
		]
	)
	for person: Person in ctx.state.persons:
		person.pub_visible = person.id in [1, 2, 3]
		person.fleet_interaction_eligible = true
		person.port_id = 0
		if person.pub_visible:
			person.fleet_link = Person.FleetLink.NONE
	var target: Person = ctx.state.person(3)
	target.post = Person.Post.UNEMPLOYED
	target.loyalty = 90
	target.nav_level = 1
	target.battle_level = 1
	ctx.state.party.person_ids.fill(-1)
	for attribute: StringName in GrowthRules.ATTRIBUTES:
		target.set(attribute, 40)
		ctx.state.person(0).set(attribute, 100)
	ctx.state.person(0).nav_level = 1
	ctx.state.person(0).battle_level = 1
	# 通常加入舰队后仍在名单中；模拟剧情在雇用成功时撤下该人物。
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"fleet.person_joined":
				target.pub_visible = false
	)
	ctx.rng.main = TestSequenceRng.new([0, 0, 0, 0])
	await PubMeetFlow.run(ctx, 0)
	assert_eq(scripted.remaining(), 0)
	assert_true(ctx.state.party.person_ids.has(3))
	assert_eq(scripted.menus.size(), 4)
	for index: int in range(1, scripted.menus.size()):
		var menu: PickListSpec = scripted.menus[index] as PickListSpec
		var expected: int = 3 if index < 3 else 2
		assert_eq(menu.focus_value, expected)
		assert_eq(menu.initial_focus, expected)
