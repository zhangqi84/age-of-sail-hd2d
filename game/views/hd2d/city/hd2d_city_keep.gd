# docs/art/americas-structures.md ⑧：方塔堡（分户规则 keep 为真时，新大陆 A、B 类）。新大陆各港没有官署，用户 2026-11-04 选
# 每港一座，立在该港最大的院子方块上（院子走不进去，不改碰撞），放脚边长取方块边长（MIN_SIDE–MAX_SIDE 米，
# 放不下不立），其余尺寸按规格的 6.4 米放脚等比缩放。
class_name Hd2dCityKeep
extends RefCounted

const MIN_SIDE: int = 4
const MAX_SIDE: int = 6
## 规格尺寸（米，放脚 6.4 时）：放脚、塔身边长与高、放脚高；托檐外挑与厚；女墙高与厚；雉堞宽、高、间距。
const FOOT: float = 6.4
const BODY: float = 6.0
const TALL: float = 10.0
const FOOT_TALL: float = 1.5
const CORBEL: Vector2 = Vector2(0.3, 0.4)
const PARAPET: Vector2 = Vector2(0.5, 0.4)
const MERLON: Vector3 = Vector3(0.8, 0.9, 0.6)
## 射孔宽、高，两层高度，离中线距离；门宽、高。
const SLIT: Vector2 = Vector2(0.2, 0.8)
const SLIT_ROWS: Array[float] = [4.5, 7.5]
const SLIT_OFFSET: float = 1.4
const DOOR: Vector2 = Vector2(1.2, 2.4)
const SLIT_COLOR: Color = Color(0.1, 0.09, 0.08)


## 方塔堡占的格：院子里最大的正方形（同大取先扫到的），边长封顶 MAX_SIDE；不够 MIN_SIDE 或没开 keep 时为空。
static func rect(geometry: Hd2dCityGeometry) -> Rect2i:
	var houses: Hd2dCityHouses = geometry.houses
	if not Hd2dSceneDesc.flag(houses.spec, "keep", false):
		return Rect2i()
	var side: Dictionary = {}
	var best: int = 0
	var corner: Vector2i = Vector2i.ZERO
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			var cell: Vector2i = Vector2i(x, y)
			if not houses.yards.has(cell):
				continue
			var left: int = side.get(cell + Vector2i.LEFT, 0)
			var up: int = side.get(cell + Vector2i.UP, 0)
			var both: int = side.get(cell + Vector2i(-1, -1), 0)
			var size: int = mini(mini(left, up), both) + 1
			side[cell] = size
			if size > best and best < MAX_SIDE:
				best = size
				corner = cell
	if best < MIN_SIDE:
		return Rect2i()
	return Rect2i(corner - Vector2i.ONE * (best - 1), Vector2i.ONE * best)


## 方塔堡节点；不立时为空节点。
static func build(geometry: Hd2dCityGeometry) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Keep"
	var cells: Rect2i = rect(geometry)
	if not cells.has_area():
		return root
	var size: float = geometry.cell_size
	var k: float = cells.size.x * size / FOOT
	# keep_rise 压低塔身：B 类村镇的塔不比教堂高太多（用户 2026-11-04）。
	var rise: float = k * Hd2dSceneDesc.number(geometry.houses.spec, "keep_rise", 1.0)
	var middle: Vector2 = (Vector2(cells.position) + Vector2(cells.size) * 0.5) * size
	var base: Vector3 = Vector3(middle.x, 0.0, middle.y)
	var stone: Hd2dMeshBatch = Hd2dMeshBatch.new()
	var dark: Hd2dMeshBatch = Hd2dMeshBatch.new()
	var door: Hd2dMeshBatch = Hd2dMeshBatch.new()
	_tower(stone, base, k, rise)
	_battlements(stone, base, k, rise)
	_openings(dark, door, base, k, rise)
	var coral: Texture2D = geometry.art_texture("mat", "wall_coral")
	var wood: Texture2D = geometry.art_texture("mat", "stilt")
	var rule: Dictionary = Hd2dSceneDesc.section(geometry.houses._landmark_rules, "church")
	var tint: Color = Hd2dSceneDesc.color(rule, "wall_tint", Color.WHITE)
	_add(root, "KeepStone", stone, Hd2dCityEspadana.material(geometry, tint, coral))
	_add(root, "KeepSlits", dark, Hd2dCityEspadana.material(geometry, SLIT_COLOR, null))
	_add(root, "KeepDoor", door, Hd2dCityEspadana.material(geometry, Color.WHITE, wood))
	return root


## 塔身、斜坡放脚（四棱台）与托檐带。
static func _tower(batch: Hd2dMeshBatch, base: Vector3, k: float, rise: float) -> void:
	var tall: float = TALL * rise
	_box(batch, base + Vector3(0, tall * 0.5, 0), Vector3(BODY * k, tall, BODY * k))
	var foot: CylinderMesh = CylinderMesh.new()
	foot.bottom_radius = FOOT * k * 0.5 * sqrt(2.0)
	foot.top_radius = BODY * k * 0.5 * sqrt(2.0)
	foot.height = FOOT_TALL * k
	foot.radial_segments = 4
	foot.rings = 1
	var turn: Basis = Basis(Vector3.UP, PI / 4.0)
	batch.append(foot, Transform3D(turn, base + Vector3(0, FOOT_TALL * k * 0.5, 0)))
	var band: float = BODY + CORBEL.x * 2.0
	var at: float = tall + CORBEL.y * 0.5 * k
	_box(batch, base + Vector3(0, at, 0), Vector3(band, CORBEL.y, band) * k)


## 四边女墙与雉堞：每面 5 个，转角都是雉堞。
static func _battlements(batch: Hd2dMeshBatch, base: Vector3, k: float, rise: float) -> void:
	var outer: float = (BODY * 0.5 + CORBEL.x - PARAPET.y * 0.5) * k
	var floor_y: float = TALL * rise + CORBEL.y * k
	var length: float = (BODY + CORBEL.x * 2.0) * k
	var pitch: float = (MERLON.x + MERLON.z) * k
	for side: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		var across: Vector3 = Vector3(side.z, 0.0, side.x).abs()
		var thick: Vector3 = side.abs() * PARAPET.y * k
		var wall: Vector3 = across * length + thick + Vector3.UP * PARAPET.x * k
		_box(batch, base + side * outer + Vector3.UP * (floor_y + PARAPET.x * k * 0.5), wall)
		for index: int in range(-2, 3):
			var at: Vector3 = base + side * outer + across * pitch * index
			at.y = floor_y + (PARAPET.x + MERLON.y * 0.5) * k
			_box(batch, at, across * MERLON.x * k + thick + Vector3.UP * MERLON.y * k)


## 四面两层射孔（只贴暗色），南面一扇木门。
static func _openings(
	dark: Hd2dMeshBatch, door: Hd2dMeshBatch, base: Vector3, k: float, rise: float
) -> void:
	var face: float = BODY * k * 0.5 + 0.01
	for side: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		var across: Vector3 = Vector3(side.z, 0.0, side.x).abs()
		for row: float in SLIT_ROWS:
			for offset: float in [-SLIT_OFFSET, SLIT_OFFSET]:
				var at: Vector3 = base + side * face + across * offset * k
				at.y = row * rise
				_box(dark, at, across * SLIT.x * k + side.abs() * 0.02 + Vector3.UP * SLIT.y * k)
	var deep: float = (FOOT - BODY) * k * 0.5 + 0.04
	var front: Vector3 = base + Vector3(0, DOOR.y * k * 0.5, BODY * k * 0.5 + deep * 0.5)
	_box(door, front, Vector3(DOOR.x * k, DOOR.y * k, deep))


static func _box(batch: Hd2dMeshBatch, at: Vector3, size: Vector3) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	batch.append(box, Transform3D(Basis(), at))


static func _add(root: Node3D, name: String, batch: Hd2dMeshBatch, surface: ShaderMaterial) -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = name
	node.mesh = batch.commit()
	node.material_override = surface
	root.add_child(node)
