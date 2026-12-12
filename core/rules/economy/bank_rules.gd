# MOD06:DOS-EN:FACILITY:08:COMMAND:00..03；银行保留signed百金和byte余数。
# 不统一规范化等值编码：负整百债务的余数100会影响下次借款资格。
class_name BankRules
extends RefCounted

const DEPOSIT: int = 0
const WITHDRAW: int = 1
const BORROW: int = 2
const REPAY: int = 3
const CASH_CAP: int = 600000000


static func balance(hundreds: int, remainder: int) -> int:
	return 100 * IntOps.s16(hundreds) + IntOps.u8(remainder)


static func offer(command: int, cash: int, hundreds: int, remainder: int, rank: int) -> Dictionary:
	var value: int = balance(hundreds, remainder)
	var money: int = IntOps.s32(cash)
	var high: int = IntOps.s16(hundreds)
	var messages: Array[int] = []
	var limit: int = -1
	match command:
		DEPOSIT:
			if money <= 1000:
				messages = [100]
			elif high >= 10000:
				messages = [101]
			elif high < 0:
				messages = [102]
			else:
				messages = [103 if value != 0 else 104, 105]
				limit = mini(money, 1000000 - value)
		WITHDRAW:
			if value < 1:
				messages = [104]
			elif money > 599999900:
				messages = [107]
			else:
				messages = [103, 108]
				limit = value
		BORROW:
			var r: int = IntOps.u8(rank)
			var gate: int = IntOps.s16(-100 * r * r - 10)
			if value > 0:
				messages = [111]
			elif high <= gate:
				messages = [113]
			else:
				if money >= 1000000:
					messages.append(112)
				messages.append_array([114, 115])
				limit = 10000 * r * r + value + 1000
		REPAY:
			if value >= 0:
				messages = [118]
			else:
				messages = [149, 119]
				limit = maxi(0, mini(money, -value))
	return {"limit": limit, "messages": messages}


static func commit(
	command: int, cash: int, hundreds: int, remainder: int, amount: int, rank: int
) -> Dictionary:
	var plan: Dictionary = offer(command, cash, hundreds, remainder, rank)
	var limit: int = plan["limit"]
	var original: Array[int] = [cash, hundreds, remainder]
	if amount <= 0 or amount > limit:
		return {"state": original, "messages": [], "committed": false}
	var money: int = IntOps.s32(cash)
	if command == WITHDRAW and money + amount > CASH_CAP:
		return {"state": original, "messages": [109], "committed": false}
	var value: int = balance(hundreds, remainder)
	var delta: int = amount if command in [WITHDRAW, BORROW] else -amount
	money = IntOps.u32(money + delta)
	value -= delta
	var encoded: Array[int] = encode(value, command in [BORROW, REPAY])
	var messages: Array[int] = []
	match command:
		DEPOSIT:
			messages = [106, 103]
		WITHDRAW:
			messages = [110, 103]
		BORROW:
			messages = [116, 117]
		REPAY:
			# bank-debt-probes：清欠仍显示117；118是进入时无欠款门。
			messages = [120, 117]
	return {"state": [money, encoded[0], encoded[1]], "messages": messages, "committed": true}


## A3 只读预览（不改状态）：按 commit 的同一判定算这笔成交后的现金、余额（负为欠款）与下月结息的变化
## （NationCalendarRules.bank，存款为正、欠款利息为负）。数额不合法时 committed 为假，其余为成交前的值。
static func preview(
	command: int, cash: int, hundreds: int, remainder: int, amount: int, rank: int
) -> Dictionary:
	var result: Dictionary = commit(command, cash, hundreds, remainder, amount, rank)
	var state: Array = result["state"]
	var after_hundreds: int = state[1]
	var after_remainder: int = state[2]
	return {
		"committed": result["committed"],
		"cash_after": state[0],
		"balance_after": balance(after_hundreds, after_remainder),
		"monthly_interest": monthly_interest(after_hundreds, after_remainder)
	}


## 下一次月结时余额的变化：NationCalendarRules.bank 结息后减结息前（存款正、欠款负）。
static func monthly_interest(hundreds: int, remainder: int) -> int:
	var settled: Vector2i = NationCalendarRules.bank(hundreds, remainder)
	return balance(settled.x, settled.y) - balance(hundreds, remainder)


static func encode(value: int, debt_encoding: bool) -> Array[int]:
	if value == 0:
		return [0, 0]
	var high: int = IntOps.div_trunc(value, 100)
	if debt_encoding and value < 0:
		high -= 1
	return [IntOps.s16(high), IntOps.u8(value - 100 * high)]
