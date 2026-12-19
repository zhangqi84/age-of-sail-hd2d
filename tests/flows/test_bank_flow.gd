# 需求：REQ-M06-BANK   验收：ACC-M06-BANK、ACC-X-STAGED-CANCEL
extends GutTest

const SHOW: String = "show_text:ui:bank.message"
const SAY: String = "show_text:ui:facility.say.bank."
const ASK: String = "input_number:ui:facility.say.bank."


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M06-BANK-C05
## A3 ⑤：现存金额 103、目前借款 149 不再进对白框（账本卡上有），存、取、还款直接问数额。
func test_all_four_command_cancels_preserve_noncanonical_encoding() -> void:
	for command: StringName in [&"deposit", &"withdraw", &"borrow", &"repay"]:
		var answers: Array[Dictionary] = []
		if command == &"borrow":
			# RC-170：借款在问数额前先说月息（额度 114 只在输入卡上限刻度）。
			answers.append({"expect": SHOW})
		answers.append({"expect": ASK + String(command) + "_ask", "choose": 1, "cancelled": true})
		var ctx: FlowContext = context(answers)
		ctx.state.player.money = 1001
		ctx.state.player.bank_hundreds = 1 if command in [&"deposit", &"withdraw"] else -1
		ctx.state.player.bank_remainder = 0
		var before: Dictionary = ctx.state.player.to_dict()
		var result: FlowResult = await EconomyCommands.run(ctx, &"bank", command, 0)
		assert_eq(result.kind, FlowResult.Kind.CANCELLED)
		assert_eq(ctx.state.player.to_dict(), before)


## ACC-M06-BANK-C01、ACC-M06-BANK-C02
func test_deposit_can_spend_last_gold_and_withdraw_final_cap_rejects_whole_amount() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": SHOW},
			{"expect": ASK + "deposit_ask", "choose": 1001},
			{"expect": SAY + "deposited"},
			{"expect": ASK + "withdraw_ask", "choose": 1001},
			{"expect": SHOW}
		]
	)
	ctx.state.player.money = 1001
	ctx.state.player.bank_hundreds = 0
	ctx.state.player.bank_remainder = 0
	await EconomyCommands.run(ctx, &"bank", &"deposit", 0)
	assert_eq(ctx.state.player.money, 0)
	assert_eq(ctx.state.player.bank_hundreds, 10)
	assert_eq(ctx.state.player.bank_remainder, 1)
	ctx.state.player.money = 599999899
	await EconomyCommands.run(ctx, &"bank", &"withdraw", 0)
	assert_eq(ctx.state.player.money, 599999899)
	assert_eq(ctx.state.player.bank_hundreds, 10)
	assert_eq(ctx.state.player.bank_remainder, 1)


## ACC-M06-BANK-C03、ACC-M06-BANK-C04、ACC-M06-BANK-C16
func test_million_warning_does_not_prevent_borrow_or_repay_clear() -> void:
	# RC-170：月息 117 挪到借款提问之前，放款后不再说。
	var ctx: FlowContext = context(
		[
			{"expect": SHOW},
			{"expect": SHOW},
			{"expect": ASK + "borrow_ask", "choose": 900},
			{"expect": SAY + "lent"},
			{"expect": ASK + "repay_ask", "choose": 900},
			{"expect": SHOW}
		]
	)
	ctx.state.player.money = 1000000
	ctx.state.player.bank_hundreds = 0
	ctx.state.player.bank_remainder = 0
	await EconomyCommands.run(ctx, &"bank", &"borrow", 0)
	assert_eq(ctx.state.player.money, 1000900)
	assert_eq(ctx.state.player.bank_hundreds, -10)
	assert_eq(ctx.state.player.bank_remainder, 100)
	await EconomyCommands.run(ctx, &"bank", &"repay", 0)
	assert_eq(ctx.state.player.money, 1000000)
	assert_eq(ctx.state.player.bank_hundreds, 0)
	assert_eq(ctx.state.player.bank_remainder, 0)


## ACC-M06-BANK-C07
func test_four_commits_draw_no_random_and_never_advance_calendar() -> void:
	# economy/contracts.json 银行四命令 rng=none；外层时长由K13设施入口计一次。
	var answers: Array[Dictionary] = [
		{"expect": SHOW},
		{"expect": ASK + "deposit_ask", "choose": 500},
		{"expect": SAY + "deposited"},
		{"expect": ASK + "withdraw_ask", "choose": 500},
		{"expect": SAY + "withdrawn"},
		{"expect": SHOW},
		{"expect": ASK + "borrow_ask", "choose": 500},
		{"expect": SAY + "lent"},
		{"expect": ASK + "repay_ask", "choose": 500},
		{"expect": SHOW},
	]
	var ctx: FlowContext = context(answers)
	ctx.state.player.money = 5000
	ctx.state.player.bank_hundreds = 0
	ctx.state.player.bank_remainder = 0
	var rng: TestSequenceRng = TestSequenceRng.new([])
	ctx.rng.main = rng
	var clock: Dictionary = ctx.state.calendar.to_dict()
	for command: StringName in [&"deposit", &"withdraw", &"borrow", &"repay"]:
		var result: FlowResult = await EconomyCommands.run(ctx, &"bank", command, 0)
		assert_eq(result.kind, FlowResult.Kind.OK, command)
	assert_eq(ctx.state.player.money, 5000)
	assert_eq([ctx.state.player.bank_hundreds, ctx.state.player.bank_remainder], [0, 0])
	assert_eq(rng.bounds, [])
	assert_eq(ctx.state.calendar.to_dict(), clock)
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)


## ACC-M06-BANK-C08
func test_noncanonical_debt_survives_save_and_still_blocks_borrow() -> void:
	# economy/contracts.json Borrow：负整百债务可存L=100，H门比较原样保留到读档后。
	var ctx: FlowContext = context([{"expect": SHOW}])
	ctx.state.player.money = 1000
	ctx.state.player.bank_hundreds = -10
	ctx.state.player.bank_remainder = 100
	var loaded: GameState = GameState.from_dict(ctx.state.to_dict())
	assert_eq([loaded.player.bank_hundreds, loaded.player.bank_remainder], [-10, 100])
	ctx.state = loaded
	ctx.services = Services.for_state(loaded, ctx.data, ctx.events)
	var before: Dictionary = loaded.player.to_dict()
	var result: FlowResult = await EconomyCommands.run(ctx, &"bank", &"borrow", 0)
	assert_eq(result.kind, FlowResult.Kind.OK, "资格拒绝回设施菜单")
	assert_eq(loaded.player.to_dict(), before)
	assert_eq((ctx.ui._interaction as ScriptedInteraction).remaining(), 0)


## A3 问题 12（用户定 B，对白去数字清单 §1）：存款时对白不报数；输入卡上限照原版 105 的
## min(现金, 1000000-余额)，卡标题是命令名，随数额变化的一行写存后存款与每月利息。
func test_deposit_dialogue_has_no_numbers_and_card_previews() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": ASK + "deposit_ask", "choose": 400},
			{"expect": SAY + "deposited"},
		]
	)
	ctx.state.player.money = 5000
	ctx.state.player.bank_hundreds = 1
	ctx.state.player.bank_remainder = 0
	await EconomyCommands.run(ctx, &"bank", &"deposit", 0)
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	for ref: TextRef in scripted.texts:
		assert_eq(ref.args, [], "%s 不带数字" % ref.id)
	assert_eq(scripted.number_limits, [Vector2i(0, 5000)])
	assert_eq(scripted.number_prompts[0].args, [], "提问不再写（0-上限）")
	var line: Callable = scripted.number_results[0]
	# 预览按当前账本即时算：存入 400 后余额 500，再预览存 400 是 900。
	var ref: TextRef = line.call(400)
	var plan: Dictionary = BankRules.preview(BankRules.DEPOSIT, 4600, 5, 0, 400, 0)
	assert_eq(ref.id, &"ui:facility.bank.after.deposit")
	var interest: int = plan["monthly_interest"]
	assert_eq(ref.args, [900, absi(interest)])


## ACC-M06-BANK-C16：借款额度 114 不再进对白，只作输入卡上限；预览写借后欠款与每月利息；
## 还款前 149 不再报欠款，输入卡上限是欠款与现金较小者。
func test_borrow_limit_and_debt_arguments() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": SHOW},
			{"expect": ASK + "borrow_ask", "choose": 0},
		]
	)
	ctx.state.player.money = 5000
	ctx.state.player.bank_hundreds = 0
	ctx.state.player.bank_remainder = 0
	await EconomyCommands.run(ctx, &"bank", &"borrow", 0)
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	var codes: Array = scripted.texts.map(func(ref: TextRef) -> int: return ref.args[0])
	assert_eq(codes, [117], "只说月息，额度不进对白")
	var offer: Dictionary = BankRules.offer(
		BankRules.BORROW, 5000, 0, 0, ctx.services.economy.hero_rank()
	)
	var limit: int = offer["limit"]
	assert_eq(scripted.number_limits, [Vector2i(0, limit)])
	var line: Callable = scripted.number_results[0]
	var preview: TextRef = line.call(limit)
	assert_eq(preview.id, &"ui:facility.bank.after.borrow")
	var rank: int = ctx.services.economy.hero_rank()
	var plan: Dictionary = BankRules.preview(BankRules.BORROW, 5000, 0, 0, limit, rank)
	var interest: int = plan["monthly_interest"]
	assert_eq(preview.args, [limit, absi(interest)], "借满上限：借后欠款与每月利息")
	assert_gt(absi(interest), 0)
	var repay: FlowContext = context([{"expect": ASK + "repay_ask", "choose": 0}])
	repay.state.player.money = 5000
	repay.state.player.bank_hundreds = -3
	repay.state.player.bank_remainder = 0
	await EconomyCommands.run(repay, &"bank", &"repay", 0)
	var debt: ScriptedInteraction = repay.ui._interaction as ScriptedInteraction
	assert_eq(debt.texts, [], "欠款数只在账本卡上")
	assert_eq(debt.number_limits, [Vector2i(0, 300)])


## RC-170（DEC-MODERNIZE）：借款时先说月息 117，再问借多少；放款后只说“钱借给您了”，不再重复 117。
func test_loan_interest_is_told_before_amount() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": SHOW},
			{"expect": ASK + "borrow_ask", "choose": 500},
			{"expect": SAY + "lent"},
		]
	)
	ctx.state.player.money = 5000
	ctx.state.player.bank_hundreds = 0
	ctx.state.player.bank_remainder = 0
	await EconomyCommands.run(ctx, &"bank", &"borrow", 0)
	var ids: Array = (ctx.ui._interaction as ScriptedInteraction).texts.map(
		func(ref: TextRef) -> StringName: return ref.id
	)
	assert_eq(ids, [&"ui:bank.message", &"ui:facility.say.bank.lent"], "月息在问数额之前，放款后不重复")
	assert_eq((ctx.ui._interaction as ScriptedInteraction).texts[0].args, [117])
	assert_eq(ctx.state.player.money, 5500, "借款结算不变")


## ACC-M06-BANK-C04
func test_repay_interest_only_while_debt_remains() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": ASK + "repay_ask", "choose": 100},
			{"expect": SHOW},
			{"expect": SHOW},
			{"expect": ASK + "repay_ask", "choose": 200},
			{"expect": SHOW}
		]
	)
	ctx.state.player.money = 500
	ctx.state.player.bank_hundreds = -3
	ctx.state.player.bank_remainder = 0
	var log: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	await EconomyCommands.run(ctx, &"bank", &"repay", 0)
	assert_eq(log.texts.size(), 2)
	assert_eq(log.texts[0].args, [120])
	assert_eq(log.texts[1].args, [117])
	await EconomyCommands.run(ctx, &"bank", &"repay", 0)
	assert_eq(log.texts.size(), 3)
	assert_eq(log.texts[2].args, [120])
