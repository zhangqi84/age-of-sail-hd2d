# DEC-MOVE-CONTINUOUS（RC-095）：人物脚底的圆形碰撞体对格子墙的碰撞（城市与海上共用，见 MoveBody）。
# 坐标以格为单位，格 (x, y) 占 [x, x+1) × [y, y+1)。墙格由调用方的 solid(cell) -> bool 给出。
# 做法：先整段位移，再把圆从相交的墙格里沿最近点方向推出去（迭代几次）；推出方向就是墙的法向，
# 沿墙的切向分量保留下来，斜着顶墙时顺墙滑，碰到墙角时沿圆弧绕过，不会卡住。
class_name MoveCollider
extends RefCounted

## 推出迭代次数：同时贴着两三格墙（墙角、窄巷）时逐格推开。
const ITERATIONS: int = 4
## 推出后再离墙这么多格，免得下一帧浮点误差又算成相交。
const SKIN: float = 0.0005


## 把圆心 center（半径 radius）从墙格里推出，返回 [新圆心, 推出方向的合（未归一化，没碰墙时为零向量）]。
static func resolve(center: Vector2, radius: float, solid: Callable) -> Array:
	var pushed: Vector2 = Vector2.ZERO
	for iteration: int in ITERATIONS:
		var moved: bool = false
		for cell: Vector2i in _cells_near(center, radius):
			if not solid.call(cell):
				continue
			var push: Vector2 = _push_out(center, radius, cell)
			if push != Vector2.ZERO:
				center += push
				pushed += push
				moved = true
		if not moved:
			break
	return [center, pushed]


## 圆心在 center 时是否与任一墙格相交。
static func overlaps(center: Vector2, radius: float, solid: Callable) -> bool:
	for cell: Vector2i in _cells_near(center, radius):
		if solid.call(cell) and _push_out(center, radius, cell) != Vector2.ZERO:
			return true
	return false


## 圆覆盖到的格（包围方框内的格）。
static func _cells_near(center: Vector2, radius: float) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var low: Vector2i = Vector2i(floori(center.x - radius), floori(center.y - radius))
	var high: Vector2i = Vector2i(floori(center.x + radius), floori(center.y + radius))
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			result.append(Vector2i(x, y))
	return result


## 圆与格 cell 相交时把圆推出所需的位移，不相交时为零向量。
static func _push_out(center: Vector2, radius: float, cell: Vector2i) -> Vector2:
	var low: Vector2 = Vector2(cell)
	var high: Vector2 = low + Vector2.ONE
	var nearest: Vector2 = center.clamp(low, high)
	var offset: Vector2 = center - nearest
	var distance: float = offset.length()
	if distance >= radius:
		return Vector2.ZERO
	if distance > 0.0:
		return offset / distance * (radius - distance + SKIN)
	# 圆心落进了墙格里（只有初始摆位出错时）：从最近的一边推出去。
	var exits: Array[Vector2] = [
		Vector2(low.x - radius - SKIN - center.x, 0.0),
		Vector2(high.x + radius + SKIN - center.x, 0.0),
		Vector2(0.0, low.y - radius - SKIN - center.y),
		Vector2(0.0, high.y + radius + SKIN - center.y)
	]
	var best: Vector2 = exits[0]
	for exit: Vector2 in exits:
		if exit.length() < best.length():
			best = exit
	return best
