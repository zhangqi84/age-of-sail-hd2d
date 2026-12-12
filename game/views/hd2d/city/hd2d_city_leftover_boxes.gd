# RC-073 遗留（主导 2026-10-28 复看伦敦 (23,20)，选 B）：分户没接管的留存盒体（原版墙格立成的盒子）紧贴着某户时，
# 那户挡人掀顶后它孤零零剩一条，顶面铺着屋瓦，像主角头顶的一道横条。紧贴某户的留存盒体并进那户的遮挡盒，
# 跟着一起淡出；顶面（盒体顶面材质 use_top）在掀顶时隐去（hd2d_occluder_fade.gdshader）。
# 新大陆（hd2d-city.md 9.28）：紧贴某户的留存格还改用那户的墙面、屋面材质（owners，Hd2dCityBoxes）。
class_name Hd2dCityLeftoverBoxes
extends RefCounted


## 搭城期间（留存格压低之后、逐格缓存还在）调用。每户紧贴（占地四边外一圈，不含四角）的留存盒体格的包围盒（世界坐标，米）：House → AABB；没有的户不在表里。
static func attached(geometry: Hd2dCityGeometry) -> Dictionary:
	var result: Dictionary = {}
	var size: float = geometry.cell_size
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		for cell: Vector2i in _ring(geometry, house):
			var box: AABB = AABB(
				Vector3(cell.x * size, 0.0, cell.y * size),
				Vector3(size, geometry.height(cell), size)
			)
			var found: AABB = result.get(house, box)
			result[house] = found.merge(box)
	return result


## 紧贴某户的留存格 → 那户（贴着几户时取先分出的那户）。
static func owners(geometry: Hd2dCityGeometry) -> Dictionary:
	var result: Dictionary = {}
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		for cell: Vector2i in _ring(geometry, house):
			if not result.has(cell):
				result[cell] = house
	return result


## 户占地四边外一圈（不含四角）里的留存盒体格：在地图内、立盒体、不归任何户。
static func _ring(geometry: Hd2dCityGeometry, house: Hd2dCityHouses.House) -> Array[Vector2i]:
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	var ring: Array[Vector2i] = []
	for x: int in range(house.x0, house.x1):
		ring.append(Vector2i(x, house.z0 - 1))
		ring.append(Vector2i(x, house.z1))
	for z: int in range(house.z0, house.z1):
		ring.append(Vector2i(house.x0 - 1, z))
		ring.append(Vector2i(house.x1, z))
	var found: Array[Vector2i] = []
	for cell: Vector2i in ring:
		if bounds.has_point(cell) and not geometry.houses.covers(cell) and geometry.is_solid(cell):
			found.append(cell)
	return found
