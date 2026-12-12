# EC7中文算术；常量来自MAIN5854c3fc，见facility数值oracle。
class_name FacilityRules
extends RefCounted
const RANK_THRESHOLDS: Array[int] = [
	500, 2000, 4500, 8000, 12500, 18000, 24500, 32000, 40000, 54400
]


## 中文20D84/3244B：低16位差，等级只在此阈值函数min18。
static func experience_gap(level: int, experience: int) -> int:
	var value: int = mini(IntOps.u8(level), 18)
	return IntOps.u16(30 * value * value - IntOps.u16(experience))


## 中文487EA，rank9是紧邻回调IP D480；越界不猜内存。
static func rank_threshold(rank: int) -> int:
	if rank >= 0 and rank < RANK_THRESHOLDS.size():
		return RANK_THRESHOLDS[rank]
	# TODO(needs-research): 更高爵位消费者越表，没有可复用的正常合同。
	Diagnostics.warn(&"fortune.rank_outside_evidence", {"rank": rank})
	return -1


## 中文2EEB7：先s16除2再乘100。
static func sale_quote(price: int) -> int:
	return IntOps.div_trunc(IntOps.s16(price), 2) * 100


## 中文2EF2A..42：乘法截低32，signed长除，ADD/ADC。
static func counter_quote(quote: int, charm: int) -> int:
	return IntOps.s32(quote + IntOps.div_trunc(IntOps.s32(IntOps.u8(charm) * quote), 200))
