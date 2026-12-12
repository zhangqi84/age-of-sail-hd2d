# 海上村落夜里的柔光（用户 2026-11-21 晚：不要窗户透出的灯光，照港口夜景那样从高处打一束柔光照亮整个村落）。
# 【重要】夜间光照的调色查找表（LUT）会把 3D 画面最亮处压成偏蓝的灰（约 90,98,109）：3D 里的暖光不管写进
# ALBEDO、EMISSION、透明还是不透明、HDR 倍数多大，夜里都透不出暖色（线 7 11-21 三轮调试图实测）。所以和港口暖光
# （Hd2dSeaPortGlow）一样，柔光画在 3D 之后的 2D 层上。
# 本节点挂在港口光晕节点下：共用它的加色材质（use_parent_material）、同一个 CanvasLayer，昼夜强度随港口光晕的
# modulate（视图按 Hd2dSeaDaylight.night_amount 设，白天为 0）。衰减与港口同一条（Hd2dSeaPortGlow.falloff_gradient：
# inner 以内近乎均匀、往外平滑渐隐），半径按村落大小罩住整簇屋子；颜色比港口淡（暖而不橙，美术 11-22）。
# 代价（与港口一致）：船从村落前面经过时，柔光叠在船上。
class_name Hd2dSeaVillageGlow
extends Control

var color: Color = Color("ffc890")
## 柔光外半径、平台半径（格）与加色强度
var radius_cells: float = 1.4
var inner_cells: float = 0.6
var strength: float = 0.35
var falloff: GradientTexture2D
## 本帧要画的：{rect: Rect2（村落面片的屏幕矩形）, light: Rect2（柔光圈）}
var items: Array[Dictionary] = []


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	use_parent_material = true
	rebuild()


## 参数改了以后重建衰减贴图。
func rebuild() -> void:
	falloff = GradientTexture2D.new()
	falloff.gradient = Hd2dSeaPortGlow.falloff_gradient(inner_cells / maxf(radius_cells, 0.01))
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(0.5, 0.5)
	falloff.fill_to = Vector2(1.0, 0.5)
	falloff.width = 128
	falloff.height = 128


## 公告板面片（QuadMesh，正对镜头、原点在 anchor）四角投到屏幕的外接矩形。
static func screen_rect(camera: Camera3D, anchor: Vector3, mesh: QuadMesh) -> Rect2:
	var basis: Basis = camera.global_transform.basis
	var half: Vector2 = mesh.size / 2.0
	var center: Vector2 = Vector2(mesh.center_offset.x, mesh.center_offset.y)
	var points: Array[Vector2] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var local: Vector2 = center + half * corner
		points.append(camera.unproject_position(anchor + basis.x * local.x + basis.y * local.y))
	var rect: Rect2 = Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		rect = rect.expand(point)
	return rect


## entries：{anchor: Vector3（世界坐标）, mesh: QuadMesh}。镜头背后或柔光圈不在屏幕内的不画。
func update_glow(camera: Camera3D, entries: Array[Dictionary], cell_meters: float) -> void:
	items.clear()
	if camera != null:
		var area: Rect2 = get_viewport_rect()
		var right: Vector3 = camera.global_transform.basis.x
		for entry: Dictionary in entries:
			var anchor: Vector3 = entry["anchor"]
			if camera.is_position_behind(anchor):
				continue
			var mesh: QuadMesh = entry["mesh"]
			var middle: Vector2 = camera.unproject_position(anchor)
			var reach: float = absf(
				camera.unproject_position(anchor + right * radius_cells * cell_meters).x - middle.x
			)
			var light: Rect2 = Rect2(middle - Vector2(reach, reach), Vector2(reach, reach) * 2.0)
			if not area.intersects(light):
				continue
			items.append({"rect": screen_rect(camera, anchor, mesh), "light": light})
	queue_redraw()


func _draw() -> void:
	if falloff == null:
		return
	var tint: Color = Color(color.r * strength, color.g * strength, color.b * strength, 1.0)
	for item: Dictionary in items:
		var light: Rect2 = item["light"]
		draw_texture_rect(falloff, light, false, tint)
