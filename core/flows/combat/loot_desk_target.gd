# RC-262 战利品清单俘获侧栏的一艘敌船：鼠标指向时的船卡数据，只读。
class_name LootDeskTarget
extends RefCounted

## BattleUnit.id()，作答时写回 LootDeskSpec.target。
var id: int = -1
var ship_uid: int = -1
var name: TextRef
var type_name: TextRef
var durability: int = 0
var max_durability: int = 0
var crew: int = 0
var captured: bool = false
