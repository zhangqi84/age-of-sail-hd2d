# MOD07-A:growth-reuse；Windows共同41A4C0及growth-shared-contract-and-errata。
# 门槛循环和随机包装分离；不在奖励入口臆造航行/战斗奖励生产者。
class_name GrowthRules
extends RefCounted

const ATTRIBUTES: Array[StringName] = [
	&"leadership",
	&"seamanship",
	&"knowledge",
	&"intuition",
	&"courage",
	&"swordplay",
	&"charm",
	&"luck"
]


## raised：航海升级时依次收到 20E14 后三次 R3（统御力、航海术、知识）的实际增量，供升级消息拼接。
static func add(
	person: Person, kind: StringName, amount: int, rng: GameRng, raised: Array[int] = []
) -> int:
	if kind not in [&"navigation", &"battle"] or person == null or rng == null:
		Diagnostics.warn(&"fleet.experience_argument")
		return 0
	var level: int = person.nav_level if kind == &"navigation" else person.battle_level
	var xp: int = person.nav_exp if kind == &"navigation" else person.battle_exp
	xp = IntOps.s16(xp + IntOps.s16(amount))
	var gained: int = 0
	while xp >= threshold(level):
		if level >= 100:
			xp = 0
			break
		xp -= threshold(level)
		level += 1
		gained += 1
	if kind == &"navigation":
		person.nav_level = level
		person.nav_exp = xp
	else:
		person.battle_level = level
		person.battle_exp = xp
	if gained == 0:
		return 0
	for index: int in 4:
		_raise(person, ATTRIBUTES[index], rng, 3, "common")
	if kind == &"navigation":
		for index: int in 3:
			raised.append(_raise(person, ATTRIBUTES[index], rng, 3, "navigation"))
	else:
		for index: int in gained:
			_raise(person, &"courage", rng, 3, "battle")
			_raise(person, &"swordplay", rng, 2, "battle")
	return gained


## 只读快照：ATTRIBUTES 各项当前值（通知卡片比对增量用，不碰随机）。
static func snapshot(person: Person) -> Dictionary:
	var result: Dictionary = {}
	if person == null:
		return result
	for attribute: StringName in ATTRIBUTES:
		var value: int = person.get(attribute)
		result[attribute] = value
	return result


## 与 snapshot 比，涨了的属性及增量；没涨的不列。
static func raised_since(person: Person, before: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if person == null:
		return result
	for attribute: StringName in ATTRIBUTES:
		var now: int = person.get(attribute)
		var was: int = before.get(attribute, now)
		if now != was:
			result[attribute] = now - was
	return result


static func threshold(level: int) -> int:
	var bounded: int = mini(level, 18)
	return 30 * bounded * bounded


## 中文20E79..20EAD：增量 = min(100-原值, R(bound))，返回实际增量。
static func _raise(
	person: Person, field: StringName, rng: GameRng, bound: int, phase: String
) -> int:
	var current: int = person.get(field)
	var roll: int = rng.roll(bound, StringName("growth.%s.%s" % [phase, field]))
	person.set(field, mini(100, current + roll))
	var after: int = person.get(field)
	return after - current
