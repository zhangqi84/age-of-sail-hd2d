# RCW-0277：半脚格留出可踩的内侧，护沿只占外侧。使用补丁后的图块，换成平地即拆除。
class_name Hd2dCityCurbs
extends RefCounted

const WEST: Dictionary = {0: [31, 32, 33], 1: [22], 2: [22], 5: [32]}
const EAST: Dictionary = {0: [36, 37, 38, 39], 1: [27], 2: [27], 5: [37]}


static func build(geometry: Hd2dCityGeometry) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Curbs"
	var map: CityMapDef = geometry.map
	if not geometry.has_table() or not WEST.has(map.tileset_id):
		return root
	var west: Array = WEST[map.tileset_id]
	var east: Array = EAST[map.tileset_id]
	var stones: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	var timber: Array[Transform3D] = []
	for index: int in map.tiles.size():
		var tile: int = map.tiles[index]
		var cell: Vector2i = Vector2i(index % map.width, index / map.width)
		var center: Vector3 = Vector3(cell.x + 0.5, 0.0, cell.y + 0.5)
		if map.tileset_id == 0 and tile in [110, 111, 112] and not geometry.stands_on(cell):
			_rack(timber, center)
		if not west.has(tile) and not east.has(tile):
			continue
		if not _exposed(geometry, cell):
			continue
		center.x += -0.38 if west.has(tile) else 0.38
		stones.append(_block(center, Vector3(0.22, 0.4, 1.0)))
		caps.append(_block(center + Vector3.UP * 0.4, Vector3(0.24, 0.08, 0.985)))
	var color: Color = geometry.colors.get("quay", geometry.colors.get("coast", Color.GRAY))
	_batch(root, "Stone", stones, color)
	_batch(root, "Cap", caps, color.lightened(0.18))
	var wood: Color = geometry.colors.get("hull", Color.SADDLE_BROWN)
	_batch(root, "Rack", timber, wood)
	root.scale = Vector3.ONE * geometry.cell_size
	return root


static func _exposed(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	var map: CityMapDef = geometry.map
	var area: Rect2i = Rect2i(0, 0, map.width, map.height)
	if geometry.stands_on(cell):
		return true
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var near: Vector2i = cell + step
		if not area.has_point(near):
			continue
		if step.x != 0 and (geometry.stands_on(near) or geometry.category(near) == "paving"):
			return true
		if step.y != 0 and geometry.category(near) == "quay":
			return true
	return false


static func _rack(parts: Array[Transform3D], center: Vector3) -> void:
	for x: float in [-0.32, 0.32]:
		parts.append(_block(center + Vector3.RIGHT * x, Vector3(0.13, 0.56, 0.15)))
		parts.append(_block(center + Vector3.RIGHT * x, Vector3(0.16, 0.12, 0.72)))
	parts.append(_block(center + Vector3.UP * 0.56, Vector3(0.98, 0.13, 0.2)))


static func _block(base: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(size), base + Vector3.UP * size.y * 0.5)


static func _batch(root: Node3D, label: String, parts: Array[Transform3D], color: Color) -> void:
	if parts.is_empty():
		return
	var node: MultiMeshInstance3D = Hd2dPlaceholder.boxes(parts, color)
	node.name = label
	root.add_child(node)
