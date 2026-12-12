# 验收：无（A2 海上 15、16、17、19 定稿帧：登陆点锚标、村落面板的友好度；只发表现事件，不改流程、文字与取随机）
# 登陆选点期间告诉界面“哪些邻点能登陆”，登陆菜单每次打开前告诉界面“这是村落还是无人陆地、友好度多少”。
class_name SeaLandingCue
extends RefCounted

## 登陆点：cells 为能登陆（陆地或港口）的格 [[x, y], …]；空数组表示收起。
const POINTS: StringName = &"sea.landing_points"
## 登陆菜单：village 是否村落；friendship 本次登陆累计的友好度（原版只在赠礼结果里报一次）；
## spring 本次登陆已找到泉水（A2 海上 19：卷轴标题写“泉水”）。
const MENU: StringName = &"sea.landing_menu"
## 补水表（A2 海上 19）：rows 为各活动船 {"uid", "water"（按顶栏口径换算的现有淡水）, "space"（空舱位）}。
const WATER: StringName = &"sea.landing_water"


static func points(ctx: FlowContext, cells: Array[Vector2i]) -> void:
	if ctx == null or ctx.events == null:
		return
	var rows: Array = []
	for cell: Vector2i in cells:
		rows.append([cell.x, cell.y])
	ctx.events.emit(POINTS, {"cells": rows})


static func menu(ctx: FlowContext, village: bool, friendship: int, spring: bool = false) -> void:
	if ctx != null and ctx.events != null:
		ctx.events.emit(MENU, {"village": village, "friendship": friendship, "spring": spring})


## 补水选船前报各船现有淡水与空位（只读；调用前由流程刷新过载重）。
static func water(ctx: FlowContext) -> void:
	if ctx == null or ctx.events == null:
		return
	var rows: Array = []
	for desc: FleetShip in SupplyRules.active(ctx.state):
		var ship: Ship = ctx.state.ship(desc.ship_uid)
		var inventory: ShipInventory = ShipRules.inventory(ctx.state, desc.ship_uid)
		if ship == null or inventory == null:
			continue
		(
			rows
			. append(
				{
					"uid": desc.ship_uid,
					"water": SupplyRules.shown(IntOps.s16(inventory.water)),
					# 超载的船（载重已过舱位）表里记 0，不照 16 位回绕写成六万多。
					"space": maxi(0, ship.cargo_capacity - inventory.load_cache),
				}
			)
		)
	ctx.events.emit(WATER, {"rows": rows})
