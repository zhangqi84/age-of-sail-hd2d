# DEC-MOVE-CONTINUOUS（RC-095）：沿 PathSmoother 拉直的路点走，每帧给 MoveBody 一个输入方向。
# 点到终点格心附近就停；set_points 换路后当帧按新路点给方向。
class_name PathFollower
extends RefCounted

## 离路点这么近（格）就算到了，转向下一路点。
const ARRIVE: float = 0.08

var _points: PackedVector2Array = PackedVector2Array()
var _next: int = 0
## 这一段的起点（圆心）与上一帧的步长：判断是不是一步迈过了路点。
var _from: Vector2 = Vector2.INF
var _stride: float = 0.0


## 换一条路（中途再点）；空路点表示停下。
func set_points(points: PackedVector2Array) -> void:
	_points = points
	_next = 0
	_from = Vector2.INF
	_stride = 0.0


## 还有没走到的路点。
func active() -> bool:
	return _next < _points.size()


## 停止跟随（玩家改用方向键、或被对话打断）。
func clear() -> void:
	set_points(PackedVector2Array())


## 圆心在 center 时本帧的输入方向（单位向量；走完时为零向量）。
## 离终点不到一帧满速的距离时按比例缩小，免得冲过格心来回抖。
func wish(center: Vector2, step_length: float) -> Vector2:
	while _next < _points.size() and _reached(center, step_length):
		_next += 1
		_from = center
	_stride = step_length
	if _next >= _points.size():
		return Vector2.ZERO
	var offset: Vector2 = _points[_next] - center
	var direction: Vector2 = offset.normalized()
	if _next == _points.size() - 1 and step_length > 0.0 and offset.length() < step_length:
		return direction * (offset.length() / step_length)
	return direction


## 到了当前路点：离得够近；或掉帧时一步迈过了它（中途路点不掉头走回去，终点照常走到）。
func _reached(center: Vector2, step_length: float) -> bool:
	var point: Vector2 = _points[_next]
	if center.distance_to(point) <= ARRIVE:
		return true
	if _from == Vector2.INF:
		_from = center
	if _next == _points.size() - 1 or center.distance_to(point) > maxf(step_length, _stride):
		return false
	return (point - _from).dot(point - center) < 0.0
