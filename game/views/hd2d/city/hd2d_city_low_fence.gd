# 矮围墙改木栅（日本 B，用户 2026-12-08 看两栏总览：“把那个土墙方块去掉”，指堺造船厂门前 19–25,83–84 那道
# 1.5 米高的素土方块；长崎北缘 50–95,18–19 同类 91 格一并改）。原版把矮围墙画成两行：北行走不进去，南行走得到。
# 换了外部房屋模型、模型段写了 low_wall 的图：不归户的墙类低盒体格（高 ≤ height_max）不再立方块，
# 地面同院子铺背街土（Hd2dCityYards.ground）；走不进去的格中线立一道细木栅（与院子围栏同桩同杆，透、不挡后面的立面），
# 走得到的格只铺地。碰撞与走格照原版不动。
# any_height（主导 12-08 晚，用户“把那个土墙方块去掉”的余项）：堺还剩 12 格 3.2 米的不归户墙类盒体（57–61,49–62 一带、
# 65–66,62、78,49–50、42,44–45），按墙原色画成米色实心方块；写了 any_height 时不论高度一并改成木栅。
# 草地 grass_back 的“矮墙周边”（near）仍只认 ≤ height_max 的矮墙，不随之外延。
class_name Hd2dCityLowFence
extends RefCounted


## 改木栅的矮围墙格（any_height 时含不论高度的不归户墙类盒体格）→ 是否走不进去（立栅）；本图没开 low_wall 时为空。
## 分户之后可调用。
static func cells(geometry: Hd2dCityGeometry) -> Dictionary:
	var found: Dictionary = {}
	if geometry.houses == null or not geometry.has_table():
		return found
	var models: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "models")
	var rule: Dictionary = Hd2dSceneDesc.section(models, "low_wall")
	if not Hd2dSceneDesc.flag(models, "enabled", false) or rule.is_empty():
		return found
	var high: float = Hd2dSceneDesc.number(rule, "height_max", 1.5)
	var any: bool = Hd2dSceneDesc.flag(rule, "any_height", false)
	var map: CityMapDef = geometry.map
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var tall: float = geometry.height(cell)
			if (
				geometry.category(cell) != "wall"
				or tall <= 0.0
				or (tall > high and not any)
				or geometry.houses.covers(cell)
			):
				continue
			found[cell] = CityMapRules.is_blocked(map, cell)
	if any and Hd2dSceneDesc.flag(rule, "roof_strips", false):
		_roof_strips(geometry, found, high)
	return found


## roof_strips（主导 12-08 晚）：与 any_height 去掉的高墙块（高 > height_max）相连、宽 1 格的不归户屋面残列
## （堺 78,46–48、42,41–43）一并改木栅；墙块去掉后它们单独立成窄高深色方柱。别的屋面残列（用户验收过）不动。
static func _roof_strips(geometry: Hd2dCityGeometry, found: Dictionary, high: float) -> void:
	var map: CityMapDef = geometry.map
	var seen: Dictionary = {}
	for key: Variant in found.keys():
		var wall: Vector2i = key
		if geometry.height(wall) <= high:
			continue
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var start: Vector2i = wall + step
			if seen.has(start) or not _leftover_roof(geometry, start):
				continue
			var strip: Array[Vector2i] = []
			var stack: Array[Vector2i] = [start]
			seen[start] = true
			while not stack.is_empty():
				var cell: Vector2i = stack.pop_back()
				strip.append(cell)
				for next_step: Vector2i in [
					Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN
				]:
					var next: Vector2i = cell + next_step
					if not seen.has(next) and _leftover_roof(geometry, next):
						seen[next] = true
						stack.append(next)
			var lo: Vector2i = strip[0]
			var hi: Vector2i = strip[0]
			for cell: Vector2i in strip:
				lo = Vector2i(mini(lo.x, cell.x), mini(lo.y, cell.y))
				hi = Vector2i(maxi(hi.x, cell.x), maxi(hi.y, cell.y))
			if lo.x != hi.x and lo.y != hi.y:
				continue
			for cell: Vector2i in strip:
				found[cell] = CityMapRules.is_blocked(map, cell)


static func _leftover_roof(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	var map: CityMapDef = geometry.map
	if cell.x < 0 or cell.y < 0 or cell.x >= map.width or cell.y >= map.height:
		return false
	return (
		geometry.category(cell) == "roof"
		and geometry.height(cell) > 0.0
		and not geometry.houses.covers(cell)
	)


## 该格上下左右 reach 格内（切比雪夫）有原版矮围墙格（墙类、0 < 高 ≤ height_max，归不归户都算）。
## 本图没开 low_wall 时恒为假。铺地 grass_back 用（主导 12-08：草地只改矮墙周边）。
static func near(geometry: Hd2dCityGeometry, cell: Vector2i, reach: int) -> bool:
	var models: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "models")
	var rule: Dictionary = Hd2dSceneDesc.section(models, "low_wall")
	if not Hd2dSceneDesc.flag(models, "enabled", false) or rule.is_empty():
		return false
	var high: float = Hd2dSceneDesc.number(rule, "height_max", 1.5)
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var next: Vector2i = cell + Vector2i(dx, dy)
			if (
				next.x < 0
				or next.y < 0
				or next.x >= geometry.map.width
				or next.y >= geometry.map.height
			):
				continue
			var tall: float = geometry.height(next)
			if geometry.category(next) == "wall" and tall > 0.0 and tall <= high:
				return true
	return false


## 木栅：走不进去的格中心各立一根桩，与右邻、下邻同类格之间连两道横杆。
static func build(geometry: Hd2dCityGeometry, root: Node3D) -> void:
	var low: Dictionary = cells(geometry)
	var size: float = geometry.cell_size
	var uprights: Array[Transform3D] = []
	var rails: Array[Transform3D] = []
	for key: Variant in low.keys():
		var cell: Vector2i = key
		var shut: bool = low[cell]
		if not shut:
			continue
		var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * size
		var post: Vector3 = Hd2dCityYards.POST
		uprights.append(
			Transform3D(Basis.from_scale(post), Vector3(center.x, post.y * 0.5, center.y))
		)
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			var also: bool = low.get(next, false)
			if not also:
				continue
			var middle: Vector2 = center + Vector2(step) * size * 0.5
			var thin: float = Hd2dCityYards.RAIL
			var scale: Vector3 = (
				Vector3(size, thin, thin) if step.y == 0 else Vector3(thin, thin, size)
			)
			for height: float in Hd2dCityYards.RAILS:
				rails.append(
					Transform3D(Basis.from_scale(scale), Vector3(middle.x, height, middle.y))
				)
	var color: Color = Color("5e4330")
	for part: Array in [["LowFencePosts", uprights], ["LowFenceRails", rails]]:
		var transforms: Array[Transform3D] = part[1]
		if transforms.is_empty():
			continue
		var node: MultiMeshInstance3D = Hd2dPlaceholder.boxes(transforms, color, Vector3.ONE)
		node.name = part[0]
		node.material_override = geometry._surface_material(color, null, false, false, null)
		root.add_child(node)
