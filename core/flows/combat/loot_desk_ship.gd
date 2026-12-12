# RC-262 战利品清单右栏的一艘我方船：船名、船型、舱位与船上的货，只读。
# 舱位口径同货池分配（水粮按十单位一份），与 ShipCargoPool.limit 一致。
class_name LootDeskShip
extends RefCounted

var uid: int = -1
var name: TextRef
var type_name: TextRef
var capacity: int = 0
var used: int = 0
## 船卡第三行（原型：耐久／水手／空舱）：海战中的耐久与水手，不在场时为 -1。
var durability: int = -1
var max_durability: int = 0
var crew: int = -1
## 船上各货（水粮按份）。
var cargo: Array[LootDeskRow] = []
## 这一轮新俘获的船。
var captured: bool = false


func space() -> int:
	return maxi(0, capacity - used)


## 船上某种货的数量。
func held(line: LootDeskRow) -> int:
	for item: LootDeskRow in cargo:
		if item.kind == line.kind and item.goods_id == line.goods_id:
			return item.amount
	return 0
