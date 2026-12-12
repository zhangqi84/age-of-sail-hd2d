# DEC-MOVE-CONTINUOUS（RC-095，用户：“鼠标点一下要立刻往目标方向走，不能卡顿”）：鼠标点选寻路的平滑。
# 路径仍按格算（调用方的按格寻路，规则不变）；这里把格心折线拉直：从当前点能无碰撞直达的最远一点直接连过去，
# 不走直角折线。PathFollower 按拉直后的路点给出每帧的输入方向，中途再点就换一条路，当帧改道。
class_name PathSmoother
extends RefCounted

## 直达检查的采样间距（格）。
const SAMPLE: float = 0.1


## 从 start 出发沿格路径 cells（不含起点格）走到终点格心的路点：能无碰撞直达的中间格心都省掉。
static func smooth(
	start: Vector2, cells: Array[Vector2i], radius: float, solid: Callable
) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for cell: Vector2i in cells:
		points.append(Vector2(cell) + Vector2(0.5, 0.5))
	var result: PackedVector2Array = PackedVector2Array()
	var from: Vector2 = start
	var index: int = 0
	while index < points.size():
		var reach: int = index
		for ahead: int in range(points.size() - 1, index, -1):
			if clear(from, points[ahead], radius, solid):
				reach = ahead
				break
		result.append(points[reach])
		from = points[reach]
		index = reach + 1
	return result


## 圆从 a 直线走到 b 的途中都不碰墙。
static func clear(a: Vector2, b: Vector2, radius: float, solid: Callable) -> bool:
	var count: int = maxi(1, ceili(a.distance_to(b) / SAMPLE))
	for index: int in range(1, count + 1):
		if MoveCollider.overlaps(a.lerp(b, float(index) / count), radius, solid):
			return false
	return true
