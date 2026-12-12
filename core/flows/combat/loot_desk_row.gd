# RC-262 战利品清单左栏的一种货：货池里剩多少，只读。
class_name LootDeskRow
extends RefCounted

## water、food、materials、ammunition 或 goods。
var kind: StringName
## 商品 id；补给为 -1。
var goods_id: int = -1
var name: TextRef
var amount: int = 0


static func of(item: ShipCargoAmount) -> LootDeskRow:
	var line: LootDeskRow = LootDeskRow.new()
	line.kind = item.kind
	line.goods_id = item.goods_id
	line.name = TextRef.ui("combat.loot.item", [item.kind, item.goods_id])
	line.amount = item.amount
	return line


func matches(item: ShipCargoAmount) -> bool:
	return kind == item.kind and goods_id == item.goods_id
