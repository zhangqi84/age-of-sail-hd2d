# MOD06:DOS-EN:FACILITY:02:COMMAND:05；六国支持分配与控制扫描，纯值计算。
class_name InvestmentRules
extends RefCounted


static func support(previous: Array[int], home: int, amount: int, development: int) -> Array[int]:
	var result: Array[int] = previous.duplicate()
	if development <= 0 or result.size() != 6 or home < 0 or home > 6:
		# TODO(needs-research): 零发展值原除零无正常业务语义，不捏造增益。
		Diagnostics.warn(&"investment.invalid_support_input")
		return result
	var own: int = result[home] if home < 6 else 0
	var gain: int = mini(100 - own, IntOps.div_trunc(amount, development))
	if home < 6:
		result[home] += gain
	var others: Array[int] = []
	for index: int in 6:
		if index != home and result[index] > 0:
			others.append(index)
	if others.is_empty():
		return result
	var each: int = IntOps.div_trunc(gain, others.size())
	var remainder: int = gain
	for index: int in others:
		var reduction: int = mini(result[index], each)
		result[index] -= reduction
		remainder -= reduction
	# DOS 32783..327BC：逐国每轮减1；不足份额留下的余数继续轮转。
	while remainder > 0:
		var reduced: bool = false
		for index: int in others:
			if result[index] > 0 and remainder > 0:
				result[index] -= 1
				remainder -= 1
				reduced = true
		if not reduced:
			break
	return result


static func controller(shares: Array[int]) -> int:
	var result: int = 6
	for index: int in mini(6, shares.size()):
		if shares[index] >= 75:
			result = index
	return result


static func reward(previous: int, commerce: int, industry: int) -> int:
	return mini(IntOps.u16(50000 - previous), IntOps.u16(commerce + industry))
