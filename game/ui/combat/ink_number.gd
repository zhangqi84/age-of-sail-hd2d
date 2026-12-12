# 徽章里的数字（DEC-DUEL-CARDS §9，用户 2026-11-03）：按字形墨迹包围盒居中，不按 Label 行框。
# 墨迹中心对准“控件中心 + center_offset”；center_offset 用来对准徽章切图的实际圆心（切图不对称时由美术给出）。
# 一位数、两位数都按墨迹居中；描边向四周等宽扩展，不影响中心。
class_name InkNumber
extends Control

var text: String = "":
	set(value):
		text = value
		_fit_medal()
		queue_redraw()
var font: Font
var font_size: int = 24:
	set(value):
		font_size = value
		queue_redraw()
var color: Color = Color.WHITE
var outline_size: int = 0
var outline_color: Color = Color.BLACK
## 设计像素，已乘界面倍率前的值由调用方换算。
var center_offset: Vector2 = Vector2.ZERO
## 写在圆章（ui:hd2d.duel_hud.medal）里时的圆章直径（像素）；>0 时字号随位数自动定（_fit_medal）。
var medal_diameter: float = 0.0:
	set(value):
		medal_diameter = value
		_fit_medal()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 按徽章内芯半径 r（像素）定字号（美术 11-03 规则）：一位数墨迹高约 1.15r，两位数约 0.95r，
## 三位数或“9×2”约 0.6r；墨迹（含描边）宽超过 1.5r 时整体缩到 1.5r。
func fit_radius(radius: float) -> void:
	if font == null or text.is_empty() or radius <= 0.0:
		return
	font_size = size_for_radius(font, text, radius, outline_size)


## 圆章字号（美术 #976）：一两位 0.42 × 直径，三位及以上 0.33 × 直径。
static func medal_points(value: String, diameter: float) -> int:
	return maxi(1, floori(diameter * (0.42 if value.length() <= 2 else 0.33)))


func _fit_medal() -> void:
	if medal_diameter > 0.0 and not text.is_empty():
		font_size = medal_points(text, medal_diameter)


static func size_for_radius(source: Font, value: String, radius: float, outline: int = 0) -> int:
	var probe: int = 100
	var ink: Rect2 = ink_rect(source, probe, value)
	if ink.size.y <= 0.0:
		return maxi(1, roundi(radius))
	var ratio: float = 1.15 if value.length() == 1 else (0.95 if value.length() == 2 else 0.6)
	var points: float = probe * radius * ratio / ink.size.y
	var width: float = ink.size.x * points / probe + outline * 2.0
	if width > radius * 1.5:
		points *= radius * 1.5 / width
	return maxi(1, floori(points))


func _draw() -> void:
	if text.is_empty() or font == null:
		return
	var ink: Rect2 = ink_rect(font, font_size, text)
	var origin: Vector2 = size * 0.5 + center_offset - ink.get_center()
	if outline_size > 0:
		draw_string_outline(
			font,
			origin,
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			outline_size,
			outline_color
		)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## 字串的墨迹包围盒，坐标相对基线起笔点（y 向下为正）。取不到字形时退回字体行框。
static func ink_rect(source: Font, points: int, value: String) -> Rect2:
	var server: TextServer = TextServerManager.get_primary_interface()
	var line: TextLine = TextLine.new()
	line.add_string(value, source, points)
	var glyphs: Array[Dictionary] = server.shaped_text_get_glyphs(line.get_rid())
	var pen: float = 0.0
	var result: Rect2 = Rect2()
	var found: bool = false
	for glyph: Dictionary in glyphs:
		var font_rid: RID = glyph.get("font_rid", RID())
		var index: int = glyph.get("index", 0)
		var glyph_size: int = glyph.get("font_size", points)
		var shift: Vector2 = glyph.get("offset", Vector2.ZERO)
		var advance: float = glyph.get("advance", 0.0)
		if font_rid.is_valid():
			var key: Vector2i = Vector2i(glyph_size, 0)
			server.font_render_glyph(font_rid, key, index)
			var box: Vector2 = server.font_get_glyph_size(font_rid, key, index)
			if box.x > 0.0 and box.y > 0.0:
				var corner: Vector2 = server.font_get_glyph_offset(font_rid, key, index)
				var rect: Rect2 = Rect2(Vector2(pen, 0.0) + shift + corner, box)
				result = rect if not found else result.merge(rect)
				found = true
		pen += advance
	if not found:
		var box: Vector2 = source.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
		return Rect2(Vector2(0.0, -source.get_ascent(points)), box)
	return result
