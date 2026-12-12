# K08 EC-2 / REQ-M06-TRADE；DOS-EN MAIN SHA 6a02745a…a3eeb。
# economy-facilities/dos-v1/economy/contracts.json 命令00、01；每条中间截断不可合并。
class_name TradeRules
extends RefCounted


## COMMAND:00：先32位有符号基价计算，再低16乘税因子，最后无符号除10。
static func buy_price(base: int, rate: int, permit: bool) -> int:
	var ordinary: int = IntOps.u16(IntOps.div_trunc((rate + 50) * IntOps.s16(base), 100))
	return IntOps.div_trunc(IntOps.u16(ordinary * (10 if permit else 12)), 10)


## COMMAND:01：本港特产分母200，其他100，无买入税；返回u16。
static func sell_price(base: int, rate: int, specialty: bool) -> int:
	return IntOps.u16(IntOps.div_trunc((rate + 50) * IntOps.s16(base), 200 if specialty else 100))


## COMMAND:00 / EN 2A1A2：爵位只由调用方在同国港口传入。
static func bargain_floor(price: int, rank: int) -> int:
	return IntOps.div_trunc(IntOps.u16(price * (19 - rank)), 20)


## COMMAND:00 / EN 2A1A9：整数中间项向零截断。
static func bargain_threshold(price: int, floor_price: int) -> int:
	return price - IntOps.div_trunc(price - floor_price, 2)


## COMMAND:00：类别先加，随后包括该类别在内的全部10项再加。
static func buy_rates(
	rates: Array[int], category: int, quantity: int, price: int, economy: int
) -> void:
	var value: int = IntOps.u16(quantity * price)
	rates[category] = mini(100, rates[category] + mini(10, IntOps.div_trunc(value, economy + 500)))
	var common: int = mini(3, IntOps.div_trunc(value, 1000))
	for index: int in rates.size():
		rates[index] = mini(100, rates[index] + common)


## COMMAND:01 / EN 2A9F0：选类用旧价32位额；全体用选类下降后的重新报价低16额。
static func sell_rates(
	rates: Array[int],
	category: int,
	quantity: int,
	old_price: int,
	base: int,
	specialty: bool,
	economy: int
) -> void:
	var selected: int = mini(10, IntOps.div_trunc(quantity * old_price, economy + 500))
	rates[category] = maxi(0, rates[category] - selected)
	var new_price: int = sell_price(base, rates[category], specialty)
	var common: int = mini(3, IntOps.div_trunc(IntOps.u16(quantity * new_price), 1000))
	for index: int in rates.size():
		rates[index] = maxi(0, rates[index] - common)


## inherited-source-manifest ECO-001（Windows已核共同规则）：水粮分别除10；忽略空ID槽数量。
static func used_space(inventory: ShipInventory) -> int:
	var used: int = IntOps.div_trunc(inventory.water, 10) + IntOps.div_trunc(inventory.food, 10)
	used += inventory.materials + inventory.ammunition
	for index: int in inventory.cargo_goods_ids.size():
		if inventory.cargo_goods_ids[index] != -1:
			used += inventory.cargo_amounts[index]
	if used > 65535:
		# TODO(needs-research): 旧ECO-001只核正常非负低16域；异常超载不推测回绕出可用空间。
		Diagnostics.warn(&"economy.cargo_overflow_unverified", {"used": used})
	return used


## EN 1CBA2–1CBD2：十类依次R5+1；50也增加，不钳回50。
static func monthly_rates(rates: Array[int], rng: GameRng) -> void:
	for index: int in rates.size():
		var change: int = rng.roll(5, &"economy.market.monthly") + 1
		rates[index] += -change if rates[index] > 50 else change
