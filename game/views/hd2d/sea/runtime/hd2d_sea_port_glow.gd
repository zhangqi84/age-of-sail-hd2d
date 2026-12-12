# 港口夜灯的屏幕暖光晕（用户 2026-10-22：夜里要一眼看出港口亮着灯）。
# 夜间光照的调色查找表（LUT）把 3D 画面最亮处压到偏蓝的灰（约 90,98,109），3D 灯光再亮也透不出暖色；
# 所以光晕画在 3D 画面之后的 2D 层上，按港口投到屏幕上的位置加色叠一圈暖光，不受 LUT 影响。
# 正式海上视图与航行 demo 共用本类（demo 经 sea_runtime 符号链接读到）。
# 光晕是一束均匀照亮整块木板徽标的柔光（用户 2026-10-22：要柔光照亮整个图标，不要光圈）：
# inner 以内（徽标范围）是均匀的平台，徽标整体被照暖、锚形看得清；inner 以外柔和渐隐成泛光。
# 加色强度要低，徽标不能被照得发白。
#   g := Hd2dSeaPortGlow.new()
#   g.configure({"color": "#ffa040", "strength": 0.3, "radius": 1.7, "inner": 0.72})
#   每帧：g.update_glow(camera, 港口世界坐标数组)；白天 g.update_glow(camera, []) 即清空
class_name Hd2dSeaPortGlow
extends Control

var color: Color = Color("ffa040")
var strength: float = 0.9
## 光晕外半径与均匀照亮的平台半径（世界格）；平台盖住整块徽标。
var radius_cells: float = 1.5
var inner_cells: float = 0.72
var _points: PackedVector2Array = PackedVector2Array()
var _radius_px: float = 0.0
var _texture: GradientTexture2D


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var additive: CanvasItemMaterial = CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = additive
	_texture = GradientTexture2D.new()
	_texture.fill = GradientTexture2D.FILL_RADIAL
	_texture.fill_from = Vector2(0.5, 0.5)
	_texture.fill_to = Vector2(1.0, 0.5)
	_texture.width = 128
	_texture.height = 128
	_build_falloff()


## desc：color（光晕色）、strength（0–1 以上，加色强度）、radius（外半径，格）、inner（平台半径，格）。
func configure(desc: Dictionary) -> void:
	LoadingPulse.beat()
	var raw_color: Variant = desc.get("color", "")
	if raw_color is String:
		var text: String = raw_color
		if not text.is_empty():
			color = Color.from_string(text, color)
	var raw_strength: Variant = desc.get("strength", strength)
	if raw_strength is float or raw_strength is int:
		strength = raw_strength
	var raw_radius: Variant = desc.get("radius", radius_cells)
	if raw_radius is float or raw_radius is int:
		radius_cells = raw_radius
	var raw_inner: Variant = desc.get("inner", inner_cells)
	if raw_inner is float or raw_inner is int:
		inner_cells = raw_inner
	_build_falloff()


## 实心柔光：中心到 inner 近乎均匀（徽标整体被照亮），向外平滑渐隐。
func _build_falloff() -> void:
	_texture.gradient = falloff_gradient(inner_cells / maxf(radius_cells, 0.01))


## 柔光的透明度渐变：0 到 plateau（inner ÷ radius）近乎均匀，往外平滑渐隐到 0（村落柔光同一条，Hd2dSeaVillageGlow）。
static func falloff_gradient(ratio: float) -> Gradient:
	var plateau: float = clampf(ratio, 0.0, 0.9)
	var span: float = 1.0 - plateau
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array(
		[0.0, plateau, plateau + span * 0.35, plateau + span * 0.7, 1.0]
	)
	gradient.colors = PackedColorArray(
		[
			Color(1, 1, 1, 1),
			Color(1, 1, 1, 0.9),
			Color(1, 1, 1, 0.4),
			Color(1, 1, 1, 0.12),
			Color(1, 1, 1, 0),
		]
	)
	return gradient


## 按镜头把港口世界坐标投到屏幕；镜头背后或离屏太远的不画。points 为空时清空。
func update_glow(camera: Camera3D, points: Array[Vector3]) -> void:
	_points.clear()
	_radius_px = 0.0
	if camera != null and not points.is_empty():
		var area: Rect2 = get_viewport_rect()
		var first: Vector3 = points[0]
		var edge: Vector2 = camera.unproject_position(first + Vector3(radius_cells, 0, 0))
		_radius_px = absf(edge.x - camera.unproject_position(first).x)
		for point: Vector3 in points:
			if camera.is_position_behind(point):
				continue
			var screen: Vector2 = camera.unproject_position(point)
			if area.grow(_radius_px).has_point(screen):
				_points.append(screen)
	queue_redraw()


func glow_count() -> int:
	return _points.size()


func _draw() -> void:
	if _radius_px <= 0.0:
		return
	var tint: Color = Color(color.r * strength, color.g * strength, color.b * strength, 1.0)
	var size: Vector2 = Vector2.ONE * _radius_px * 2.0
	for screen: Vector2 in _points:
		draw_texture_rect(_texture, Rect2(screen - size / 2.0, size), false, tint)
