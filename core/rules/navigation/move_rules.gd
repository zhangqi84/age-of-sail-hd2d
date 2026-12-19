# MOD05:R04 / typed-shared-rules.movement，继承Windows448BC0/448310/4487B0。
# 全图读取替代96stride缓冲，不复制旧绘制/相机；保留2×2、区域边界和分数提交门。
class_name MoveRules
extends RefCounted

const VECTORS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(1, 0),
	Vector2i(1, 1),
	Vector2i(0, 1),
	Vector2i(-1, 1),
	Vector2i(-1, 0),
	Vector2i(-1, -1)
]
const PART_WIDTH: int = 720
const COURSE_SCALE: int = 1024


static func passable(map: WorldMapDef, position: Vector2i) -> bool:
	return (
		map != null
		and map.tile(position) < 0x34
		and map.tile(position + Vector2i(1, 0)) < 0x34
		and map.tile(position + Vector2i(0, 1)) < 0x34
		and map.tile(position + Vector2i.ONE) < 0x34
	)


static func step(
	fleet: Fleet,
	map: WorldMapDef,
	heading: int,
	speed: int,
	current: Vector2i = Vector2i.ZERO,
	course: Vector2i = Vector2i.ZERO
) -> bool:
	if heading == 8:
		return true
	if heading < 0 or heading > 7 or speed < 0 or speed > 40 or map == null:
		Diagnostics.warn(&"navigation.invalid_move")
		return false
	# DEC-SEA-STEERING：自由转舵用弧的弦向走本步，主轴仍走 speed。保留海流及原来的两次避岸尝试。
	var motion: Vector2i = VECTORS[heading] * speed
	if course != Vector2i.ZERO:
		if maxi(absi(course.x), absi(course.y)) != COURSE_SCALE:
			return false
		for axis: int in 2:
			var scaled: int = course[axis] * speed
			motion[axis] = signi(scaled) * IntOps.div_trunc(absi(scaled) + 512, COURSE_SCALE)
	if attempt(fleet, map, motion + current):
		return true
	for direction: int in [(heading + 1) & 7, (heading - 1) & 7]:
		if attempt(fleet, map, VECTORS[direction] * speed + current):
			return true
	return false


static func attempt(fleet: Fleet, map: WorldMapDef, delta: Vector2i) -> bool:
	var old: Vector2i = Vector2i(fleet.world_x, fleet.world_y)
	var fraction: Vector2i = Vector2i(
		IntOps.s8(fleet.fraction_x + delta.x), IntOps.s8(fleet.fraction_y + delta.y)
	)
	var cell: Vector2i = old
	for axis: int in 2:
		if fraction[axis] >= 60:
			cell[axis] += 1
			fraction[axis] -= 60
		elif fraction[axis] < 0:
			cell[axis] -= 1
			fraction[axis] += 60
	if cell == old:
		commit_fraction(fleet, fraction)
		return true
	var changed_region: bool = false
	var part: int = IntOps.div_trunc(old.x, PART_WIDTH)
	var local_x: int = cell.x - part * PART_WIDTH
	if local_x < 0 or local_x > PART_WIDTH - 2:
		cell.x += signi(delta.x)
		cell.y = old.y
		changed_region = true
	if cell.y < 0 or cell.y > map.height - 2:
		cell.x = old.x
		cell.y = cell.y + signi(delta.y) if cell.y == map.height - 1 else old.y
		changed_region = true
	if changed_region:
		cell = Vector2i(posmod(cell.x, map.width), posmod(cell.y, map.height))
		commit_fraction(fleet, fraction)
		if not passable(map, cell):
			return false  # 继承切区失败只恢复整格，非分数事务回滚。
	elif not passable(map, cell):
		if not passable(map, old + Vector2i(signi(delta.x), signi(delta.y))):
			return false
		for axis: int in 2:
			if cell[axis] != old[axis]:
				fraction[axis] = 59 if delta[axis] > 0 else 0
		cell = old
	fleet.world_x = cell.x
	fleet.world_y = cell.y
	commit_fraction(fleet, fraction)
	return true


static func commit_fraction(fleet: Fleet, value: Vector2i) -> void:
	fleet.fraction_x = value.x
	fleet.fraction_y = value.y
