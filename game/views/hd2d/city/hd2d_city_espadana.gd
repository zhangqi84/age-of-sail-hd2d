# docs/art/americas-structures.md ⑦：钟墙 espadaña。教堂规则 espadana 给钟数（1 或 2）时，教堂不立方钟楼，
# 正立面顶上立一堵钟墙：墙板开贯通的半圆拱钟洞，洞里挂钟，中间起三角山花，山花尖上立铁十字。
class_name Hd2dCityEspadana
extends RefCounted

## 墙板宽（双钟、单钟）、高、厚，插进正立面的深度（米）。
const WIDE: float = 4.0
const NARROW: float = 2.4
const TALL: float = 3.0
const THICK: float = 0.6
const SINK: float = 0.5
## 钟洞：中心离墙中线的距离、宽、洞底高、直边高（上接半圆拱）；拱按 ARCH_STEP 切成竖条。
const HOLE_OFFSET: float = 0.9
const HOLE_WIDTH: float = 0.8
const SILL: float = 1.1
const JAMB: float = 0.8
const ARCH_STEP: float = 0.05
## 山花宽、高，铁十字高；钟口径、钟高。
const GABLE: Vector2 = Vector2(1.2, 0.8)
const CROSS: float = 0.6
const BELL: Vector2 = Vector2(0.55, 0.6)


static func bells(houses: Hd2dCityHouses) -> int:
	return int(
		Hd2dSceneDesc.number(Hd2dSceneDesc.section(houses._landmark_rules, "church"), "espadana", 0)
	)


## 分户之后、搭网格之前调用：有钟墙的教堂去掉方钟楼和山墙十字（十字立在钟墙上）。
static func strip_towers(houses: Hd2dCityHouses) -> void:
	if bells(houses) <= 0:
		return
	for house: Hd2dCityHouses.House in houses.houses:
		if house.kind == &"church":
			house.tower = Vector2(NAN, NAN)
			house.cross = false


## 各教堂的钟墙；没有时为空节点。
static func build(geometry: Hd2dCityGeometry) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Espadanas"
	var count: int = bells(geometry.houses)
	if count <= 0:
		return root
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind == &"church":
			_wall(geometry, root, house, count)
	return root


static func _wall(
	geometry: Hd2dCityGeometry, root: Node3D, house: Hd2dCityHouses.House, count: int
) -> void:
	var width: float = house.wx1 - house.wx0
	var pair: bool = count >= 2 and width >= WIDE
	var half: float = (WIDE if pair else NARROW) * 0.5
	var centers: Array[float] = [0.0]
	if pair:
		centers = [-HOLE_OFFSET, HOLE_OFFSET]
	var origin: Vector3 = Vector3(
		(house.wx0 + house.wx1) * 0.5, house.eave, house.wz1 - THICK * 0.5
	)
	var stone: Hd2dMeshBatch = Hd2dMeshBatch.new()
	var bronze: Hd2dMeshBatch = Hd2dMeshBatch.new()
	var cursor: float = -half
	for center: float in centers:
		_block(stone, origin, Vector2(cursor, center - HOLE_WIDTH * 0.5), Vector2(-SINK, TALL))
		_hole(stone, origin, center)
		_bell(bronze, origin, center)
		cursor = center + HOLE_WIDTH * 0.5
	_block(stone, origin, Vector2(cursor, half), Vector2(-SINK, TALL))
	var gable: PrismMesh = PrismMesh.new()
	gable.size = Vector3(GABLE.x, GABLE.y, THICK)
	stone.append(gable, Transform3D(Basis(), origin + Vector3(0, TALL + GABLE.y * 0.5, 0)))
	var peak: Vector3 = origin + Vector3(0, TALL + GABLE.y, 0)
	_box(bronze, peak + Vector3(0, CROSS * 0.5, 0), Vector3(0.06, CROSS, 0.06))
	_box(bronze, peak + Vector3(0, CROSS * 0.68, 0), Vector3(0.32, 0.06, 0.06))
	var tint: Color = house.wall_tint
	tint.a = 1.0
	_add(
		root,
		"EspadanaWall",
		stone,
		material(geometry, tint, geometry.art_texture("mat", house.wall_key))
	)
	_add(
		root,
		"EspadanaBronze",
		bronze,
		material(geometry, Color.WHITE, geometry.art_texture("mat", "bell_bronze"))
	)


## 一个钟洞：洞下的墙和洞上的拱肩，按竖条切出半圆拱。
static func _hole(batch: Hd2dMeshBatch, origin: Vector3, center: float) -> void:
	var radius: float = HOLE_WIDTH * 0.5
	var u: float = -radius
	while u < radius - 0.001:
		var middle: float = u + ARCH_STEP * 0.5
		var crown: float = SILL + JAMB + sqrt(maxf(0.0, radius * radius - middle * middle))
		var strip: Vector2 = Vector2(center + u, center + u + ARCH_STEP)
		_block(batch, origin, strip, Vector2(-SINK, SILL))
		_block(batch, origin, strip, Vector2(crown, TALL))
		u += ARCH_STEP


## 洞里的钟：钟顶在拱顶下，一根横梁吊着。
static func _bell(batch: Hd2dMeshBatch, origin: Vector3, center: float) -> void:
	var yoke: float = SILL + JAMB + HOLE_WIDTH * 0.5 - 0.12
	_box(batch, origin + Vector3(center, yoke, 0), Vector3(HOLE_WIDTH, 0.06, 0.08))
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = BELL.x * 0.2
	cone.bottom_radius = BELL.x * 0.5
	cone.height = BELL.y
	cone.radial_segments = 10
	cone.rings = 1
	batch.append(cone, Transform3D(Basis(), origin + Vector3(center, yoke - BELL.y * 0.5, 0)))


## 墙板的一块：横向 span、纵向 rise（离檐口的高度）。
static func _block(batch: Hd2dMeshBatch, origin: Vector3, span: Vector2, rise: Vector2) -> void:
	var size: Vector3 = Vector3(span.y - span.x, rise.y - rise.x, THICK)
	_box(batch, origin + Vector3((span.x + span.y) * 0.5, (rise.x + rise.y) * 0.5, 0), size)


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


## 世界坐标平铺材质，随主角半透明（同烟囱，细高构件挡人时圆心处全淡）。
static func material(geometry: Hd2dCityGeometry, tint: Color, texture: Texture2D) -> ShaderMaterial:
	var surface: ShaderMaterial = ShaderMaterial.new()
	surface.shader = Hd2dCityGeometry.FADE_SHADER
	surface.set_shader_parameter(&"albedo", tint)
	surface.set_shader_parameter(&"use_texture", texture != null)
	if texture != null:
		surface.set_shader_parameter(&"albedo_texture", texture)
		surface.set_shader_parameter(
			&"tile_meters", Hd2dCityGeometry.TILE_METERS * geometry.cell_size
		)
	surface.set_shader_parameter(&"fade_max", 1.0)
	geometry.fade_materials.append(surface)
	return surface
