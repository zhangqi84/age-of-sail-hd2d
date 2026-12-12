# MOD08 WORLD diplomatic-class/profit-aid；中文1D1CF..1D438、1DBF6..1DCC8。
class_name NationMath
extends RefCounted

# 中文MAIN 4774E，36单元按(bucket*4+power)*3+flags读取。
const DIPLOMACY: Array[int] = [
	0,
	3,
	0,
	1,
	3,
	5,
	0,
	3,
	1,
	1,
	3,
	5,
	6,
	4,
	9,
	1,
	3,
	10,
	6,
	7,
	9,
	0,
	3,
	10,
	6,
	4,
	2,
	6,
	3,
	1,
	6,
	7,
	8,
	6,
	7,
	8
]


static func classify(own: int, other: int, relation: int, flags: int, rng: GameRng) -> int:
	own = IntOps.s16(own)
	other = IntOps.s16(other)
	var power: int = 2 if own > other else 3
	if IntOps.div_trunc(own, 2) > other:
		power = 0
	elif IntOps.div_trunc(other, 2) > own:
		power = 1
	var status: int = 0 if flags & 32 else (1 if flags & 16 else 2)
	var index: int = (4 * IntOps.div_trunc(relation + 9, 40) + power) * 3 + status
	if index < 0 or index >= DIPLOMACY.size():
		# TODO(needs-research): 异常高关系原码读越表；不猜邻接内存，不消费随机。
		Diagnostics.warn(&"world.diplomatic_table_outside", {"relation": relation})
		return -1
	var code: int = DIPLOMACY[index]
	match code:
		7:
			return 3 if rng.roll(100, &"world.relation.class7") < relation else 0
		8:
			return 2 if rng.roll(100, &"world.relation.class8") > relation else 0
		9, 10:
			var roll: int = rng.roll(20 if code == 9 else 10, &"world.relation.class9_10")
			return 2 if roll + 30 > relation else 0
	return code


## +05/+06先BYTE回绕再min100；+08总量不封顶，只回绕；+07的FF映射-1。
static func aid(friendship: int, rank: int, profit: int, old: Vector4i) -> Vector4i:
	if friendship < 70:
		return Vector4i(0, 0, -1, 0)
	if friendship < 130:
		return old
	var value: int = IntOps.u8(rank) * IntOps.s16(profit)
	var count: int = IntOps.u16(IntOps.div_trunc(value, 4000))
	return Vector4i(
		mini(100, IntOps.u8(old.x + IntOps.div_trunc(value, 3000))),
		mini(100, IntOps.u8(old.y + IntOps.div_trunc(value, 1000))),
		mini(7, count),
		IntOps.u8(old.w + mini(10, count))
	)


## 中文1CE19..1CF3A：正常默认7，无同国友好度排除；严格比较保留首个平分。
static func target(nation: NationState, profits: Array[int], friendship: int, rng: GameRng) -> int:
	var pirate: bool = nation.id == NationDomain.PIRATES
	var selected: int = 0 if pirate else 7
	var best: int = 0 if pirate else 65535
	for candidate: int in range(NationDomain.KINGDOMS if pirate else NationDomain.KINGDOMS + 1):
		if candidate == nation.id:
			continue
		var relation: int = nation.relations[candidate]
		var profit: int = IntOps.s16(profits[candidate])
		var score: int = IntOps.u16(
			(100 - relation) * profit if pirate else IntOps.div_trunc(relation * profit, 100)
		)
		if (score > best) if pirate else (score < best):
			best = score
			selected = candidate
	var bound: int = 50 if pirate else 180 - nation.aggression
	if rng.roll(bound, &"world.nation.target") + 100 < absi(IntOps.s16(200 - friendship)):
		selected = 7
	return selected


## 中文1CF3A..1D005：offensive的3/6中间值被末尾4/5覆盖，保留原fallthrough。
static func strategy(nation: NationState, other_profit: int, rng: GameRng) -> int:
	if nation.id == NationDomain.PIRATES:
		return 7 if nation.target_nation == 7 else 8
	var own: int = IntOps.s16(nation.guild_profit)
	var other: int = IntOps.s16(other_profit)
	var bound: int = 90 if own > other else 120
	if nation.aggression > rng.roll(bound, &"world.nation.strategy"):
		return 4 if other > own else 5
	return rng.roll(3, &"world.nation.peace_strategy")
