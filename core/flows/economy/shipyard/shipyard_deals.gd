# 用户 11-26 成交卡铺开：造船厂“获得新船”通知（买旧船、领新船共用）。只发事件，不改判定与数值。
class_name ShipyardDeals
extends RefCounted


## paid：实付金额（负数是旧船折价多出来的所得）；used：买旧船（否则是领订造的新船）。
## 船型名与船名分开给，界面决定怎么拼。
static func acquired(ctx: FlowContext, uid: int, type_id: int, paid: int, used: bool) -> void:
	var ship: Ship = ctx.state.ship(uid)
	if ship == null:
		return
	var definition: ShipTypeDef = ctx.data.ship_type(type_id)
	var kind: TextRef = (
		TextRef.of(StringName(definition.name_text_id)) if definition != null else null
	)
	var data: Dictionary = {
		"name": InformationText.ship_name(ship),
		"type": kind,
		"type_id": type_id,
		"money": paid,
		"used": used,
	}
	ctx.events.emit(&"shipyard.ship_acquired", data)
