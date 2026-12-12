# hd2d-city.md 9.20：门楼上的马蹄拱门洞（Hd2dCityGatePorch 调用，网格写进 Hd2dCityHouseMesh 的同一组缓冲）。
# 用户 2026-10-27（主导转）：门扇是矩形贴图放进拱里、门洞里露白；拱像硬贴上去的；门的轮廓要和拱洞一致。
# 门洞轮廓（拱腹）按门贴图里画的木门边逐行描出：outline 为左半拱弧从拱顶到拱脚的像素点，右半按 center.x
# 镜像，拱脚以下门边竖直到地面。同一条轮廓做三样东西：
# - 门扇：门楼正面往里 door_back 米处的一块平面，按轮廓裁，贴图按同一像素坐标取，木纹雕花不拉伸；
# - 洞壁与拱腹：沿轮廓从门扇到拱石正面的一圈石面（门楼砌石，压暗 reveal_shade），洞底铺一道石门槛；
# - 门楼正面开同形的洞。
# 拱石（轮廓沿圆心 center 方向推到半径 extrados 的一圈）与拱脚下两侧小柱（columns）做成凸出门楼正面 relief 米的低模，正面与外沿
# 按门贴图取色、受光投影。
class_name Hd2dCityGateArch
extends RefCounted

## 拱弧折线段数。
const SEGMENTS: int = 24


## 门洞轮廓（世界 x、高度）：从左门边地面起，上到拱脚、沿拱弧到右拱脚、下到右门边地面。
static func outline(shape: Dictionary) -> PackedVector2Array:
	var result: PackedVector2Array = []
	for pixel: Vector2 in pixels(shape):
		result.append(world(shape, pixel))
	return result


## 轮廓的像素点：左门边贴图底，左半拱弧（outline 从拱顶到拱脚，倒序），右半拱弧按 center.x 镜像，右门边贴图底。
static func pixels(shape: Dictionary) -> PackedVector2Array:
	var center: Vector2 = shape["center"]
	var size: Vector2 = shape["size"]
	var half: PackedVector2Array = shape["outline"]
	var result: PackedVector2Array = [Vector2(half[half.size() - 1].x, size.y)]
	for index: int in range(half.size() - 1, -1, -1):
		result.append(half[index])
	for index: int in range(1, half.size()):
		result.append(Vector2(center.x * 2.0 - half[index].x, half[index].y))
	result.append(Vector2(center.x * 2.0 - half[half.size() - 1].x, size.y))
	return result


## 拱石外沿：拱弧上每个点沿圆心方向推到半径 extrados（两端门边点不算）。
static func outer_pixels(shape: Dictionary, inner: PackedVector2Array) -> PackedVector2Array:
	var center: Vector2 = shape["center"]
	var extrados: float = shape["extrados"]
	var result: PackedVector2Array = []
	for index: int in inner.size():
		result.append(center + (inner[index] - center).normalized() * extrados)
	return result


## 贴图像素 → 世界（x、高度）。
static func world(shape: Dictionary, pixel: Vector2) -> Vector2:
	var size: Vector2 = shape["size"]
	var meters: float = shape["meters"]
	var middle: float = shape["middle"]
	var center: Vector2 = shape["center"]
	return Vector2(middle + (pixel.x - center.x) * meters, (size.y - pixel.y) * meters)


## 搭门扇、洞壁拱腹、门槛、拱石与小柱。front 为门楼正面 z，stone 为门楼材质，shade 为门楼色。
static func build(
	mesh: Hd2dCityHouseMesh,
	shape: Dictionary,
	front: float,
	stone: String,
	shade: Color,
	tint: Color
) -> void:
	var spec: Dictionary = shape["spec"]
	var door_z: float = front - Hd2dSceneDesc.number(spec, "door_back", 0.8)
	var relief: float = Hd2dSceneDesc.number(spec, "relief", 0.03)
	var center: Vector2 = shape["center"]
	var face: float = front + relief
	var material: String = "relief:%s" % Hd2dCityHouseMesh.GATE
	var size: Vector2 = shape["size"]
	# 门扇：按轮廓裁的一整块，像素坐标即贴图 UV。
	var door: PackedVector2Array = pixels(shape)
	_polygon(mesh, material, shape, door, door_z, tint)
	# 洞壁与拱腹：沿轮廓一圈，法线朝洞里。
	var line: PackedVector2Array = outline(shape)
	var dark: Color = shade * Hd2dSceneDesc.number(spec, "reveal_shade", 0.78)
	dark.a = 1.0
	for index: int in line.size() - 1:
		var p: Vector2 = line[index]
		var q: Vector2 = line[index + 1]
		var along: Vector2 = q - p
		var inward: Vector3 = Vector3(along.y, -along.x, 0.0).normalized()
		mesh.quad(
			stone,
			[
				Vector3(p.x, p.y, door_z),
				Vector3(q.x, q.y, door_z),
				Vector3(q.x, q.y, face),
				Vector3(p.x, p.y, face)
			],
			inward,
			[dark]
		)
	var left: float = line[0].x
	var right: float = line[line.size() - 1].x
	mesh.box(stone, Vector3(left, 0.0, door_z), Vector3(right, 0.04, face), dark)
	# 拱石：拱腹到外沿一圈，正面凸出 relief，外沿有侧面。
	var inner: PackedVector2Array = pixels(shape)
	var outer: PackedVector2Array = outer_pixels(shape, inner)
	for index: int in range(1, inner.size() - 2):
		var quad: Array[Vector2] = [inner[index], outer[index], outer[index + 1], inner[index + 1]]
		_face(mesh, material, shape, quad, face, tint)
		var radial: Vector2 = (outer[index] + outer[index + 1]) * 0.5 - center
		_side(
			mesh,
			material,
			shape,
			[outer[index], outer[index + 1]],
			Vector2(front, face),
			Vector3(radial.x, -radial.y, 0.0).normalized(),
			tint
		)
	# 拱脚下两侧小柱：从拱脚到地面，正面与外侧面。
	var columns: Vector2 = shape["columns"]
	var spring: Vector2 = inner[1]
	for column: Rect2 in [
		Rect2(columns.x, spring.y, inner[0].x - columns.x, size.y - spring.y),
		Rect2(
			inner[inner.size() - 1].x,
			spring.y,
			columns.y - inner[inner.size() - 1].x,
			size.y - spring.y
		),
	]:
		var quad: Array[Vector2] = [
			Vector2(column.position.x, column.end.y),
			Vector2(column.end.x, column.end.y),
			column.end - Vector2(0, column.size.y),
			column.position
		]
		_face(mesh, material, shape, quad, face, tint)
		var west: bool = column.position.x < size.x * 0.5
		var outside: float = column.position.x if west else column.end.x
		_side(
			mesh,
			material,
			shape,
			[Vector2(outside, column.end.y), Vector2(outside, column.position.y)],
			Vector2(front, face),
			Vector3.LEFT if west else Vector3.RIGHT,
			tint
		)


## 门楼正面开洞：门楼正面（left–right、0–top）扣掉门洞轮廓，拆成左右两块简单多边形三角化。
static func front_wall(
	mesh: Hd2dCityHouseMesh,
	shape: Dictionary,
	stone: String,
	span: Vector3,
	front: float,
	shade: Color
) -> void:
	var line: PackedVector2Array = outline(shape)
	var middle: float = shape["middle"]
	var apex: int = line.size() / 2
	var halves: Array[PackedVector2Array] = [
		PackedVector2Array(
			[Vector2(middle, span.z), Vector2(span.x, span.z), Vector2(span.x, 0.0)]
		),
		PackedVector2Array(
			[Vector2(middle, span.z), Vector2(span.y, span.z), Vector2(span.y, 0.0)]
		),
	]
	for index: int in range(0, apex + 1):
		halves[0].append(line[index])
	for index: int in range(line.size() - 1, apex - 1, -1):
		halves[1].append(line[index])
	for polygon: PackedVector2Array in halves:
		polygon[polygon.size() - 1].x = middle
		var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
		for index: int in range(0, triangles.size(), 3):
			var corners: PackedVector3Array = []
			for corner: int in 3:
				var point: Vector2 = polygon[triangles[index + corner]]
				corners.append(Vector3(point.x, point.y, front))
			mesh.quad(stone, corners, Vector3.BACK, [shade])


## 像素多边形（三角化）贴在 z 处，朝南。
static func _polygon(
	mesh: Hd2dCityHouseMesh,
	material: String,
	shape: Dictionary,
	pixel_points: PackedVector2Array,
	z: float,
	tint: Color
) -> void:
	var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(pixel_points)
	var size: Vector2 = shape["size"]
	for index: int in range(0, triangles.size(), 3):
		var corners: PackedVector3Array = []
		var coords: PackedVector2Array = []
		for corner: int in 3:
			var pixel: Vector2 = pixel_points[triangles[index + corner]]
			var point: Vector2 = world(shape, pixel)
			corners.append(Vector3(point.x, point.y, z))
			coords.append(pixel / size)
		mesh.quad(material, corners, Vector3.BACK, [tint], coords)


## 像素四边形贴在 z 处，朝南。
static func _face(
	mesh: Hd2dCityHouseMesh,
	material: String,
	shape: Dictionary,
	quad: Array[Vector2],
	z: float,
	tint: Color
) -> void:
	var size: Vector2 = shape["size"]
	var corners: PackedVector3Array = []
	var coords: PackedVector2Array = []
	for pixel: Vector2 in quad:
		var point: Vector2 = world(shape, pixel)
		corners.append(Vector3(point.x, point.y, z))
		coords.append(pixel / size)
	mesh.quad(material, corners, Vector3.BACK, [tint], coords)


## 凸出件的一条外沿侧面（像素 p→q，从门楼正面 back 到凸出面 face，法线 outward），取该处贴图颜色。
static func _side(
	mesh: Hd2dCityHouseMesh,
	material: String,
	shape: Dictionary,
	edge: Array[Vector2],
	depth: Vector2,
	outward: Vector3,
	tint: Color
) -> void:
	var size: Vector2 = shape["size"]
	var a: Vector2 = world(shape, edge[0])
	var b: Vector2 = world(shape, edge[1])
	mesh.quad(
		material,
		[
			Vector3(a.x, a.y, depth.x),
			Vector3(b.x, b.y, depth.x),
			Vector3(b.x, b.y, depth.y),
			Vector3(a.x, a.y, depth.y)
		],
		outward,
		[tint],
		[edge[0] / size, edge[1] / size, edge[1] / size, edge[0] / size]
	)
