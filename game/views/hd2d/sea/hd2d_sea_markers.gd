# NAV-17、hd2d-sea.md §4.7：海上平放贴在海面上的两种标记——目的地（点海面寻路的终点）与地图选格光标（pick_on_map）。
# 贴图 hd2d:sea:marker:{destination,cursor} 横排 frames 帧闪烁；贴图缺失时用占位色块，接口不变。只画，不改规则状态。
class_name Hd2dSeaMarkers
extends Node3D

const DESTINATION_COLOR: Color = Color(1.0, 0.85, 0.3, 0.8)
const CURSOR_COLOR: Color = Color(1.0, 0.9, 0.2, 0.8)
var destination: MeshInstance3D
var cursor: MeshInstance3D
var lift: float = 0.16
var frames: int = 2
var frame_seconds: float = 0.4
## 最近一次输入是鼠标或触屏（主导 2026-11-15：鼠标模式下选格不画键盘光标，左上角会露出一对角标像画面错误）；
## 按键或手柄输入时转回假。视图在选格起步时据此决定先不画光标。
var pointer: bool = false
var _materials: Array[StandardMaterial3D] = []
var _clock: float = 0.0
var _frame: int = 0


func configure(section: Dictionary, resolver: ArtResolver, cell_meters: float) -> void:
	LoadingPulse.beat()
	lift = Hd2dSceneDesc.number(section, "lift", lift)
	frames = maxi(1, int(Hd2dSceneDesc.number(section, "frames", frames)))
	frame_seconds = maxf(0.05, Hd2dSceneDesc.number(section, "frame_seconds", frame_seconds))
	var size: float = Hd2dSceneDesc.number(section, "destination_cells", 1.6) * cell_meters
	destination = _decal(section, "destination", resolver, size, DESTINATION_COLOR)
	destination.name = "Destination"
	size = Hd2dSceneDesc.number(section, "cursor_cells", 2.0) * cell_meters
	cursor = _decal(section, "cursor", resolver, size, CURSOR_COLOR)
	cursor.name = "Cursor"


## 未 configure 时（还没拿到解析器）各方法不做事。
## 目的地标记放在 point（2×2 占地中心）；visible 为假时隐藏。
func show_destination(point: Vector3, visible_now: bool) -> void:
	# RC-443：逐帧日志分段 sea_markers（日志关着时不记）
	var started: int = FrameLog.begin()
	_show_destination_body(point, visible_now)
	FrameLog.lap(&"sea_markers", started)


func _show_destination_body(point: Vector3, visible_now: bool) -> void:
	if destination == null:
		return
	destination.visible = visible_now
	if visible_now:
		destination.position = Vector3(point.x, lift, point.z)


func show_cursor(point: Vector3) -> void:
	if cursor == null:
		return
	cursor.position = Vector3(point.x, lift + 0.01, point.z)
	cursor.visible = true


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		pointer = true
	elif event is InputEventKey or event is InputEventJoypadButton:
		pointer = false


func hide_cursor() -> void:
	if cursor != null:
		cursor.visible = false


func _process(delta: float) -> void:
	# RC-443：逐帧日志分段 sea_markers（日志关着时不记）
	var started: int = FrameLog.begin()
	_process_body(delta)
	FrameLog.lap(&"sea_markers", started)


func _process_body(delta: float) -> void:
	if frames <= 1 or _materials.is_empty():
		return
	_clock += delta
	if _clock < frame_seconds:
		return
	_clock = fmod(_clock, frame_seconds)
	_frame = (_frame + 1) % frames
	for material: StandardMaterial3D in _materials:
		material.uv1_offset = Vector3(float(_frame) / frames, 0, 0)


func _decal(
	section: Dictionary, key: String, resolver: ArtResolver, size: float, color: Color
) -> MeshInstance3D:
	var id: String = Hd2dSceneDesc.text(section, key, "")
	var texture: Texture2D = (
		resolver.resolve(StringName(id), &"hd2d") as Texture2D
		if resolver != null and not id.is_empty()
		else null
	)
	var node: MeshInstance3D
	if texture == null:
		node = Hd2dPlaceholder.marker(color, size)
	else:
		var plane: PlaneMesh = PlaneMesh.new()
		plane.size = Vector2(size, size)
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_texture = texture
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.5
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.uv1_scale = Vector3(1.0 / frames, 1, 1)
		plane.material = material
		_materials.append(material)
		node = MeshInstance3D.new()
		node.mesh = plane
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node
