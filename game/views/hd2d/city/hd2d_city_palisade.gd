# docs/art/americas-structures.md ⑥：新大陆 B、C 类的尖桩木栅（分户规则 palisade 为真时）。院子朝镇外的边（往外到地图边
# 再没有户和院子）立木栅，代替矮围栏；这些边在院子格上，原版走不进去，木栅不挡路。木栅断开处两端各立一根门柱。
class_name Hd2dCityPalisade
extends RefCounted

## 桩径、桩身高、锥尖高、桩高起伏（按世界坐标循环，相邻段接得上）、桩离院子边线往里退的距离（米）。
const PILE: float = 0.2
const BODY: float = 2.2
const TIP: float = 0.3
const RISE: Array[float] = [0.0, 0.12, -0.08, 0.15, 0.03, -0.12, 0.09, -0.04, 0.14, -0.10]
const INSET: float = 0.1
## 内侧绑扎横杆的高度与截面（米）、门柱高度。
const RAIL_HEIGHT: float = 1.6
const RAIL: float = 0.1
const POST_HEIGHT: float = 2.8
const STEPS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
## 连起来不足这么多条格边的短段不立木栅，留矮围栏（孤零零一小截不像围墙）。
const MIN_RUN: int = 4
## 桩身贴图偏灰，压成深褐；横杆用院子围栏的深褐纯色（浅色木板贴图像现代白栅栏）。
const LOG_TINT: Color = Color(1.0, 0.82, 0.62)
const RAIL_COLOR: Color = Color("5e4330")


## 院子朝镇外的边：键为 [格, 方向]。没开 palisade 时为空。
static func edges(geometry: Hd2dCityGeometry) -> Dictionary:
	var found: Dictionary = {}
	var houses: Hd2dCityHouses = geometry.houses
	if not Hd2dSceneDesc.flag(houses.spec, "palisade", false):
		return found
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	for key: Variant in houses.yards.keys():
		var cell: Vector2i = key
		if Hd2dCityHouseModels.before_narrowed(geometry, cell):
			continue
		for step: Vector2i in STEPS:
			var next: Vector2i = cell + step
			var open: bool = true
			while open and bounds.has_point(next):
				open = not houses.covers(next)
				next += step
			if open:
				found[[cell, step]] = true
	return _long_runs(found)


## 按共用端点连通，去掉不足 MIN_RUN 条边的短段。
static func _long_runs(found: Dictionary) -> Dictionary:
	var at_corner: Dictionary = {}
	for key: Variant in found.keys():
		for corner: Vector2i in _corners(key):
			var listed: Array = at_corner.get(corner, [])
			listed.append(key)
			at_corner[corner] = listed
	var kept: Dictionary = {}
	var seen: Dictionary = {}
	for start: Variant in found.keys():
		if seen.has(start):
			continue
		seen[start] = true
		var run: Array = [start]
		var index: int = 0
		while index < run.size():
			for corner: Vector2i in _corners(run[index]):
				var listed: Array = at_corner[corner]
				for other: Variant in listed:
					if not seen.has(other):
						seen[other] = true
						run.append(other)
			index += 1
		if run.size() >= MIN_RUN:
			for key: Variant in run:
				kept[key] = true
	return kept


## 一条格边的两个端点（格角坐标）。
static func _corners(key: Variant) -> Array[Vector2i]:
	var edge: Array = key
	var cell: Vector2i = edge[0]
	var step: Vector2i = edge[1]
	var low: Vector2i = cell + Vector2i(maxi(step.x, 0), maxi(step.y, 0))
	var run: Vector2i = Vector2i(absi(step.y), absi(step.x))
	return [low, low + run]


## 木栅节点；没有朝外的边时为空节点。
static func build(geometry: Hd2dCityGeometry) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Palisade"
	var outer: Dictionary = edges(geometry)
	if outer.is_empty():
		return root
	var logs: Hd2dMeshBatch = Hd2dMeshBatch.new()
	var rails: Hd2dMeshBatch = Hd2dMeshBatch.new()
	var ends: Dictionary = {}
	for key: Variant in outer.keys():
		var edge: Array = key
		var cell: Vector2i = edge[0]
		var step: Vector2i = edge[1]
		_edge(geometry, cell, step, logs, rails, ends)
	for end: Variant in ends.keys():
		var count: int = ends[end]
		if count == 1:
			var at: Vector2 = end
			logs.append(_log(POST_HEIGHT, 0.14, 0.14), _stand(at, POST_HEIGHT))
	var bark: Texture2D = geometry.art_texture("mat", "palisade")
	_add(root, "PalisadeLogs", logs, Hd2dCityEspadana.material(geometry, LOG_TINT, bark))
	_add(root, "PalisadeRails", rails, Hd2dCityEspadana.material(geometry, RAIL_COLOR, null))
	return root


## 一条格边：每格边 5 根桩、内侧一段横杆，两端记进 ends 数连接数。
static func _edge(
	geometry: Hd2dCityGeometry,
	cell: Vector2i,
	step: Vector2i,
	logs: Hd2dMeshBatch,
	rails: Hd2dMeshBatch,
	ends: Dictionary
) -> void:
	var size: float = geometry.cell_size
	var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * size
	var out: Vector2 = Vector2(step) * (size * 0.5 - INSET)
	var along: Vector2 = Vector2(-step.y, step.x).abs() * size * 0.5
	var start: Vector2 = center + out - along
	var finish: Vector2 = center + out + along
	var count: int = roundi(size / PILE)
	for index: int in count:
		var at: Vector2 = start.lerp(finish, (index + 0.5) / count)
		var slot: int = roundi((at.x + at.y) / PILE)
		var tall: float = BODY + RISE[posmod(slot, RISE.size())]
		logs.append(_log(tall, PILE * 0.5, PILE * 0.5), _stand(at, tall))
		var tip: CylinderMesh = _log(TIP, 0.0, PILE * 0.5)
		logs.append(tip, Transform3D(Basis(), Vector3(at.x, tall + TIP * 0.5, at.y)))
	var inner: Vector2 = (start + finish) * 0.5 - Vector2(step) * (PILE * 0.5 + RAIL * 0.5)
	var rail: BoxMesh = BoxMesh.new()
	var length: float = start.distance_to(finish)
	rail.size = Vector3(length, RAIL, RAIL) if step.y != 0 else Vector3(RAIL, RAIL, length)
	rails.append(rail, Transform3D(Basis(), Vector3(inner.x, RAIL_HEIGHT, inner.y)))
	for end: Vector2 in [start.snapped(Vector2.ONE * 0.01), finish.snapped(Vector2.ONE * 0.01)]:
		var seen: int = ends.get(end, 0)
		ends[end] = seen + 1


static func _log(tall: float, upper: float, lower: float) -> CylinderMesh:
	var pole: CylinderMesh = CylinderMesh.new()
	pole.top_radius = upper
	pole.bottom_radius = lower
	pole.height = tall
	pole.radial_segments = 6
	pole.rings = 1
	return pole


static func _stand(at: Vector2, tall: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(at.x, tall * 0.5, at.y))


static func _add(root: Node3D, name: String, batch: Hd2dMeshBatch, surface: ShaderMaterial) -> void:
	if batch.is_empty():
		return
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = name
	node.mesh = batch.commit()
	node.material_override = surface
	root.add_child(node)
