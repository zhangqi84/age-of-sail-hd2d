# #82：原舰队编组槽分类，非实体ID；中文142C6/14544/14A9E/15DDF共用。
class_name BattleFleetRoles
extends RefCounted

const GROUP_SIZE: int = NationDomain.FLEETS_PER_NATION
# 中文16068..1617E：六国加海盗组。
const ORIGINAL_GROUPS: int = NationDomain.KINGDOMS + 1


static func merchant(slot: int) -> bool:
	return slot >= 0 and slot % GROUP_SIZE in [1, 2, 3, 4]


static func pirate(slot: int) -> bool:
	return IntOps.div_trunc(slot, GROUP_SIZE) == NationDomain.PIRATES


# 中文16068..1617E、1819C..18248：援军扫描70原记录和每国后5槽。
static func original(slot: int) -> bool:
	return slot >= 0 and slot < ORIGINAL_GROUPS * GROUP_SIZE


static func nation(slot: int) -> int:
	return IntOps.div_trunc(slot, GROUP_SIZE)


static func support_candidate(slot: int) -> bool:
	return original(slot) and slot % GROUP_SIZE >= 5


# 中文1DE71..1E081：对手成长排除六国前5槽；后3槽选择航海者模板。
static func national_front(slot: int) -> bool:
	return original(slot) and nation(slot) < NationDomain.KINGDOMS and slot % GROUP_SIZE < 5


static func rear_voyager(slot: int) -> bool:
	return original(slot) and slot % GROUP_SIZE >= 7


# 中文38A4E..38B20/38E2D..38E9D：编组位置与六国任务分类。
static func position(slot: int) -> int:
	return slot % GROUP_SIZE


static func national(slot: int) -> bool:
	return slot >= 0 and slot < NationDomain.KINGDOMS * GROUP_SIZE


static func class_range(slot: int) -> Vector2i:
	var part: int = position(slot)
	var first: int = 1 if part in [1, 2, 3, 4] else (5 if part < 7 else 7)
	return Vector2i(first, 4 if first == 1 else (6 if first == 5 else 9))


static func selector_shift(slot: int) -> int:
	var part: int = position(slot)
	return 8 if part in [1, 2, 3, 4] else (4 if part in [0, 5, 6] else 0)


# 中文1F6A5..1F8D7：原反应池严格大于首海盗槽，不加新的上界。
static func reactive_pirate(slot: int) -> bool:
	return slot > NationDomain.PIRATES * GROUP_SIZE


static func rear_position(slot: int) -> bool:
	return position(slot) >= 5


static func convoy_position(slot: int) -> bool:
	return position(slot) <= 6
