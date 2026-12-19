# 海战、单挑叠在当前舞台之上（CombatViewHost），3D 画面放进独立世界的子视口，
# 不与底下的海上舞台共用光照与镜头。子视口内是一个完整的 Hd2dStage。
# 叠层的 CombatOverlay 铺着整屏不透明底色，底下的画面看不见。为了不白画（docs/release/perf.md：高档单挑在
# M4 1080p 约 34 ms、显存 586 MiB，其中大半是被盖住的海上舞台与海战子视口），只让最上面一层可见的叠层渲染：
# 被盖住的叠层子视口停更并关 3D；有叠层时主视口（底下的城市或海上舞台）关 3D。叠层全部离开或隐藏后还原。
class_name Hd2dOverlayViewport
extends SubViewportContainer

## 在树内的叠层，按进入先后（后进入的在上面：接舷单挑叠在海战上）。
static var _open: Array[Hd2dOverlayViewport] = []
var viewport: SubViewport
var stage: Hd2dStage
var _shown: bool = false


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.handle_input_locally = false
	viewport.msaa_3d = Viewport.MSAA_2X
	add_child(viewport)
	stage = Hd2dStage.new()
	stage.name = "Stage"
	viewport.add_child(stage)


func _enter_tree() -> void:
	_open.append(self)
	_shown = is_visible_in_tree()
	arrange(get_viewport())


func _exit_tree() -> void:
	_open.erase(self)
	arrange(get_viewport())


## 叠层（或其上层控件、所在 CanvasLayer）显隐变化时立即重排，不等下一帧的 _process。
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree():
		_recheck()


## 兜底：显隐变化不一定都发通知（如视图的 hide_view 改上层控件），逐帧再比一次。
func _process(_delta: float) -> void:
	_recheck()


func _recheck() -> void:
	var shown: bool = is_visible_in_tree()
	if shown != _shown:
		_shown = shown
		arrange(get_viewport())


## 最上面一层可见的叠层照常渲染，其余叠层停更并关 3D；有可见叠层时主视口关 3D。
static func arrange(root: Viewport) -> void:
	var top: Hd2dOverlayViewport = top_shown()
	for overlay: Hd2dOverlayViewport in _open:
		var active: bool = overlay == top
		overlay.viewport.disable_3d = not active
		overlay.viewport.render_target_update_mode = (
			SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
		)
	if root != null:
		root.disable_3d = top != null


## 最上面一层可见的叠层；没有时为 null。
static func top_shown() -> Hd2dOverlayViewport:
	for index: int in range(_open.size() - 1, -1, -1):
		var overlay: Hd2dOverlayViewport = _open[index]
		if is_instance_valid(overlay) and overlay.is_visible_in_tree():
			return overlay
	return null


## 只接管 GUI 与战斗面板处理后剩下的指针输入。包括空白处、滚轮、松手和不等命令的演出帧。
func consume_pointer(event: InputEvent) -> void:
	if (
		event is InputEventMouse
		or event is InputEventScreenTouch
		or event is InputEventScreenDrag
		or event is InputEventGesture
	):
		get_viewport().set_input_as_handled()


## 画布（全局屏幕）坐标 → 子视口内坐标；在本控件外时返回 (-1, -1)。
func to_viewport(screen_pos: Vector2) -> Vector2:
	var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen_pos
	if not Rect2(Vector2.ZERO, size).has_point(local):
		return Vector2(-1, -1)
	var scale_factor: Vector2 = Vector2(viewport.size) / size.max(Vector2.ONE)
	return local * scale_factor


## 子视口内坐标 → 画布（全局屏幕）坐标；拾取往返用。
func to_screen(viewport_pos: Vector2) -> Vector2:
	var scale_factor: Vector2 = size.max(Vector2.ONE) / Vector2(viewport.size).max(Vector2.ONE)
	return get_global_transform_with_canvas() * (viewport_pos * scale_factor)
