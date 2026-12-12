# MOD08中文1CAA8..1CC80；月份零基，银行负数拆分与设施借还编码不同。
class_name NationCalendarRules
extends RefCounted

## 银行月息（百分比）：存款 3%、欠款 10%（原版 117“月息定为10%”）。
const DEPOSIT_RATE: int = 3
const LOAN_RATE: int = 10


static func bank(hundreds: int, remainder: int) -> Vector2i:
	var value: int = IntOps.s16(hundreds) * 100 + IntOps.u8(remainder)
	var rate: int = LOAN_RATE if IntOps.s16(hundreds) < 0 else DEPOSIT_RATE
	value = clampi(IntOps.s32(value + IntOps.div_trunc(value * rate, 100)), -1000000, 1000000)
	var high: int = IntOps.div_trunc(value - (99 if value < 0 else 0), 100)
	return Vector2i(IntOps.s16(high), IntOps.u8(value - 100 * high))


static func monthly_port(port: PortState, rng: GameRng) -> Dictionary:
	var rates: Array[int] = port.market_rates.duplicate()
	for category: int in rates.size():
		var change: int = rng.roll(5, &"world.port.monthly_rate") + 1
		rates[category] = IntOps.u8(rates[category] + (-change if rates[category] > 50 else change))
	return {
		"commerce":
		mini(1000, IntOps.u16(port.commerce + IntOps.div_trunc(port.commerce_investment, 300))),
		"industry":
		mini(1000, IntOps.u16(port.industry + IntOps.div_trunc(port.industry_investment, 300))),
		"commerce_investment": 0,
		"industry_investment": 0,
		"market_rates": rates
	}
