# UX-026：坐标采用船占用的 2×2 左上格，允许跨接缝的展开经度。只读地形，不调用寻路。
extends RefCounted


static func nearest(cell: Vector2, previous: Vector2, width: int) -> Vector2:
	if width > 0:
		cell.x += roundf((previous.x - cell.x) / width) * width
	return cell


static func water(map: WorldMapDef, cell: Vector2i) -> bool:
	cell.x = posmod(cell.x, map.width)
	if cell.x != map.width - 1:
		return MoveRules.passable(map, cell)
	# 占地跨世界缝，右列绕回第零列。
	for y: int in [cell.y, cell.y + 1]:
		if map.tile(Vector2i(cell.x, y)) >= 0x34 or map.tile(Vector2i(0, y)) >= 0x34:
			return false
	return true


# 遍历线段实际经过的每个格，避免固定采样间隔漏掉贴角的短段。
static func clear_segment(map: WorldMapDef, start: Vector2, end: Vector2) -> bool:
	if map == null or map.width <= 0:
		return false
	var cell := Vector2i(start.round())
	var last := Vector2i(end.round())
	var delta := end - start
	var step := Vector2i(delta.sign())
	var interval := Vector2(INF, INF)
	var crossing := Vector2(INF, INF)
	for axis: int in 2:
		if step[axis] != 0:
			interval[axis] = absf(1.0 / delta[axis])
			crossing[axis] = (cell[axis] + step[axis] * 0.5 - start[axis]) / delta[axis]
	# 不逐帧遍历尚未展开的远洋长线。
	for hop: int in NpcLocalRoute.SIZE * 2:
		if not water(map, cell):
			return false
		if cell == last:
			return true
		var x_first: bool = cell.y == last.y or (cell.x != last.x and crossing.x <= crossing.y)
		var y_first: bool = cell.x == last.x or (cell.y != last.y and crossing.y <= crossing.x)
		if x_first:
			cell.x += step.x
			crossing.x += interval.x
		if y_first:
			cell.y += step.y
			crossing.y += interval.y
	return false


# 验证最终绘制的贝塞尔采样折线：逆投影到海平面，逐段检查 2×2 占地。
static func clear_curve(
	map: WorldMapDef, camera: Camera3D, meters: float, path: PackedVector2Array
) -> bool:
	var previous := Vector2.ZERO
	for i: int in path.size():
		var origin := camera.project_ray_origin(path[i])
		var ray := camera.project_ray_normal(path[i])
		if ray.y >= -0.0001:
			return false
		var hit := origin - ray * (origin.y / ray.y)
		var cell := Vector2(hit.x, hit.z) / meters - Vector2.ONE
		if i > 0 and not clear_segment(map, previous, cell):
			return false
		previous = cell
	return true
