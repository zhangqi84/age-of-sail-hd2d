# MOD03:DOS-CH prefix:360，CH MAIN 1BAF0..1BB46 / 36D73..36E03。
# 原点存世界X；模720仅用于分区边界。滚动每轴最多一格，相等不动。
class_name SeaViewRules
extends RefCounted


static func initialize(pos: Vector2i) -> Vector2i:
	var strip: int = IntOps.div_trunc(pos.x, 720) * 720
	return Vector2i(clampi(pos.x - 11, strip, strip + 696), clampi(pos.y - 11, 0, 1056))


static func follow(origin: Vector2i, pos: Vector2i, distance: int) -> Vector2i:
	var margin: int = IntOps.u8(distance)
	var relative: Vector2i = Vector2i(IntOps.s16(pos.x - origin.x), IntOps.s16(pos.y - origin.y))
	if relative.x < 11 - margin and posmod(origin.x, 720) > 0:
		origin.x -= 1
	elif relative.x > 11 + margin and posmod(origin.x, 720) < 696:
		origin.x += 1
	if relative.y < 11 - margin and origin.y > 0:
		origin.y -= 1
	elif relative.y > 11 + margin and origin.y < 1056:
		origin.y += 1
	return origin


## MOD07:C:DOS-EN:health-display D5E6..D674，先WORD乘积最大值，再除100。
static func lookout_range(state: GameState, telescope: bool) -> int:
	var maximum: int = 0
	for desc: FleetShip in SupplyRules.active(state):
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		if inventory != null:
			maximum = maxi(maximum, IntOps.u16(inventory.secondary_crew_percent * desc.crew))
	return mini(12, IntOps.div_trunc(maximum, 100)) * (2 if telescope else 1)
