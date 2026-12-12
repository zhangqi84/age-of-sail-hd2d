# A3 王宫援助卡（只读）：资助金额与赠船，加上原版各道门的结果；数字与 PalaceGoldFlow、PalaceShipFlow 同一判定。
# 原版没有确认步骤（462、464 那次等键就是领取），这里只给卡片要显示的数据，不改流程。
class_name PalaceAid
extends RefCounted


## 本港王宫的援助。没有王宫（不是首都）时 valid 为假。gold_blocked、ship_blocked 为空表示可领，
## 其余取值见 PalaceGoldFlow.blocked、PalaceShipFlow.blocked。船的数值取 ShipTypeDef。
static func info(ctx: FlowContext, port_id: int) -> Dictionary:
	var world: WorldService = ctx.services.world as WorldService
	var nation: NationState = world.palace_nation(port_id) if world != null else null
	if nation == null:
		return {"valid": false}
	var money: int = IntOps.s32(ctx.services.economy.get_money())
	var gold: int = nation.gold_aid_thousands * 1000
	var result: Dictionary = {
		"valid": true,
		"nation_id": nation.id,
		"gold": gold,
		"money": money,
		"money_after": money + gold,
		"gold_blocked": PalaceGoldFlow.blocked(ctx, nation),
		"ship_type_id": nation.aid_ship_type_id,
		"ship_count": nation.aid_ship_count,
		"ship_blocked": PalaceShipFlow.blocked(ctx, nation, port_id)
	}
	var definition: ShipTypeDef = ctx.data.ship_type(nation.aid_ship_type_id)
	if definition != null:
		result["ship_name"] = TextRef.of(StringName(definition.name_text_id))
		result["ship_durability"] = definition.base_durability
		result["ship_capacity"] = definition.capacity
		result["ship_cannon_slots"] = definition.cannon_slots
	return result
