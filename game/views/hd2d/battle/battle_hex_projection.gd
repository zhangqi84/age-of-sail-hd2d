# hd2d.md §11.4 V5：战斗格 ↔ 3D 位置。与 classic、Hd2dPicker 同一约定：列错位六边格，奇数列下移半格；
# 格 (c, r) 的中心在 ((c + ½) s, (r + ½ + ½(c & 1)) s)，s 为一格的边长（场景描述 cell_meters）。
# 六边形是平顶的“压扁”正六边形：宽 4/3 s、高 s，六个邻格方向与 CombatGeometry.NEIGHBORS 一致（0 为上，顺时针）。
# 拾取按最近格心（在把纵轴拉成正六边形的空间里），六边形边界与画面上的格线完全一致。只读，不涉及规则。
class_name BattleHexProjection
extends RefCounted

const NONE: Vector2i = Vector2i(-1, -1)
## 把纵轴乘上它，压扁的六边格变成正六边格（正六边形高宽比 √3/2，这里是 3/4）。
const ROUND_Y: float = 1.1547005
## 六个方向的格心位移（以格边长为单位，+x 东、+z 南），与 CombatGeometry.NEIGHBORS 同序。
const STEPS: Array[Vector2] = [
	Vector2(0.0, -1.0),
	Vector2(1.0, -0.5),
	Vector2(1.0, 0.5),
	Vector2(0.0, 1.0),
	Vector2(-1.0, 0.5),
	Vector2(-1.0, -0.5)
]

var cell_size: float = 1.0


func _init(size: float = 1.0) -> void:
	cell_size = maxf(0.01, size)


## 格中心（世界坐标），height 为离海面高度。
func center(cell: Vector2i, height: float = 0.0) -> Vector3:
	return Hd2dPicker.hex_center(cell, cell_size, height)


## 平面坐标（x, z）上的格中心。
func center_2d(cell: Vector2i) -> Vector2:
	var point: Vector3 = center(cell)
	return Vector2(point.x, point.z)


## 世界点所在的格（越出战场也照算，调用方按需判界）。
func cell_at(point: Vector3) -> Vector2i:
	var x: float = point.x / cell_size
	var z: float = point.z / cell_size
	var column: int = floori(x)
	var best: Vector2i = NONE
	var best_distance: float = INF
	for c: int in range(column - 1, column + 2):
		var row: int = floori(z - (0.5 if c & 1 else 0.0))
		for r: int in range(row - 1, row + 2):
			var dx: float = x - (c + 0.5)
			var dz: float = (z - (r + 0.5 + (0.5 if c & 1 else 0.0))) * ROUND_Y
			var distance: float = dx * dx + dz * dz
			if distance < best_distance:
				best_distance = distance
				best = Vector2i(c, r)
	return best


## 屏幕点 → 战场格；打不到海面、越出 bounds 时为 (-1, -1)。screen_pos 是镜头所在视口的坐标。
func pick(camera: Camera3D, screen_pos: Vector2, bounds: Rect2i) -> Vector2i:
	if not Rect2(Vector2.ZERO, camera.get_viewport().get_visible_rect().size).has_point(screen_pos):
		return NONE
	var hit: Variant = Hd2dPicker.ground_point(camera, screen_pos)
	if hit == null:
		return NONE
	var point: Vector3 = hit
	var cell: Vector2i = cell_at(point)
	return cell if bounds.has_point(cell) else NONE


## 六边形六个角（世界坐标，从东角起顺时针），描格线用。
func corners(cell: Vector2i, height: float = 0.0) -> PackedVector3Array:
	var middle: Vector3 = center(cell, height)
	var result: PackedVector3Array = []
	for offset: Vector2 in hex_corners():
		result.append(middle + Vector3(offset.x, 0.0, offset.y) * cell_size)
	return result


## 单位六边形的角（以格边长为单位，从东角起顺时针；+z 向南）。
static func hex_corners() -> Array[Vector2]:
	var third: float = 1.0 / 3.0
	return [
		Vector2(2.0 * third, 0.0),
		Vector2(third, 0.5),
		Vector2(-third, 0.5),
		Vector2(-2.0 * third, 0.0),
		Vector2(-third, -0.5),
		Vector2(third, -0.5)
	]


## 规则方向 d（0 为上，顺时针）→ 平面单位向量（+x 东、+z 南），沿该方向邻格心的连线。
static func heading(direction: int) -> Vector2:
	return STEPS[posmod(direction, 6)].normalized()


## 规则方向 d → 船模绕 Y 轴的角度（弧度）。船模船头朝 +X（hd2d.md“船模约定”），转到 heading(d)。
static func yaw(direction: int) -> float:
	var forward: Vector2 = heading(direction)
	return atan2(-forward.y, forward.x)


## from 到相邻格 to 的方向；不相邻时为 -1。逐格路径的转向用。
static func step_direction(from: Vector2i, to: Vector2i) -> int:
	for direction: int in 6:
		if CombatGeometry.neighbor(from, direction) == to:
			return direction
	return -1


## 角度差取最短方向（-π..π），转向补间用。
static func turn_delta(from_yaw: float, to_yaw: float) -> float:
	return wrapf(to_yaw - from_yaw, -PI, PI)
