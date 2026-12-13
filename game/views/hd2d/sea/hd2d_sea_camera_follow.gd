# HD2D-26、APP-16：海上表现镜头跟随。
# 默认表现镜头始终对准旗舰（centered = true），解耦原版 24×24 逻辑视窗与 scroll_range 死区，
# 避免 16:9 画面下船靠上/靠下偏心及跨 720 格分段时的画面甩偏；规则层 sea_origin 照原版保留。
class_name Hd2dSeaCameraFollow
extends RefCounted

const WINDOW_CENTER: Vector2i = Vector2i(11, 11)
## 为真时镜头始终居中跟随旗舰（偏移恒为零）；仅在显式关闭时退回旧式规则视窗中心跟随。
var centered: bool = true
var offset: Vector3 = Vector3.ZERO
var goal: Vector3 = Vector3.ZERO
## 为真时下一次 aim 直接到位（进入海上时置真）。
var snap: bool = true


## 按规则视窗原点与旗舰格重算目标偏移；居中模式或原点无效时为零。
func aim(origin: Vector2i, flagship: Vector2i, cell_size: float) -> void:
	goal = Vector3.ZERO
	if centered:
		snap = false
		offset = Vector3.ZERO
		return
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
