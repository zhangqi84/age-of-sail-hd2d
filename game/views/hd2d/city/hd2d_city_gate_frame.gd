# hd2d-city.md 9.13.9、9.13.15：设施门石拱圈贴在门位凹口外的立面上（Hd2dCityHouseMesh 调用，网格写进同一组缓冲）。
class_name Hd2dCityGateFrame
extends RefCounted

## 拱门两肩（凹口方角与半圆拱之间）每边的折线段数。
const ARCH_SEGMENTS: int = 8


## 设施门的石拱圈（9.13.9）：门扇在凹口底面，拱圈的左右壁柱、拱心以上一段与两肩贴在凹口外的立面上（离墙 GAP）。
## 两肩是凹口方角与半圆拱（直径为门扇宽，顶在拱心）之间的石面，补上后凹口口沿成拱形，
## 俯视时透过拱口看到的门扇顶也是拱形（9.13.15）。bottom 为凹口口沿的底边中点（墙面上）。
## limit 为门框能占的墙面（x 为世界坐标、y 为高度，本户墙的左右边与檐口以内，主导转用户 2026-10-27：
## 门框不能伸出墙角）；超出的边饰按 UV 裁掉，门扇与拱圈不缩。
## tint 为门框贴花的顶点色（门楼石材按户墙同一系列着色）。
static func build(
	mesh: Hd2dCityHouseMesh,
	art: Dictionary,
	leaves: Rect2,
	bottom: Vector3,
	limit: Rect2,
	tint: Color = Color.WHITE
) -> void:
	var texture: Texture2D = art["texture"]
	var size: Vector2 = Vector2(texture.get_size())
	var meters: float = art["scale"] / Hd2dCityGeometry.PIXELS_PER_METER
	for part: Rect2 in [
		Rect2(0, 0, leaves.position.x, size.y),
		Rect2(leaves.end.x, 0, size.x - leaves.end.x, size.y),
		Rect2(leaves.position.x, 0, leaves.size.x, leaves.position.y),
	]:
		var x0: float = bottom.x + (part.position.x - size.x * 0.5) * meters
		var x1: float = bottom.x + (part.end.x - size.x * 0.5) * meters
		var y0: float = (size.y - part.end.y) * meters
		var y1: float = (size.y - part.position.y) * meters
		var uv: Rect2 = Rect2(part.position / size, part.size / size)
		var z: float = bottom.z + Hd2dCityHouseMesh.GAP
		panel(mesh, Rect2(x0, y0, x1 - x0, y1 - y0), uv, z, limit, Hd2dCityHouseMesh.GATE, tint)
	var radius: float = leaves.size.x * 0.5
	var middle: float = leaves.get_center().x
	for side: float in [-1.0, 1.0]:
		var corner: Vector2 = Vector2(middle + side * radius, leaves.position.y)
		var arc: Array[Vector2] = []
		for step: int in ARCH_SEGMENTS + 1:
			var angle: float = PI * 0.5 * step / ARCH_SEGMENTS
			arc.append(
				Vector2(
					middle + side * radius * cos(angle),
					leaves.position.y + radius - radius * sin(angle)
				)
			)
		for step: int in ARCH_SEGMENTS:
			var corners: PackedVector3Array = []
			var coords: PackedVector2Array = []
			for pixel: Vector2 in [corner, arc[step], arc[step + 1]]:
				corners.append(
					Vector3(
						bottom.x + (pixel.x - size.x * 0.5) * meters,
						(size.y - pixel.y) * meters,
						bottom.z + Hd2dCityHouseMesh.GAP
					)
				)
				coords.append(pixel / size)
			mesh.quad("decal:%s" % Hd2dCityHouseMesh.GATE, corners, Vector3.BACK, [tint], coords)


## 门贴花的一块朝南面板：area 为世界 x 与高度的范围，uv 为它在贴图里的范围（上为 v 小），裁到 limit 以内，
## UV 按裁掉的比例同步收。裁完没剩下时不画。
static func panel(
	mesh: Hd2dCityHouseMesh,
	area: Rect2,
	uv: Rect2,
	z: float,
	limit: Rect2,
	key: String = Hd2dCityHouseMesh.GATE,
	tint: Color = Color.WHITE
) -> void:
	var kept: Rect2 = area.intersection(limit)
	if kept.size.x <= Hd2dCityHouseMesh.EPSILON or kept.size.y <= Hd2dCityHouseMesh.EPSILON:
		return
	var u0: float = uv.position.x + uv.size.x * (kept.position.x - area.position.x) / area.size.x
	var u1: float = uv.position.x + uv.size.x * (kept.end.x - area.position.x) / area.size.x
	# 高度向上增大，贴图 v 向下增大：底边对 uv.end.y。
	var v_low: float = uv.end.y - uv.size.y * (kept.position.y - area.position.y) / area.size.y
	var v_high: float = uv.end.y - uv.size.y * (kept.end.y - area.position.y) / area.size.y
	mesh.quad(
		"decal:%s" % key,
		[
			Vector3(kept.position.x, kept.position.y, z),
			Vector3(kept.end.x, kept.position.y, z),
			Vector3(kept.end.x, kept.end.y, z),
			Vector3(kept.position.x, kept.end.y, z)
		],
		Vector3.BACK,
		[tint],
		[Vector2(u0, v_low), Vector2(u1, v_low), Vector2(u1, v_high), Vector2(u0, v_high)]
	)
