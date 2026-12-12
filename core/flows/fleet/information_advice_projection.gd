# R7 #312：DOS中文MAIN SHA5854c3fc…，22045/22102/22284/22D37。
# 信息窗口只读数据；地图完整交互仍由InfoMenuFlow保留诊断。
class_name InformationAdviceProjection
extends RefCounted

# 原测绘位图有效90列45行，每行12字节；WorldState展开保留96位步长。
const CHART_COLUMNS: int = 90
const CHART_ROWS: int = 45
const CHART_STRIDE: int = 96


## 22102：activity1船槽升序、货位顺序；WORD数量累加，唯一商品保首次顺序。
static func goods(state: GameState) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var indices: Dictionary[int, int] = {}
	for desc: FleetShip in SupplyRules.active(state):
		var inv: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		for index: int in mini(inv.cargo_goods_ids.size(), inv.cargo_amounts.size()):
			var id: int = inv.cargo_goods_ids[index]
			if id == -1:
				continue
			if not indices.has(id):
				indices[id] = rows.size()
				rows.append({"goods_id": id, "quantity": 0})
			var row: Dictionary = rows[indices[id]]
			var previous: int = row["quantity"]
			row["quantity"] = IntOps.u16(previous + inv.cargo_amounts[index])
	return rows


## 22045：原普通港ID升序、visited门、signed WORD严格改善；无正值保初值港0。
## 22075/22092复用经济卖价：特产基价/200，地区售价/100，均有(rate+50)。
static func best_port(
	state: GameState, data: GameData, economy: EconomyService, goods_id: int
) -> int:
	var selected: int = 0
	var best: int = 0
	if economy == null:
		return selected
	var ids: PackedInt32Array = data.ids(&"ports")
	ids.sort()
	for id: int in ids:
		if state.port(id) == null:
			continue
		var location: PortLocation = LookoutFlow.find_port(state, id)
		if location == null or not location.visited:
			continue
		var quote: int = IntOps.s16(economy.get_price(id, goods_id))
		if quote > best:
			best = quote
			selected = id
	return selected


## 221D5..2227C：主角会计技能优先；否则原名册序的每个post4均发言。
static func speakers(state: GameState) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var hero: Person = state.person(state.player.hero_id)
	if hero != null and hero.skills.has("accounting"):
		rows.append({"person_id": hero.id, "message_id": 848})
		return rows
	for id: int in state.party.person_ids:
		var person: Person = state.person(id)
		if person == null or person.post != Person.Post.ACCOUNTANT:
			continue
		rows.append(
			{"person_id": id, "message_id": 849 if person.skills.has("accounting") else 850}
		)
	return rows


## 22284：原100地点的flags80清/40置/20置；扩展遍历已注册定义，不套女侍90门。
static func discoveries(state: GameState, data: GameData) -> Array[int]:
	var ids: Array[int] = []
	for site: DiscoveryState in state.discoveries:
		if (
			not site.excluded
			and site.rumor
			and site.discovered
			and data.has_id(&"discoveries", site.id)
		):
			ids.append(site.id)
	ids.sort()
	return ids


## 中文 25DC3..25E76 MENU26 禁用掩码：位 i 置位表示第 i 项禁用（原 [A14C]/[A14D]，19520 处按位消费）。
## 无有效船禁 0、1、4、5；有船无货禁 4、5；测绘总数 0 禁 7；日志空禁 8；海上禁 9（海港地图）；
## 没有已调查的发现物禁 6（与 22284 列表同一过滤）。只读，不抽随机。
static func menu_disabled(state: GameState, data: GameData, at_sea: bool) -> int:
	var mask: int = 0
	if SupplyRules.active(state).is_empty():
		mask |= 0x33
	elif goods(state).is_empty():
		mask |= 0x30
	if state.world.total_charted == 0:
		mask |= 0x80
	if not VoyageLogFlow.available(state):
		mask |= 0x100
	if at_sea:
		mask |= 0x200
	if discoveries(state, data).is_empty():
		mask |= 0x40
	return mask


## 22D5B..22DAF：四个测绘单元逐个OR；这是选区门，不能调用揭图或改变计数。
static func chart_selection_allowed(world: WorldState, origin: Vector2i) -> bool:
	if origin.x < 0 or origin.x + 1 >= CHART_COLUMNS or origin.y < 0 or origin.y + 1 >= CHART_ROWS:
		return false
	for row: int in range(origin.y, origin.y + 2):
		for column: int in range(origin.x, origin.x + 2):
			var index: int = row * CHART_STRIDE + column
			if index < world.charted_cells.size() and world.charted_cells[index]:
				return true
	return false
