# A2 城市整屏“菜单让位”（确认稿：港内打开命令列时主角在画面左 1/4，1920 档 x≈480）：开着时把镜头焦点往右挪，
# 主角落到画面左 1/4 处；地图边由镜头限位（Hd2dCameraRig.clamp_focus）夹住时挪到极限为止。开、关都在
# SECONDS 秒内缓动。只挪取景，不动主角位置：遮挡半透明、移轴焦带仍以主角为准，点选按镜头反投影照常。
# 调用方：GameHud.set_menu_open → main → 当前城市视图的 set_menu_yield（线 4 的 ③b）。
class_name Hd2dCityMenuYield
extends RefCounted

## 主角落到的画面横向位置（归一化，−1 为左沿、1 为右沿）：左 1/4 处。
const HERO_SCREEN_X: float = -0.5
## 开、关的缓动时长（秒）。
const SECONDS: float = 0.2

## 目标：开着为 1，关着为 0。
var target: float = 0.0
## 当前进度（0–1，缓动前的线性值）。
var progress: float = 0.0
## 另加的取景偏移（米）：王宫区镜头区域往前看（Hd2dCityCameraZoom 设，RC-457），和让位一起加到焦点上。
var lift: Vector3 = Vector3.ZERO


## 推进 delta 秒；进度变了返回真（调用方据此重新对焦）。
func advance(delta: float) -> bool:
	if is_equal_approx(progress, target):
		return false
	progress = move_toward(progress, target, delta / SECONDS)
	return true


## 当前该加到镜头焦点上的偏移（米）：画面中线所在行，左 1/4 处的地面点到中线的横向距离，按缓动进度取。
func offset(rig: Hd2dCameraRig) -> Vector3:
	if progress <= 0.0 or rig == null:
		return lift
	var hits: PackedVector2Array = rig.ground_hits([Vector2(HERO_SCREEN_X, 0.0)] as Array[Vector2])
	if hits.is_empty():
		return lift
	return lift + Vector3(-hits[0].x * smoothstep(0.0, 1.0, progress), 0.0, 0.0)
