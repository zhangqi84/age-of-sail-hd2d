# 验收：无（A3 设施界面只读接口第①批，主导 11-12 派：金额卡成交后现金、银行账本卡与贷款预览；规则不变）
# 核对：ConfirmCardSpec 带现有现金与成交后现金（付钱减、收钱加）；BankRules.preview 与 commit 同一判定，
# 只读不改状态，结息变化同 NationCalendarRules.bank；EconomyService.bank_ledger 的上限与 BankRules.offer 一致。
extends GutTest


func test_price_card_carries_cash_before_and_after() -> void:
	var paid: ConfirmCardSpec = ConfirmCardSpec.make_price(TextRef.ui("confirm.repair"), 1200, 5000)
	assert_eq(paid.money, 5000, "现有现金")
	assert_eq(paid.money_after, 3800, "付钱：成交后现金为现有减金额")
	var sold: ConfirmCardSpec = ConfirmCardSpec.make_price(
		TextRef.ui("confirm.ship_sell"), 1200, 5000, true
	)
	assert_eq(sold.money_after, 6200, "收钱：成交后现金为现有加金额")
	var short: ConfirmCardSpec = ConfirmCardSpec.make_price(TextRef.ui("confirm.build"), 9000, 5000)
	assert_eq(short.money_after, -4000, "钱不够时为负，界面据此标红")
	var notice: ConfirmCardSpec = ConfirmCardSpec.make_notice(
		TextRef.ui("confirm.ask"), TextRef.ui("confirm.ask"), 10, null
	)
	assert_lt(notice.money, 0, "结果卡不是金额卡，不写现金")


func test_quote_reads_money_from_economy() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.player.money = 7000
	var economy: EconomyService = EconomyService.new(state, data, EventBus.new())
	var card: ConfirmCardSpec = ConfirmCardSpec.quote(economy, "repair", 2000)
	assert_eq([card.money, card.money_after], [7000, 5000], "报价卡按当前现金算")
	card = ConfirmCardSpec.quote(economy, "ship_sell", 2000, [], true)
	assert_eq(card.money_after, 9000, "卖船按收钱算")


func test_borrow_preview_matches_commit_and_monthly_interest() -> void:
	var plan: Dictionary = BankRules.offer(BankRules.BORROW, 2000, 0, 0, 1)
	assert_eq(_i(plan, "limit"), 11000, "夹具前提：爵位 1、无欠款时可借 11000")
	var preview: Dictionary = BankRules.preview(BankRules.BORROW, 2000, 0, 0, 5000, 1)
	var commit: Dictionary = BankRules.commit(BankRules.BORROW, 2000, 0, 0, 5000, 1)
	var state: Array = commit["state"]
	assert_true(_b(preview, "committed"), "数额合法")
	var cash: int = state[0]
	assert_eq(_i(preview, "cash_after"), cash, "借后现金与 commit 一致")
	assert_eq(_i(preview, "cash_after"), 7000, "借后现金")
	assert_eq(_i(preview, "balance_after"), -5000, "借后欠款")
	assert_eq(_i(preview, "monthly_interest"), -500, "欠款月息 10%")


func test_deposit_preview_and_rejected_amount() -> void:
	var preview: Dictionary = BankRules.preview(BankRules.DEPOSIT, 50000, 0, 0, 10000, 0)
	assert_eq(
		[_i(preview, "cash_after"), _i(preview, "balance_after"), _i(preview, "monthly_interest")],
		[40000, 10000, 300],
		"存 10000：现金、余额、月息 3%"
	)
	var over: Dictionary = BankRules.preview(BankRules.DEPOSIT, 50000, 0, 0, 60000, 0)
	assert_false(_b(over, "committed"), "超过上限不成交")
	assert_eq([_i(over, "cash_after"), _i(over, "balance_after")], [50000, 0], "不成交时为成交前的值")


func test_ledger_limits_and_rates_follow_bank_rules() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.player.money = 30000
	var encoded: Array[int] = BankRules.encode(-2500, true)
	state.player.bank_hundreds = encoded[0]
	state.player.bank_remainder = encoded[1]
	var economy: EconomyService = EconomyService.new(state, data, EventBus.new())
	var ledger: Dictionary = economy.bank_ledger()
	assert_eq(_i(ledger, "cash"), 30000, "现金")
	assert_eq(_i(ledger, "balance"), -2500, "欠款记为负余额")
	assert_eq([_i(ledger, "deposit_rate"), _i(ledger, "loan_rate")], [3, 10], "两种月息")
	assert_eq(_i(ledger, "monthly_interest"), -250, "下月欠款利息")
	var limits: Dictionary = ledger["limits"]
	var rank: int = economy.hero_rank()
	for command: int in [BankRules.DEPOSIT, BankRules.WITHDRAW, BankRules.BORROW, BankRules.REPAY]:
		var plan: Dictionary = BankRules.offer(
			command, 30000, state.player.bank_hundreds, state.player.bank_remainder, rank
		)
		assert_eq(_i(limits, command), _i(plan, "limit"), "操作 %d 的上限与 offer 一致" % command)
	assert_eq(_i(limits, BankRules.REPAY), 2500, "可还 2500")
	assert_eq(_i(limits, BankRules.DEPOSIT), -1, "有欠款不能存")
	var money: int = state.player.money
	economy.bank_preview(BankRules.REPAY, 1000)
	assert_eq(state.player.money, money, "预览不改状态")


func _i(row: Dictionary, key: Variant) -> int:
	var value: int = row[key]
	return value


func _b(row: Dictionary, key: Variant) -> bool:
	var value: bool = row[key]
	return value
