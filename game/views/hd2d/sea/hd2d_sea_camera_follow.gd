# HD2D-26、APP-16：海上镜头对准规则视窗中心（sea_origin 起 24×24，中心即旗舰在相对 11 格处的 2×2 中心）。
# 视窗按 core 的 SeaViewRules.follow 以海上移動值（CA9）为边距跟随旗舰；默认边距 0 时视窗与旗舰同步，画面同旧。
# 本类只算镜头相对旗舰的偏移：目标为视窗中心减旗舰所在处，当前值以一步一格的速度靠向目标。
class_name Hd2dSeaCameraFollow
extends RefCounted

const WINDOW_CENTER: Vector2i = Vector2i(11, 11)
var offset: Vector3 = Vector3.ZERO
var goal: Vector3 = Vector3.ZERO
## 为真时下一次 aim 直接到位（进入海上时置真）。
var snap: bool = true


## 按规则视窗原点与旗舰格重算目标偏移；原点无效时为零。
func aim(origin: Vector2i, flagship: Vector2i, cell_size: float) -> void:
	goal = Vector3.ZERO
	if origin.x >= 0:
		goal = (
			Hd2dSeaFleetLayer.ship_point(origin + WINDOW_CENTER, cell_size)
			- Hd2dSeaFleetLayer.ship_point(flagship, cell_size)
		)
	if snap:
		snap = false
		offset = goal


## 偏移每帧靠向目标（视窗每步每轴至多挪一格），step_seconds 为 0（关动画）时直接到位；返回偏移是否变了。
func step(delta: float, step_seconds: float, cell_size: float) -> bool:
	# RC-443：逐帧日志分段 sea_camera（日志关着时不记）
	var started: int = FrameLog.begin()
	var result: bool = _step_body(delta, step_seconds, cell_size)
	FrameLog.lap(&"sea_camera", started)
	return result


func _step_body(delta: float, step_seconds: float, cell_size: float) -> bool:
	if offset == goal:
		return false
	if step_seconds <= 0.0:
		offset = goal
	else:
		offset = offset.move_toward(goal, cell_size / step_seconds * delta)
	return true
