# K10 建筑7教学：制图学者、测量与炮术居民的门槛和学费（#319）。
# 出处：docs/research/scholar-teaching.md；中文MAIN SHA5854c3fc，32B3A、32FB6、330F5。
class_name TeachingRules
extends RefCounted

## 原技能位顺序（人物+30）：bit2炮术、bit3制图、bit4测量。
const SKILL_ORDER: Array[String] = ["negotiation", "accounting", "gunnery", "cartography", "survey"]
## 32BC5：学费上限60000。
const PRICE_CAP: int = 60000


## 中文32BA5..32BCD（33054/33193同式）：
## min(u16((5000 / (u8(charm)/5 + 1) + 200) * 100), 60000)；乘积只取低16位。
static func price(charm: int) -> int:
	var divisor: int = IntOps.div_trunc(IntOps.u8(charm), 5) + 1
	var base: int = IntOps.div_trunc(5000, divisor) + 200
	return mini(IntOps.u16(base * 100), PRICE_CAP)


## 首个低于门槛的属性下标（按原表顺序）；全部达标返回-1。
static func first_shortfall(
	hero: Person, abilities: Array[StringName], minimums: Array[int]
) -> int:
	for index: int in abilities.size():
		var value: int = hero.get(abilities[index])
		if value < minimums[index]:
			return index
	return -1


## 原32C1C/330E2/33221按位OR授技；结果按原位序排列，不改其他技能。
static func with_skill(skills: Array[String], skill: String) -> Array[String]:
	var result: Array[String] = []
	for name: String in SKILL_ORDER:
		if name == skill or skills.has(name):
			result.append(name)
	for name: String in skills:
		if not result.has(name):
			result.append(name)
	return result
