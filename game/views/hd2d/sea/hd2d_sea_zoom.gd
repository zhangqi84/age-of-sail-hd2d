# 海上视图平滑缩放（鼠标滚轮 / 触控板双指缩放，中键或 Home 一键复位 1.0×）。
# 缩放区间 [MIN_SCALE, MAX_SCALE]（0.7×–2.2×，对应画面宽约 24–75 格，半宽不超过区块 40 格重叠边距），
# 缩放变化时同步更新镜头距离、裁剪面、阳光阴影范围、距离雾、景深焦段、雨粒子盒与大西洋接缝预载边距。
class_name Hd2dSeaZoom
extends RefCounted

const MIN_SCALE: float = 0.7
const MAX_SCALE: float = 2.2
const DEFAULT_SCALE: float = 1.0
## 滚轮每格的缩放系数（向上拉近除以该值，向下拉远乘以该值）。
const WHEEL_FACTOR: float = 1.12
## 阻尼靠向目标倍率的速率（每秒）。
const SMOOTH_RATE: float = 12.0
const EPSILON: float = 0.0005

## 本次运行内记住玩家的海上缩放倍率（进出港保持习惯；测试可调用 reset_remembered 清零）。
static var remembered_scale: float = DEFAULT_SCALE

var base_view_cells: float = 34.0
var scale: float = DEFAULT_SCALE
var target: float = DEFAULT_SCALE
var _applied_cells: float = -1.0


static func reset_remembered() -> void:
	remembered_scale = DEFAULT_SCALE


func configure(view_cells: float) -> void:
	base_view_cells = maxf(10.0, view_cells)
	scale = clampf(remembered_scale, MIN_SCALE, MAX_SCALE)
	target = scale
	_applied_cells = -1.0


func current_view_cells() -> float:
	return base_view_cells * scale


func zoom_by(factor: float) -> void:
	set_scale(target * factor, false)


func set_scale(value: float, instant: bool = false) -> void:
	target = clampf(value, MIN_SCALE, MAX_SCALE)
	remembered_scale = target
	if instant:
		scale = target


func reset(instant: bool = false) -> void:
	set_scale(DEFAULT_SCALE, instant)


## 处理海上滚轮缩放、触控板捏合缩放、中键/Home 复位；消费了事件返回 true。
func handle_input(view: Hd2dSeaView, event: InputEvent) -> bool:
	if not _can_zoom(view):
		return false
	var handled: bool = false
	if event is InputEventMouseButton:
		handled = _handle_mouse(view, event as InputEventMouseButton)
	elif event is InputEventMagnifyGesture:
		handled = _handle_magnify(view, event as InputEventMagnifyGesture)
	elif event is InputEventKey:
		handled = _handle_key(event as InputEventKey)
	if handled:
		view.get_viewport().set_input_as_handled()
	return handled


func _handle_mouse(view: Hd2dSeaView, mouse: InputEventMouseButton) -> bool:
	if not mouse.pressed or _pointer_over_ui(view):
		return false
	if mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
		zoom_by(1.0 / WHEEL_FACTOR)
		return true
	if mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		zoom_by(WHEEL_FACTOR)
		return true
	if mouse.button_index == MOUSE_BUTTON_MIDDLE:
		reset()
		return true
	return false


func _handle_magnify(view: Hd2dSeaView, gesture: InputEventMagnifyGesture) -> bool:
	if _pointer_over_ui(view):
		return false
	var factor: float = clampf(gesture.factor, 0.5, 2.0)
	if is_equal_approx(factor, 1.0):
		return false
	zoom_by(1.0 / factor)
	return true


func _handle_key(key: InputEventKey) -> bool:
	if (
		not key.pressed
		or key.echo
		or key.keycode != KEY_HOME
		or key.ctrl_pressed
		or key.alt_pressed
		or key.meta_pressed
		or key.shift_pressed
	):
		return false
	reset()
	return true


## 每帧平滑靠向目标缩放并同步各渲染子系统；有变化返回 true。
func step(view: Hd2dSeaView, delta: float) -> bool:
	var diff: float = absf(scale - target)
	if diff <= EPSILON:
		if not is_equal_approx(scale, target):
			scale = target
			apply(view)
			return true
		if _applied_cells < 0.0:
			apply(view)
			return true
		return false
	if delta <= 0.0:
		scale = target
	else:
		scale = lerpf(scale, target, 1.0 - exp(-SMOOTH_RATE * delta))
		if absf(scale - target) <= EPSILON:
			scale = target
	apply(view)
	return true


## 立即将当前缩放写到舞台镜头、阴影、雾、景深、天气粒子、大西洋接缝边距与叠层。
func apply(view: Hd2dSeaView) -> void:
	if view == null or view.stage == null:
		return
	var cells: float = current_view_cells()
	if is_equal_approx(cells, _applied_cells):
		return
	_applied_cells = cells
	view._view_cells = cells
	var rig: Hd2dCameraRig = view.stage.rig
	rig.view_meters = cells
	if rig.projection == Hd2dCameraRig.PERSPECTIVE:
		rig.distance = cells / 2.0 / tan(deg_to_rad(rig.fov_degrees) / 2.0)
		rig.camera.near = maxf(0.5, rig.distance * 0.5)
		rig.camera.far = maxf(400.0, rig.distance * 3.0)
	view._aim_camera()
	Hd2dSeaShadow.configure(view.stage, Hd2dSceneDesc.section(view._scene_desc, "shadow"), cells)
	view._apply_fog()
	var raw_tilt: Variant = view._light_now.get("tilt", 1.0)
	var tilt: float = raw_tilt if raw_tilt is float or raw_tilt is int else 1.0
	Hd2dSeaBiomeLight.write_dof(view.stage, view._dof, cells, tilt)
	if view.weather_fx != null:
		view.weather_fx.set_view_cells(cells)
	if view.ground != null:
		view.ground.set_view_half_width(cells * 0.52)
	Hd2dSeaWayfinding.sync_view_overlays(view)


func _can_zoom(view: Hd2dSeaView) -> bool:
	if view == null or not view._active or view._covered or view.controls == null:
		return false
	if view.controls.paused or view.is_building():
		return false
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	if way != null and way.covered():
		return false
	return true


func _pointer_over_ui(view: Hd2dSeaView) -> bool:
	var viewport: Viewport = view.get_viewport()
	if viewport == null:
		return false
	var hovered: Control = viewport.gui_get_hovered_control()
	return hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE
