# 门旁大件道具让开墙（主导 2026-11-22 转用户：地摊“往门边侧处放远一点，不要贴着建筑物那么近”）。
# 分户规则 flank_space 登记的道具键（{size: [宽, 深] 米, wall_gap: 米}）不按格心摆：放在户的左或右墙外，
# 离侧墙留 wall_gap 米，正面与户的南墙线齐（不伸到门前路上），朝南不随机转。占到的格都要是空地：在图内、
# 不归户、是地面或草地、没栽树、没摆过道具、不是本区街面铺装（不压路沿）；先试门旁格所在一侧，放不下再试另一侧，
# 两侧都放不下时不摆。只读几何的公有查询，不抽随机。
class_name Hd2dCityFlankSpace
extends RefCounted


## 道具键在本区 flank_space 里的登记（没有时为空表）。
static func spec(geometry: Hd2dCityGeometry, key: String) -> Dictionary:
	return Hd2dSceneDesc.section(Hd2dSceneDesc.section(geometry.houses.spec, "flank_space"), key)


## 摆位：[底面中心（米）, 占到的格]；两侧都放不下时为空数组。left 为先试左侧。
static func place(
	geometry: Hd2dCityGeometry,
	house: Hd2dCityHouses.House,
	found: Dictionary,
	left: bool,
	trees: Dictionary,
	placed: Array[Vector2i]
) -> Array:
	var raw: Variant = found.get("size", [1.0, 1.0])
	var size: Array = raw if raw is Array else []
	if size.size() < 2:
		size = [1.0, 1.0]
	var wide: float = size[0]
	var deep: float = size[1]
	var gap: float = Hd2dSceneDesc.number(found, "wall_gap", 0.5)
	var center_z: float = house.wz1 - deep * 0.5
	for side: bool in [left, not left]:
		var center_x: float = house.wx0 - gap - wide * 0.5 if side else house.wx1 + gap + wide * 0.5
		var rect: Rect2 = Rect2(center_x - wide * 0.5, center_z - deep * 0.5, wide, deep)
		var cells: Array[Vector2i] = _cells(geometry, rect)
		if not cells.is_empty() and _free(geometry, cells, trees, placed):
			return [Vector3(center_x, 0.0, center_z), cells]
	return []


## 矩形（米）占到的格。
static func _cells(geometry: Hd2dCityGeometry, rect: Rect2) -> Array[Vector2i]:
	var cell: float = geometry.houses.cell_meters
	var cells: Array[Vector2i] = []
	for z: int in range(floori(rect.position.y / cell), ceili(rect.end.y / cell)):
		for x: int in range(floori(rect.position.x / cell), ceili(rect.end.x / cell)):
			cells.append(Vector2i(x, z))
	return cells


static func _free(
	geometry: Hd2dCityGeometry, cells: Array[Vector2i], trees: Dictionary, placed: Array[Vector2i]
) -> bool:
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	var street: String = Hd2dSceneDesc.text(Hd2dCityPaving.keys_for(geometry), "street", "")
	for cell: Vector2i in cells:
		var kind: String = geometry.category(cell)
		if (
			not bounds.has_point(cell)
			or geometry.houses.covers(cell)
			or geometry.houses.yards.has(cell)
			or trees.has(cell)
			or placed.has(cell)
			or not (kind in Hd2dCityPaving.GROUND or kind == Hd2dCityPaving.GRASS)
		):
			return false
		if not street.is_empty() and geometry.art_key(cell, "material") == street:
			return false
	return true
