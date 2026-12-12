# RC-457 护城河与石桥（主导 2026-12-05 第四版设计依据，用户批准加护城河；参照 Bodiam、穆登城堡航拍）：
# 原版大道两侧那两段 9 格厚、朝大道一端半圆的“前庭墙”改成护城河。占格与碰撞照原版不变；占格里落在河面轮廓
# （矩形段＋朝大道的半圆端头）内的格算水格。河面是静水（主导 r11 意见：外海的宝蓝带闪点像海不像河）：
# 偏暗的灰绿／墨绿、无浪无闪点、岸边一圈略深，单独一张网格，不并进港内海水。河岸一圈低矮石砌驳岸。
# 大道在两段水面之间是石堤道，两侧矮护栏，桥头四根柱子各插一面小旗。（护堤试过三轮都像石台或地垫，主导 r14 定去掉。）
class_name Hd2dCityCastleMoat
extends RefCounted

## 驳岸：高、宽（米），离河面轮廓往里缩 INSET 米。
const KERB: Vector2 = Vector2(0.35, 0.5)
const INSET: float = 0.25
## 桥护栏：高、厚（米）；桥头柱：边长、高（米）；柱顶旗杆高、旗面（米）。
const RAIL: Vector2 = Vector2(1.0, 0.4)
const PIER: Vector2 = Vector2(0.8, 2.0)
const PIER_POLE: float = 1.5
const PIER_FLAG: Vector2 = Vector2(0.8, 0.55)
const ARC_SEGMENTS: int = 16
## 静水：水面离地高（米）、网格步长（米）、岸边加深带宽（米）；缺省颜色（河心、岸边）。
const WATER_LIFT: float = 0.06
const WATER_STEP: float = 0.25
const WATER_BAND: float = 1.6
## 北岸倒影暗带宽（米）。
const REFLECT_BAND: float = 3.5
const WATER_BODY: Color = Color("3f5349")
const WATER_EDGE: Color = Color("26332d")
const STILL_WATER: String = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 body : source_color;
uniform vec4 edge : source_color;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 water = mix(edge.rgb, body.rgb, smoothstep(0.0, 1.0, COLOR.r));
	// 北岸（墙那一侧）的倒影暗带：离北岸越近越暗一些。
	water *= mix(0.82, 1.0, smoothstep(0.0, 1.0, COLOR.g));
	// 极淡的大尺度明暗（±4%），让整片水不死平；不出浪花与闪点。
	float drift = sin(world.x * 0.31 + world.z * 0.17) + sin(world.z * 0.41 - world.x * 0.13);
	water *= 1.0 + drift * 0.02;
	ALBEDO = water;
	ROUGHNESS = 0.2;
	SPECULAR = 0.4;
}
"""


## 城堡段的护城河（moat 列）：[{rect, round}]。
static func moats(castle: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for item: Variant in Hd2dCityCastle._list(castle, "moat"):
		if item is Dictionary:
			found.append(item)
	return found


## 水格：格心落在某段河面轮廓（缩进 INSET 后）里的格（裁段里按原点平移、只留段内的格）。
static func cells(geometry: Hd2dCityGeometry, spec: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	var castle: Dictionary = Hd2dCityCastle.rules(spec)
	var origin: Vector2i = Hd2dCityCastle._origin(geometry)
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	for moat: Dictionary in moats(castle):
		var rect: Rect2i = Hd2dCityCastle._rect(moat, "rect")
		for z: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				var cell: Vector2i = Vector2i(x, z) - origin
				var center: Vector2 = Vector2(x + 0.5, z + 0.5) * geometry.cell_size
				if bounds.has_point(cell) and contains(moat, center, geometry.cell_size, INSET):
					found[cell] = true
	return found


## 点（米）是否在一段河面轮廓里（往里缩 inset 米）。
static func contains(moat: Dictionary, point: Vector2, size: float, inset: float) -> bool:
	var shape: Dictionary = outline(moat, size)
	var body: Rect2 = shape["body"]
	var center: Vector2 = shape["center"]
	var radius: float = shape["radius"]
	var east: bool = shape["east"]
	# 矩形段只在上下沿与远端缩进，接半圆的那一侧不缩（否则两段之间漏出一条地面缝，r12 实拍）；方角（round 写
	# none，里斯本河岸码头）四边都缩。
	var near: float = -inset if shape["square"] else 0.0
	var inner: Rect2 = body.grow_individual(
		-inset if east else near, -inset, near if east else -inset, -inset
	)
	if inner.has_point(point):
		return true
	var beyond: bool = point.x >= center.x if east else point.x <= center.x
	return beyond and point.distance_to(center) <= radius - inset


## 轮廓：矩形段 body、半圆圆心 center、半径 radius（取进深一半）、半圆朝东否 east；round 写 none 时是方角
## （square，整段矩形、半径 0，里斯本河岸码头）。
static func outline(moat: Dictionary, size: float) -> Dictionary:
	var area: Rect2 = Hd2dCityCastle._meters(Hd2dCityCastle._rect(moat, "rect"), size)
	var ends: String = Hd2dSceneDesc.text(moat, "round", "east")
	if ends == "none":
		return {
			"body": area,
			"center": Vector2(area.end.x, area.get_center().y),
			"radius": 0.0,
			"east": true,
			"square": true
		}
	var radius: float = area.size.y * 0.5
	var east: bool = ends == "east"
	var center_x: float = area.end.x - radius if east else area.position.x + radius
	var body: Rect2 = Rect2(area.position, Vector2(center_x - area.position.x, area.size.y))
	if not east:
		body = Rect2(
			Vector2(center_x, area.position.y), Vector2(area.end.x - center_x, area.size.y)
		)
	return {
		"body": body,
		"center": Vector2(center_x, area.get_center().y),
		"radius": radius,
		"east": east,
		"square": false
	}


## 驳岸（垛口石材，cap 批次）：矩形段三条边加半圆弧，沿轮廓往里缩 INSET。
static func build(kit: Dictionary, castle: Dictionary, size: float) -> void:
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	for moat: Dictionary in moats(castle):
		var shape: Dictionary = outline(moat, size)
		var body: Rect2 = shape["body"]
		var center: Vector2 = shape["center"]
		var radius: float = shape["radius"] - INSET
		var east: bool = shape["east"]
		var inner: Rect2 = body.grow(-INSET)
		if shape["square"]:
			for z: float in [inner.position.y, inner.end.y]:
				_kerb(cap, Vector2(inner.position.x, z), Vector2(inner.end.x, z))
			for x: float in [inner.position.x, inner.end.x]:
				_kerb(cap, Vector2(x, inner.position.y), Vector2(x, inner.end.y))
			continue
		var far: float = inner.position.x if east else inner.end.x
		var near: float = center.x
		for z: float in [inner.position.y, inner.end.y]:
			_kerb(cap, Vector2(far, z), Vector2(near, z))
		_kerb(cap, Vector2(far, inner.position.y), Vector2(far, inner.end.y))
		var start: float = -PI * 0.5 if east else PI * 0.5
		for index: int in ARC_SEGMENTS:
			var a0: float = start + PI * index / ARC_SEGMENTS
			var a1: float = start + PI * (index + 1) / ARC_SEGMENTS
			var p0: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
			var p1: Vector2 = center + Vector2(cos(a1), sin(a1)) * radius
			var grow: Vector2 = (p1 - p0).normalized() * KERB.y * 0.3
			_kerb(cap, p0 - grow, p1 + grow)
	for item: Variant in Hd2dCityCastle._list(castle, "bridges"):
		var bridge: Dictionary = item if item is Dictionary else {}
		_bridge(kit, bridge, size)


## 石堤道两侧护栏与桥头柱：rails 给两侧护栏的 x（米，原版格），span 给 [起 z, 止 z]。
static func _bridge(kit: Dictionary, bridge: Dictionary, size: float) -> void:
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	var span: Array = Hd2dCityCastle._list(bridge, "span")
	if span.size() < 2:
		return
	var from: float = Hd2dCityCastle._real(span[0]) * size
	var to: float = Hd2dCityCastle._real(span[1]) * size
	for item: Variant in Hd2dCityCastle._list(bridge, "rails"):
		var x: float = Hd2dCityCastle._real(item) * size
		Hd2dCityCastle._box(
			cap, Vector3(x, RAIL.x * 0.5, (from + to) * 0.5), Vector3(RAIL.y, RAIL.x, to - from)
		)
		for z: float in [from + PIER.x * 0.5, to - PIER.x * 0.5]:
			Hd2dCityCastle._box(cap, Vector3(x, PIER.y * 0.5, z), Vector3(PIER.x, PIER.y, PIER.x))
			Hd2dCityCastle._flag(kit, Vector3(x, PIER.y, z), PIER_POLE, PIER_FLAG)


static func _kerb(batch: Hd2dMeshBatch, a: Vector2, b: Vector2) -> void:
	var length: float = a.distance_to(b)
	if length <= 0.01:
		return
	var along: Vector2 = (b - a) / length
	var middle: Vector2 = (a + b) * 0.5
	var stone: BoxMesh = BoxMesh.new()
	stone.size = Vector3(length, KERB.x, KERB.y)
	var place: Vector3 = Vector3(middle.x, KERB.x * 0.5, middle.y)
	batch.append(stone, Transform3D(Basis(Vector3.UP, -atan2(along.y, along.x)), place))


## 护城河静水节点（原版格坐标；外面统一按裁段原点平移）。
static func nodes(geometry: Hd2dCityGeometry, castle: Dictionary) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	var size: float = geometry.cell_size
	var water: MeshInstance3D = _water(castle, size)
	if water != null:
		found.append(water)
	return found


## 静水网格：每段轮廓里按 WATER_STEP 铺小格，顶点色 r 是离岸距离（0 岸边、1 过了加深带）。
static func _water(castle: Dictionary, size: float) -> MeshInstance3D:
	var colors: Array = Hd2dCityCastle._list(castle, "moat_water")
	var body: Color = WATER_BODY
	var edge: Color = WATER_EDGE
	if colors.size() >= 2:
		body = Color(str(colors[0]))
		edge = Color(str(colors[1]))
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any: bool = false
	for moat: Dictionary in moats(castle):
		var shape: Dictionary = outline(moat, size)
		var area: Rect2 = Hd2dCityCastle._meters(Hd2dCityCastle._rect(moat, "rect"), size)
		var columns: int = ceili(area.size.x / WATER_STEP)
		var rows: int = ceili(area.size.y / WATER_STEP)
		for row: int in rows:
			for column: int in columns:
				var corner: Vector2 = area.position + Vector2(column, row) * WATER_STEP
				var middle: Vector2 = corner + Vector2.ONE * WATER_STEP * 0.5
				if not contains(moat, middle, size, INSET):
					continue
				any = true
				var quad: Array[Vector2] = [
					corner,
					corner + Vector2(WATER_STEP, 0.0),
					corner + Vector2(WATER_STEP, WATER_STEP),
					corner + Vector2(0.0, WATER_STEP)
				]
				for index: int in [0, 1, 2, 0, 2, 3]:
					var point: Vector2 = quad[index]
					var shore: float = clampf(_shore(shape, point) / WATER_BAND, 0.0, 1.0)
					var north: Rect2 = shape["body"]
					var reflect: float = clampf(
						(point.y - north.position.y) / REFLECT_BAND, 0.0, 1.0
					)
					tool.set_color(Color(shore, reflect, 0.0))
					tool.set_normal(Vector3.UP)
					tool.add_vertex(Vector3(point.x, WATER_LIFT, point.y))
	if not any:
		return null
	var shader: Shader = Shader.new()
	shader.code = STILL_WATER
	var surface: ShaderMaterial = ShaderMaterial.new()
	surface.shader = shader
	surface.set_shader_parameter(&"body", body)
	surface.set_shader_parameter(&"edge", edge)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Castle_moat"
	node.mesh = tool.commit()
	node.material_override = surface
	node.set_meta(&"chunk", "castle")
	return node


## 点离河岸（轮廓）的距离（米）：矩形段看上下沿与远端，半圆端头看圆周。
static func _shore(shape: Dictionary, point: Vector2) -> float:
	var body: Rect2 = shape["body"]
	var center: Vector2 = shape["center"]
	var radius: float = shape["radius"]
	var east: bool = shape["east"]
	var far: float = point.x - body.position.x if east else body.end.x - point.x
	var lines: float = minf(point.y - body.position.y, body.end.y - point.y)
	if shape["square"]:
		var sides: float = minf(point.x - body.position.x, body.end.x - point.x)
		return maxf(minf(sides, lines) - INSET, 0.0)
	var beyond: bool = point.x >= center.x if east else point.x <= center.x
	if beyond:
		return maxf(radius - point.distance_to(center) - INSET, 0.0)
	return maxf(minf(far, lines) - INSET, 0.0)
