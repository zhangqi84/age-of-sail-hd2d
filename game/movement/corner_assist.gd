# DEC-MOVE-CONTINUOUS（RC-095）：转角修正。沿横向或竖向走时前方被墙挡住，而侧向 max_offset 格以内
# 有一条前方可通的通道（门洞、巷口），就给输入加上侧向分量，把人推进去；差几像素没对准时不会顶在墙角上。
# 原版碰壁时会自己往侧向找路（CityWalkRules.step 的旁路），连续移动下由这里在表现层承担。
class_name CornerAssist
extends RefCounted

## 输入方向与轴向的夹角余弦不小于此值才算“沿轴走”（斜着走交给贴墙滑动）。
const AXIS_COS: float = 0.92
## 往前探多远判断是否被挡（格）。
const PROBE: float = 0.06


## 返回修正后的输入方向（长度不变）；不需要修正时原样返回。
static func adjust(
	center: Vector2, wish: Vector2, radius: float, max_offset: float, solid: Callable
) -> Vector2:
	if wish == Vector2.ZERO:
		return wish
	var length: float = wish.length()
	var heading: Vector2 = wish / length
	var axis: int = 0 if absf(heading.x) >= absf(heading.y) else 1
	if absf(heading[axis]) < AXIS_COS:
		return wish
	var forward: Vector2 = Vector2.ZERO
	forward[axis] = signf(heading[axis])
	if not MoveCollider.overlaps(center + forward * PROBE, radius, solid):
		return wish
	var side: int = 1 - axis
	var lateral: float = center[side]
	var best: float = INF
	var target: float = lateral
	for lane: int in range(floori(lateral) - 1, floori(lateral) + 2):
		var middle: float = lane + 0.5
		var offset: float = middle - lateral
		if absf(offset) > max_offset or absf(offset) >= absf(best):
			continue
		var probe: Vector2 = center
		probe[side] = middle
		if MoveCollider.overlaps(probe, radius, solid):
			continue
		if MoveCollider.overlaps(probe + forward * PROBE, radius, solid):
			continue
		best = offset
		target = middle
	if best == INF or absf(best) < 0.001:
		return wish
	var corrected: Vector2 = forward
	corrected[side] = signf(target - lateral)
	return corrected.normalized() * length
