# #72 / M3D:DOSZH:UNIT：中文145DD的24字节语义投影；不复制指针/内存布局。
class_name BattleUnit
extends RefCounted

var ship_uid: int = -1
var fleet_ship_uid: int = -1
var captain_id: int = -1
var original_slot: int = -1
var ordinal: int = 0
var side: int = 0
var role: int = 0
var position: Vector2i = Vector2i.ZERO
var direction: int = 0
var charge: int = 0
var orders: int = 0
var target_uid: int = -1  # 锁定目标的 id()
var ammunition: int = 0
var firepower: PackedByteArray = [0, 0, 0, 0, 0]
var cannon_range: int = 0
var boarding_factor: int = 0
var combat_share: int = 0
var crew: int = 0
var durability: int = 0
var max_durability: int = 0
var rudder: int = 0
var sails: int = 0
var cannons: int = 0


## 单位身份：NPC 船槽共用模板船记录（同 ship_uid，ShipRules.npc_template），故按舰队船槽
## fleet_ship_uid 区分；未设时（测试夹具）退回 ship_uid。COMBAT-21 / #421。
func id() -> int:
	return fleet_ship_uid if fleet_ship_uid >= 0 else ship_uid


func can_act() -> bool:
	return crew != 0 and durability != 0 and (orders & 0x40) == 0
