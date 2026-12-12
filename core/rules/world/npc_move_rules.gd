# MOD08:DOS-EN:NPC:CODE:step 200D0..2025C：72窗外直接提交，无玩家洋流漂移。
class_name NpcMoveRules
extends RefCounted


static func step(fleet: Fleet, map: WorldMapDef, area: Rect2i, heading: int, speed: int) -> bool:
	if heading == 8:
		return true
	for direction: int in [heading, (heading + 1) & 7, (heading - 1) & 7]:
		if attempt(fleet, map, area, MoveRules.VECTORS[direction] * speed):
			return true
	NpcRouteRules.retry(fleet, map, area)
	return false


static func attempt(fleet: Fleet, map: WorldMapDef, area: Rect2i, delta: Vector2i) -> bool:
	var old: Vector2i = NpcRules.position(fleet)
	var fraction: Vector2i = Vector2i(
		IntOps.u8(fleet.fraction_x + delta.x), IntOps.u8(fleet.fraction_y + delta.y)
	)
	var cell: Vector2i = old
	for axis: int in 2:
		if fraction[axis] >= 60:
			cell[axis] += signi(delta[axis])
			fraction[axis] = IntOps.u8(fraction[axis] - signi(delta[axis]) * 60)
	var outside: bool = false
	if cell.x < area.position.x or cell.x >= area.end.x:
		cell.x += signi(delta.x)
		cell.y = old.y
		outside = true
	if cell.y < area.position.y or cell.y >= area.end.y:
		cell.x = old.x
		cell.y += signi(delta.y)
		outside = true
	if outside:
		cell = Vector2i(posmod(cell.x, 2160), posmod(cell.y, 1080))
	elif not MoveRules.passable(map, cell):
		if not MoveRules.passable(map, old + Vector2i(signi(delta.x), signi(delta.y))):
			return false
		for axis: int in 2:
			if cell[axis] != old[axis]:
				fraction[axis] = 59 if delta[axis] > 0 else 0
		cell = old
	fleet.world_x = cell.x
	fleet.world_y = cell.y
	MoveRules.commit_fraction(fleet, fraction)
	return true


## MOD05:DOS-EN:MECHANISM:outside 1F456..1F6AB：X裁边/扫描后才Y，不能复用clip。
static func outside(fleet: Fleet, target: Vector2i, map: WorldMapDef, area: Rect2i) -> void:
	var point: Vector2i = target
	if NpcRules.inside(target, area):
		point = outside_point(NpcRules.position(fleet), target, map, area)
	# 原码加一次宽度后signed余数；正常域等于正模，不额外修复异常负余数。
	fleet.world_x = IntOps.s16(point.x + 2160) % 2160
	fleet.world_y = IntOps.s16(point.y + 1080) % 1080


static func outside_point(
	source: Vector2i, target: Vector2i, map: WorldMapDef, area: Rect2i
) -> Vector2i:
	var point: Vector2i = source
	if absi(point.x - target.x) >= 1080:
		point.x += 2160 if target.x > point.x else -2160
	if point.x < area.position.x or point.x >= area.end.x:
		var boundary: int = area.position.x if point.x < area.position.x else area.position.x + 70
		point.y = IntOps.s16(
			point.y + interpolate(target.y - point.y, boundary - point.x, target.x - point.x)
		)
		point.x = boundary
		# 1F4F1/1F556的碰撞检查先于Y裁边；失败扫描0..70，全堵保留71。
		if not MoveRules.passable(map, point):
			point.y = area.position.y
			while point.y < area.position.y + 71 and not MoveRules.passable(map, point):
				point.y += 1
	if point.y < area.position.y:
		point.x = IntOps.s16(
			point.x + interpolate(target.x - point.x, area.position.y - point.y, target.y - point.y)
		)
		point.y = area.position.y
		if not MoveRules.passable(map, point):
			point.x = area.position.x
			while point.x < area.position.x + 71 and not MoveRules.passable(map, point):
				point.x += 1
	elif point.y >= area.end.y:
		point.x = IntOps.s16(
			(
				point.x
				+ interpolate(
					target.x - point.x, area.position.y + 70 - point.y, target.y - point.y
				)
			)
		)
		point.y = area.position.y + 70
		if not MoveRules.passable(map, point):
			point.x = area.position.x
			# EN1F694误比较y，原缺陷保留；不是标准横向扫描的上界。
			while area.position.x + 71 > point.y:
				if point.x >= area.position.x + 71:
					# TODO(needs-research): 原越窗读缓冲/潜在无限扫描；保守不提交本次移动。
					Diagnostics.warn(&"world.npc_bottom_scan_out_of_window")
					return source
				if MoveRules.passable(map, point):
					break
				point.x += 1
	return point


## outside的IMUL后CWD覆盖DX，低16有符号乘积再除；调用门保证正常域分母非零。
static func interpolate(delta: int, distance: int, divisor: int) -> int:
	if IntOps.s16(divisor) == 0:
		Diagnostics.warn(&"world.npc_border_zero_divisor")
		return 0
	return IntOps.div_trunc(IntOps.s16(delta * distance), IntOps.s16(divisor))
