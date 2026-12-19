# 银行共用输入：预检/问候→金额→提交→结果。取消和零不重编码旧余额。
# A3 ⑤：数字只在账本卡（game/ui/facility/bank）与金额输入卡上，对白去数字。
# 每命令的外部取消映射CANCELLED，拒绝/正常提交返回OK；无时间/RNG推进。
class_name BankFlow
extends RefCounted

## 数额输入前的原版提问：存款 105、取款 108、借款 115、还款 119。
const PROMPTS: Array[int] = [105, 108, 115, 119]
## 64h“没什么钱可存。”
const NOTHING_TO_DEPOSIT: int = 100
## 借款提问 115“您要借多少（0-X）？”与放款后的 117“月息定为10%，所以请有计划地利用。”。
const LOAN_PROMPT: int = 115
const LOAN_INTEREST: int = 117
## A3 问题 12（用户定 B，线 3 对白去数字清单 §1）：数字进账本卡与金额输入卡，对白不再报数。
## 103 现存金额、149 目前借款、114 贷款额度整句不再进对白框（账本卡的存款、欠款、可再贷行与输入卡上限刻度）。
const LEDGER_ONLY: Array[int] = [103, 114, 149]
## 带数字的提问与成交句换成不报数的现代句；原版文本不动。
const SAYS: Dictionary[int, String] = {
	105: "facility.say.bank.deposit_ask",
	108: "facility.say.bank.withdraw_ask",
	115: "facility.say.bank.borrow_ask",
	119: "facility.say.bank.repay_ask",
	106: "facility.say.bank.deposited",
	110: "facility.say.bank.withdrawn",
	116: "facility.say.bank.lent",
}
## 金额输入卡的标题（命令名）与随数额变化的一行（成交后余额、每月利息），按命令号。
const TITLES: Array[String] = [
	"facility.bank.deposit", "facility.bank.withdraw", "facility.bank.borrow", "facility.bank.repay"
]
const AFTER: Array[String] = [
	"facility.bank.after.deposit",
	"facility.bank.after.withdraw",
	"facility.bank.after.borrow",
	"facility.bank.after.repay"
]


static func run(ctx: FlowContext, command: int) -> FlowResult:
	var player: PlayerState = ctx.state.player
	var rank: int = ctx.services.economy.hero_rank()
	var offer: Dictionary = BankRules.offer(
		command, player.money, player.bank_hundreds, player.bank_remainder, rank
	)
	var limit: int = offer["limit"]
	var offered: Array = offer["messages"]
	var messages: Array[int] = []
	messages.assign(offered)
	# 原版 105/108/115/119“想存多少（0-X）？”就是数额输入的提示：作为输入框标题，不再另起
	# 一框，也不另写现代标题（主导 2026-10-23 定：原版有无单独标题查不到，只显示原版这句）。
	var prompt: int = -1
	if limit >= 0 and not messages.is_empty() and messages.back() in PROMPTS:
		prompt = messages.pop_back()
	# RC-170（DEC-MODERNIZE）：借款前就说月息。原版放款后才说 117，玩家确认数额时不知道利息；
	# 改为在问借多少之前说，放款后不再重复。只调顺序，台词与利率都是原版的。
	var interest_first: bool = prompt == LOAN_PROMPT
	if interest_first:
		messages.append(LOAN_INTEREST)
	for code: int in messages:
		if code in LEDGER_ONLY:
			continue
		# 契约 29（portrait-callsites.md 2DFF3）：64h“没什么钱可存。”由参谋（会计优先）说，2E007 关窗。
		var advisor: bool = code == NOTHING_TO_DEPOSIT
		if advisor:
			DialogPortrait.show_advisor(ctx, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST)
		await ctx.ui.show_text(_line(code, player, limit, 0))
		if advisor:
			DialogPortrait.close(ctx)
	if limit < 0:
		return FlowResult.make()
	var economy: EconomyService = ctx.services.economy
	var after: Callable = func(amount: int) -> TextRef:
		var plan: Dictionary = economy.bank_preview(command, amount)
		var balance: int = plan["balance_after"]
		var interest: int = plan["monthly_interest"]
		return TextRef.ui(AFTER[command], [absi(balance), absi(interest)])
	var choice: Choice = await ctx.ui.input_number(
		_line(prompt, player, limit, 0),
		0,
		limit,
		0,
		-1,
		null,
		TextRef.ui(TITLES[command]),
		_line(prompt, player, limit, 0),
		after
	)
	if choice.cancelled:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if choice.value == 0:
		return FlowResult.make()
	var result: Dictionary = ctx.services.economy.bank_transaction(command, choice.value, rank)
	var cleared: bool = (
		command == BankRules.REPAY and player.bank_hundreds == 0 and player.bank_remainder == 0
	)
	for code: int in result["messages"]:
		if ((interest_first or cleared) and code == LOAN_INTEREST) or code in LEDGER_ONLY:
			continue
		await ctx.ui.show_text(_line(code, player, limit, choice.value))
	return FlowResult.make()


## 对白一句：去数字的句子换现代键，其余照原版消息号取参数。
static func _line(code: int, player: PlayerState, limit: int, amount: int) -> TextRef:
	if SAYS.has(code):
		return TextRef.ui(SAYS[code])
	return TextRef.ui("bank.message", _args(code, player, limit, amount))


## 中文 MAIN.EXE 银行例程（2E075..2E40D）各消息推入的 %ld：103 当前余额；105/108/114/115/119
## 本次上限（114 与 115 推同一借款上限）；106/110/116 本次金额；149 欠款（余额取负）。
static func _args(code: int, player: PlayerState, limit: int, amount: int) -> Array:
	var balance: int = BankRules.balance(player.bank_hundreds, player.bank_remainder)
	match code:
		103:
			return [code, balance]
		105, 108, 114, 115, 119:
			return [code, limit]
		106, 110, 116:
			return [code, amount]
		149:
			return [code, -balance]
	return [code]
