# 中文MAIN.EXE 2F47E/2F58A；SHA5854c3fc…；原WORD无符号声望与有符号付款比较。
class_name PermitRules
extends RefCounted


static func permit_id(location: PortLocation, tax: bool = false) -> int:
	return (location.nation_id & 7) + (35 if tax else 29)


static func fame(state: GameState) -> HeroFame:
	for record: HeroFame in state.hero_fame:
		if record.id == state.player.hero_id:
			return record
	return null


static func can_grant(state: GameState, identifier: int) -> StringName:
	var bag: Array[int] = state.party.item_ids.slice(0, 20)
	if bag.has(identifier):
		return &"already_held"
	if not bag.has(-1):
		return &"bag_full"
	return &"fame_low" if fame_message(state) != 0 else &"ok"


## 2F512/520/528：相等通过；867与868保留原来的不同提示。
static func fame_message(state: GameState) -> int:
	var record: HeroFame = fame(state)
	if record == null or IntOps.u16(record.piracy) < 1000:
		return 867
	if (
		IntOps.u16(record.piracy) < IntOps.u16(record.trade)
		or IntOps.u16(record.piracy) < IntOps.u16(record.adventure)
	):
		return 868
	return 0


## 2F686..2F6BC：保留WORD减法及signed16价格，不钳异常爵位。
static func tax_units(rank: int, same_nation: bool) -> int:
	if same_nation and IntOps.u8(rank) >= 6:
		return 0
	return IntOps.s16((7 if same_nation else 11) - IntOps.u8(rank))


## 2F6D5..2F6EA：signed32除法的AX低字再按signed16比较。
static func can_pay_tax(money: int, units: int) -> bool:
	return IntOps.s16(IntOps.div_trunc(IntOps.s32(money), 10000)) >= units
