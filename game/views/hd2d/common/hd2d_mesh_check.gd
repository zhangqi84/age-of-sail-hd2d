# 交给 ArrayMesh 之前的网格自检（RC-457 线 1 12-06：王宫分支两次无头测试访问冲突，主导要求正式留下）。
# 访问冲突最常见是数组长度不一致、索引越界交给 add_surface_from_arrays，或零尺寸、非有限坐标的几何。
# 只在调试构建里逐项查（发布构建直接放行，不花时间）；查出问题 push_error 并让调用方丢掉这块网格。
class_name Hd2dMeshCheck
extends RefCounted


## 顶点、法线、UV 等长，索引个数是 3 的倍数且都在顶点范围内，坐标都是有限数。label 写进报错。
static func arrays_ok(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	label: String
) -> bool:
	if not OS.is_debug_build():
		return true
	var count: int = vertices.size()
	if normals.size() != count or uvs.size() != count:
		push_error("%s：顶点 %d、法线 %d、UV %d 不等长" % [label, count, normals.size(), uvs.size()])
		return false
	if indices.size() % 3 != 0:
		push_error("%s：索引 %d 个，不是 3 的倍数" % [label, indices.size()])
		return false
	for index: int in indices:
		if index < 0 or index >= count:
			push_error("%s：索引 %d 越界（顶点 %d 个）" % [label, index, count])
			return false
	for point: Vector3 in vertices:
		if not point.is_finite():
			push_error("%s：顶点坐标非有限数 %s" % [label, point])
			return false
	return true


## 尺寸三项都是正的有限数（零尺寸或 NaN 的盒体、楔块直接跳过）。
static func size_ok(size: Vector3, label: String) -> bool:
	if size.is_finite() and size.x > 0.0 and size.y > 0.0 and size.z > 0.0:
		return true
	push_error("%s：尺寸 %s 不是正的有限数，跳过" % [label, size])
	return false


## 一段弧或一圈拱：半径、伸出量都要是正的有限数。
static func span_ok(radius: float, reach: float, label: String) -> bool:
	if is_finite(radius) and is_finite(reach) and radius > 0.0 and reach > 0.0:
		return true
	push_error("%s：半径 %s、伸出 %s 不是正的有限数，跳过" % [label, radius, reach])
	return false
