# 需求：REQ-M06-BANK、REQ-M11-PARENT、REQ-M09-TASKS   验收：ACC-M06-BANK、ACC-X-STAGED-CANCEL、ACC-X-WIDTH
extends GutTest


class PalaceStory:
	extends StoryService
	var ready: bool = false

	func run_palace_tasks(_ctx: FlowContext, _port_id: int) -> FlowResult:
		var result: FlowResult = FlowResult.make()
		result.data["ruler_menu_ready"] = ready
		return result


class ReplaceOwnerInput:
	extends ScriptedInteraction
	var ctx: FlowContext

	func show_text(_ref: TextRef) -> Choice:
		var replacement: GameState = GameState.from_dict(ctx.data.initial_state())
		ctx.state = replacement
		ctx.services = Services.for_state(replacement, ctx.data, ctx.events)
		return Choice.answer(0)


var _input: ScriptedInteraction


func _context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.persons[0].nation_id = 0
	state.port_locations[0].nation_id = 0
	state.party.item_ids = [-1, 0, -1, 1, -1]
	state.hero_fame[0].trade = 1000
	state.hero_fame[0].piracy = 1000
	state.hero_fame[0].adventure = 1000
	_input = ScriptedInteraction.new(_greeted(answers), fail_test)
	var events: EventBus = EventBus.new()
	return FlowContext.new(state, data, _input, events, Services.for_state(state, data, events))


## ACC-M06-BANK-C19：新增唯一写入入口必须实际写最后空槽。
func test_grant_writer_last_empty_and_full_rejection() -> void:
	var ctx: FlowContext = _context()
	assert_true(ctx.services.economy.has_method("grant_carried_item_last_empty"))
	if not ctx.services.economy.has_method("grant_carried_item_last_empty"):
		return
	var granted: bool = ctx.services.economy.call("grant_carried_item_last_empty", 0)
	assert_true(granted)
	assert_eq(ctx.state.party.item_ids, [-1, 0, -1, 1, 0])
	ctx.state.party.item_ids = [0, 1]
	granted = ctx.services.economy.call("grant_carried_item_last_empty", 0)
	assert_false(granted)
	assert_eq(ctx.state.party.item_ids, [0, 1])


## ACC-M06-BANK-C20：许可纯规则可供设施调用。
func test_permit_rules_exist() -> void:
	assert_true(PackFiles.exists("res://core/rules/economy/permit_rules.gd"))


## 主导 11-16 王-03：国王在第一次出晋见菜单前先说 453（原在选势力状况后）；没写的序列在第一个晋见菜单前补上。
func _greeted(answers: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = answers.duplicate()
	var greeting: Dictionary = _message("0000315B")
	for index: int in result.size():
		if result[index] == greeting:
			break
		if result[index].get("expect", "") == "palace.grant":
			result.insert(index, greeting)
			break
	return result


func _message(offset: String) -> Dictionary:
	return {"expect": "show_text:dos-zh:MESSAGE.DAT:byte:" + offset}


func _cancel() -> Dictionary:
	return {"expect": "palace.grant", "cancelled": true}


## ACC-M06-BANK-C21：三条无符号声望门分别失败，相等及高位WORD通过。
func test_privateer_fame_gates_and_precedence() -> void:
	var ctx: FlowContext = _context()
	assert_eq(PermitRules.can_grant(ctx.state, 29), &"ok")
	ctx.state.hero_fame[0].piracy = 999
	assert_eq(PermitRules.fame_message(ctx.state), 867)
	assert_eq(PermitRules.can_grant(ctx.state, 29), &"fame_low")
	ctx.state.hero_fame[0].piracy = 1000
	ctx.state.hero_fame[0].trade = 1001
	assert_eq(PermitRules.fame_message(ctx.state), 868)
	ctx.state.hero_fame[0].trade = 1000
	ctx.state.hero_fame[0].adventure = 65535
	assert_eq(PermitRules.fame_message(ctx.state), 868)
	ctx.state.hero_fame[0].piracy = 65535
	assert_eq(PermitRules.can_grant(ctx.state, 29), &"ok")
	ctx.state.party.item_ids = [29]
	assert_eq(PermitRules.can_grant(ctx.state, 29), &"already_held")
	ctx.state.party.item_ids = [0]
	assert_eq(PermitRules.can_grant(ctx.state, 29), &"bag_full")


## ACC-M06-BANK-C22：港国籍生产ID；相同/不同只影响第1项可用。
func test_menu_nationality_and_port_issuer() -> void:
	for nation: int in [0, 1]:
		var ctx: FlowContext = _context([_cancel()])
		ctx.state.port_locations[0].nation_id = nation
		assert_eq(PermitRules.permit_id(ctx.state.port_locations[0]), nation + 29)
		await PalaceGrantFlow.run(ctx, 0)
		assert_eq(_input.menus[0].options.size(), 3)
		assert_eq(_input.menus[0].options[1].enabled, nation == 0)
		assert_true(_input.menus[0].options[0].enabled)
		assert_true(_input.menus[0].options[2].enabled)
		assert_eq(_input.remaining(), 0)


## ACC-M06-BANK-C23：成功不扣钱、不改变三个随机流，回MENU55后可取消。
## ACC-X-STAGED-CANCEL-C28
func test_privateer_success_last_slot_messages_and_loop() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "palace.grant", "choose": 1},
			_message("000062BE"),
			_message("0000633B"),
			_message("0000634C"),
			_message("0000637C"),
			# A3 ⑥ 王-08：发证后居中出证书卡。
			{"expect": "info.card", "choose": 0},
			_cancel(),
		]
	)
	var before_money: int = ctx.state.player.money
	var before_rng: Dictionary = ctx.state.to_dict()["rng"]
	var before_ext: int = ctx.rng.ext.seed_state
	var result: FlowResult = await PalaceGrantFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.state.party.item_ids, [-1, 0, -1, 1, 29])
	assert_eq(ctx.state.player.money, before_money)
	var after_rng: Dictionary = ctx.state.to_dict()["rng"]
	assert_eq(after_rng, before_rng)
	assert_eq(ctx.rng.ext.seed_state, before_ext)
	assert_eq(_input.remaining(), 0)
	assert_eq(_input.menus.size(), 3)
	# 契约 29（2F543）：大臣 866/869 无头像；国王窗说 870/871 后关窗。
	# 主导 11-16 王-03：之前先有晋见层国王开场白 453，作答后关窗。
	assert_eq(
		_input.portraits,
		[
			[
				DialogPortrait.Kind.KING,
				NationDomain.location(ctx.state, 0).nation_id & 7,
				DialogPortrait.Slot.LOWER_RIGHT,
				0
			],
			[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, 1],
			[
				DialogPortrait.Kind.KING,
				NationDomain.location(ctx.state, 0).nation_id & 7,
				DialogPortrait.Slot.LOWER_RIGHT,
				3
			],
			[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, 5]
		]
	)


## ACC-M06-BANK-C24：原三种失败路径均不写袋/现金。
func test_privateer_failures_show_original_messages() -> void:
	for scenario: int in 4:
		var offsets: Array[String] = ["00006273", "00006292", "000062D5", "00006302"]
		var answers: Array[Dictionary] = [{"expect": "palace.grant", "choose": 1}]
		if scenario >= 2:
			answers.append(_message("000062BE"))
		answers.append(_message(offsets[scenario]))
		answers.append(_cancel())
		var ctx: FlowContext = _context(answers)
		if scenario == 0:
			ctx.state.party.item_ids = [29, -1]
		elif scenario == 1:
			ctx.state.party.item_ids = [0, 1]
		elif scenario == 2:
			ctx.state.hero_fame[0].piracy = 999
		else:
			ctx.state.hero_fame[0].trade = 1001
		var before: Array[int] = ctx.state.party.item_ids.duplicate()
		await PalaceGrantFlow.run(ctx, 0)
		assert_eq(ctx.state.party.item_ids, before)
		assert_eq(ctx.state.player.money, 10000)
		assert_eq(_input.remaining(), 0)


## ACC-M06-BANK-C25：免税爵位公式/高位现金低WORD比较保持原宽度。
## 原宽度边界：signed32除法后取低WORD
func test_tax_price_and_payment_width() -> void:
	assert_eq(PermitRules.tax_units(0, true), 7)
	assert_eq(PermitRules.tax_units(5, true), 2)
	assert_eq(PermitRules.tax_units(6, true), 0)
	assert_eq(PermitRules.tax_units(0, false), 11)
	assert_eq(PermitRules.tax_units(11, false), 0)
	assert_eq(PermitRules.tax_units(255, false), -244)
	assert_false(PermitRules.can_pay_tax(69999, 7))
	assert_true(PermitRules.can_pay_tax(70000, 7))
	assert_false(PermitRules.can_pay_tax(327680000, 7))


func _tax_answers(second: bool = true) -> Array[Dictionary]:
	var answers: Array[Dictionary] = [
		{"expect": "palace.grant", "choose": 2},
		_message("000063AE"),
		_message("000063E5"),
		{"expect": "confirm:dos-zh:MESSAGE.DAT:byte:00006406", "choose": 1},
		_message("0000633B"),
		_message("0000641D"),
	]
	if second:
		answers.append({"expect": "confirm:dos-zh:MESSAGE.DAT:byte:00006447", "choose": 1})
	return answers


## ACC-M06-BANK-C26：付费/免费成功；无随机，钱及物品仅经EconomyService。
func test_tax_paid_and_rank_free_success() -> void:
	for free: bool in [false, true]:
		var answers: Array[Dictionary] = _tax_answers(not free)
		answers.append(_message("0000637C"))
		# A3 ⑥ 王-10：发证后居中出证书卡。
		answers.append({"expect": "info.card", "choose": 0})
		answers.append(_cancel())
		var ctx: FlowContext = _context(answers)
		ctx.state.hero_fame[0].rank = 6 if free else 5
		ctx.state.player.money = 20000
		var before_rng: Dictionary = ctx.state.to_dict()["rng"]
		var before_ext: int = ctx.rng.ext.seed_state
		await PalaceGrantFlow.run(ctx, 0)
		assert_eq(ctx.state.player.money, 20000 if free else 0)
		assert_eq(ctx.state.party.item_ids, [-1, 0, -1, 1, 35])
		var after_rng: Dictionary = ctx.state.to_dict()["rng"]
		assert_eq(after_rng, before_rng)
		assert_eq(ctx.rng.ext.seed_state, before_ext)
		assert_eq(_input.remaining(), 0)


## ACC-M06-BANK-C27：两次取消与资金不足均不授予、不付款。
## ACC-X-STAGED-CANCEL-C29
func test_tax_confirm_cancels_and_insufficient_cash() -> void:
	for stage: int in 3:
		var answers: Array[Dictionary] = _tax_answers()
		if stage == 0:
			answers.resize(4)
			answers[3]["cancelled"] = true
		elif stage == 1:
			answers[6]["choose"] = 0
		else:
			answers.append(_message("00006463"))
		answers.append(_cancel())
		var ctx: FlowContext = _context(answers)
		var bag: Array[int] = ctx.state.party.item_ids.duplicate()
		await PalaceGrantFlow.run(ctx, 0)
		assert_eq(ctx.state.player.money, 10000)
		assert_eq(ctx.state.party.item_ids, bag)
		assert_eq(_input.remaining(), 0)


## A3 ⑥（主导 11-17）：878“船长，钱不够了。”先收起国王窗，再由参谋（会计优先）说，说完关窗。
## ACC-M06-BANK-C27
func test_tax_insufficient_cash_878_spoken_by_advisor() -> void:
	var answers: Array[Dictionary] = _tax_answers()
	answers.append(_message("00006463"))
	answers.append(_cancel())
	var ctx: FlowContext = _context(answers)
	await PalaceGrantFlow.run(ctx, 0)
	assert_eq(_input.remaining(), 0)
	var said: int = -1
	for index: int in _input.texts.size():
		if String(_input.texts[index].id).ends_with("00006463"):
			said = index
	assert_ne(said, -1)
	var around: Array[Array] = []
	for shot: Array in _input.portraits:
		if shot[3] == said or shot[3] == said + 1:
			around.append(shot)
	var advisor: int = DialogPortrait.advisor(
		ctx.state, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST
	)
	assert_eq(
		around.slice(0, 3),
		[
			[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, said],
			[
				DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST,
				advisor,
				DialogPortrait.Slot.LOWER_RIGHT,
				said
			],
			[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, said + 1],
		]
	)
	for shot: Array in around:
		var kind: int = shot[0]
		assert_ne(kind, DialogPortrait.Kind.KING as int)


## ACC-M06-BANK-C28：势力列表八行与MESSAGE465..472相同；选中地域后回势力列表，FF后454回MENU55。
func test_power_table_and_placeholder_return() -> void:
	var ctx: FlowContext = _context(
		[
			_message("0000315B"),
			{"expect": "palace.grant", "choose": 0},
			{"expect": "palace.power", "choose": 3},
			{"expect": "show_text:ui:world.join2"},
			{"expect": "palace.power", "cancelled": true},
			_message("00003183"),
			_cancel(),
		]
	)
	for port: PortState in ctx.state.ports:
		port.geography_id = 7
	var before: Array[int] = ctx.state.party.item_ids.duplicate()
	await PalaceGrantFlow.run(ctx, 0)
	assert_true(_input.menus[1] is TableMenuSpec)
	assert_eq(_input.menus[1].options.size(), 8)
	assert_eq(_input.menus.size(), 4)
	var offsets: Array[String] = [
		"000032CE",
		"000032D3",
		"000032DA",
		"000032DF",
		"000032E4",
		"000032E9",
		"000032EE",
		"000032F5"
	]
	for row: int in 8:
		assert_eq(
			String(_input.menus[1].options[row].label.id), "dos-zh:MESSAGE.DAT:byte:" + offsets[row]
		)
	assert_eq(ctx.state.party.item_ids, before)
	assert_eq(_input.remaining(), 0)
	# 契约 29（2F419）：国王窗讲形势，选完收起；453 改在晋见层说（主导 11-16 王-03），作答后关窗再开。
	assert_eq(
		_input.portraits,
		[
			[
				DialogPortrait.Kind.KING,
				NationDomain.location(ctx.state, 0).nation_id & 7,
				DialogPortrait.Slot.LOWER_RIGHT,
				0
			],
			[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, 1],
			[
				DialogPortrait.Kind.KING,
				NationDomain.location(ctx.state, 0).nation_id & 7,
				DialogPortrait.Slot.LOWER_RIGHT,
				1
			],
			[DialogPortrait.Kind.NONE, -1, DialogPortrait.Slot.LOWER_RIGHT, 3]
		]
	)


## ACC-M06-BANK-C29：谒见任务未就绪不显示菜单，已就绪交给MENU55。
func test_meet_ruler_consumes_only_ready_result() -> void:
	for ready: bool in [false, true]:
		var answers: Array[Dictionary] = []
		if ready:
			answers.append(_cancel())
		var ctx: FlowContext = _context(answers)
		var story: PalaceStory = PalaceStory.new()
		story.ready = ready
		ctx.services.story = story
		await PalaceMeetRulerFlow.run(ctx, 0)
		assert_eq(_input.menus.size(), 1 if ready else 0)
		assert_eq(_input.remaining(), 0)


## ACC-M06-BANK-C30：等待期间换档/换服务时不把许可写入旧状态。
func test_owner_replacement_before_grant_has_no_write() -> void:
	var ctx: FlowContext = _context()
	var original: GameState = ctx.state
	var input: ReplaceOwnerInput = (
		ReplaceOwnerInput
		. new(
			[
				{"expect": "palace.grant", "choose": 1},
			],
			fail_test
		)
	)
	input.ctx = ctx
	ctx.ui = UiPort.new(input, ctx.rng)
	var bag: Array[int] = original.party.item_ids.duplicate()
	var result: FlowResult = await PalaceGrantFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(original.party.item_ids, bag)
	input.ctx = null


## ACC-M06-BANK-C32：choose等待只经UiPort取R100，正文与规则不额外消费。
func test_menu_waits_consume_only_main_choose_units() -> void:
	var ctx: FlowContext = _context(
		[
			{"expect": "palace.grant", "choose": 1, "wait_units": 2},
			_message("000062BE"),
			_message("0000633B"),
			_message("0000634C"),
			_message("0000637C"),
			# A3 ⑥ 王-08 证书卡：只读卡片停留再久也不取随机（同 show_text）。
			{"expect": "info.card", "choose": 0, "wait_units": 3},
			{"expect": "palace.grant", "cancelled": true, "wait_units": 1},
		]
	)
	var main: TestSequenceRng = TestSequenceRng.new([0, 0, 0])
	ctx.rng.main = main
	var story: int = ctx.rng.story.seed_state
	var ext: int = ctx.rng.ext.seed_state
	await PalaceGrantFlow.run(ctx, 0)
	assert_eq(main.bounds, [100, 100, 100])
	assert_eq(ctx.rng.story.seed_state, story)
	assert_eq(ctx.rng.ext.seed_state, ext)
	assert_eq(_input.remaining(), 0)


## C3/C4：主角首名用自定义名；势力港数只计原版100个普通港，不含补给港。
func test_power_counts_regular_ports_and_uses_custom_first_name() -> void:
	var ctx: FlowContext = _context(
		[
			_message("0000315B"),
			{"expect": "palace.grant", "choose": 0},
			{"expect": "palace.power", "cancelled": true},
			_message("00003183"),
			_cancel(),
		]
	)
	ctx.state.person(ctx.state.player.hero_id).custom_first_name = "自定名"
	var supply: int = 0
	for location: PortLocation in ctx.state.port_locations:
		location.nation_id = 0
		if NationDomain.ordinal(ctx.data, location.id) >= NationDomain.REGULAR_PORTS:
			supply += 1
	assert_gt(supply, 0, "合成数据须含补给港")
	await PalaceGrantFlow.run(ctx, 0)
	assert_eq(_input.texts[0].args, ["自定名"])
	var board: PowerBoardSpec = _input.menus[1]
	assert_eq(board.summary.args, [NationDomain.REGULAR_PORTS])
	assert_eq(_input.remaining(), 0)
