# 验收：无（A4 共用件：按键设置页、帮助页与提示条的键帽；local/a4-mockups/新切图清单.md）
# 键帽不逐个烤字：金底深棕边、下沿厚边的空白键帽由程序画，字由程序排（美术的空白键帽九宫入库后换成切图）。
# 三种画法：图形类（手柄 A/B/X/Y、肩键、鼠标）有切图 keycap.<id> 就画图；十字键四向程序画，
# 按下的那一臂涂深；其余写字——两个字以内画成圆帽，更长的画成圆角长帽。
class_name HdKeycap
extends Control

const FACE: Color = Color8(205, 162, 88)
const EDGE: Color = Color8(92, 58, 30)
const DARK: Color = Color8(70, 42, 22)
const ARM_LINE: Color = Color8(150, 110, 60)
## 十字键的图形键名 → 按下的那一臂（上、下、左、右）；dpad 四臂全涂深（“十字键只有四向”示意）。
const ARMS: Dictionary[String, int] = {
	"dpad_up": 0, "dpad_down": 1, "dpad_left": 2, "dpad_right": 3, "dpad": 4
}
## 字号占键帽高的比例：1920 档键帽 40 时字 24，1280 档仍有 16。
const FONT_RATIO: float = 0.6

var _texture: Texture2D
var _label: String = ""
var _arm: int = -1
var _tall: float = 40.0
var _drop: float = 4.0
var _font_size: int = 24
var _round: bool = false
## 空白键帽切图（美术 a4_cuts，入库后生效）：圆帽整张画，长帽九宫 16、16、16、20。
var _blank_round: Texture2D
var _blank_wide: Texture2D


## id 为图形键名（可空），label 为键帽上的字，height 为键帽面的高（像素，不含下沿厚边）。
static func make(art: ArtResolver, id: String, label: String, height: float) -> HdKeycap:
	var cap: HdKeycap = HdKeycap.new()
	cap.name = "Keycap"
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap._tall = maxf(8.0, roundf(height))
	cap._drop = maxf(2.0, roundf(cap._tall * 0.1))
	cap._label = label
	if ARMS.has(id):
		cap._arm = ARMS[id]
		# 十字键切图（keycap.dpad_up 等，整体是 dpad_all）入库后画图，之前程序画。
		cap._texture = HdWidgets._texture(art, "keycap." + ("dpad_all" if id == "dpad" else id))
	elif not id.is_empty():
		cap._texture = HdWidgets._texture(art, "keycap." + id)
	cap._blank_round = HdWidgets._texture(art, "keycap.blank_round")
	cap._blank_wide = HdWidgets._texture(art, "keycap.blank_wide")
	var wide: float = cap._tall
	if cap._texture != null:
		wide = roundf(
			(cap._tall + cap._drop) * cap._texture.get_width() / cap._texture.get_height()
		)
	elif cap._arm < 0:
		cap._font_size = ceili(cap._tall * FONT_RATIO)
		var ink: float = UiSkinHd.font(true).get_string_size(label, 0, -1, cap._font_size).x
		cap._round = label.length() <= 2
		if not (cap._round and ink < cap._tall * 0.6):
			wide = maxf(cap._tall, ceilf(ink + cap._tall * 0.6))
	cap.custom_minimum_size = Vector2(wide, cap._tall + cap._drop)
	cap.size = cap.custom_minimum_size
	return cap


## 键帽上的字（图形键帽为空）。
func label() -> String:
	return _label if _texture == null and _arm < 0 else ""


## 键帽上的字号（像素）；图形键帽为 0。
func font_size() -> int:
	return _font_size if _texture == null and _arm < 0 else 0


func _draw() -> void:
	var wide: float = custom_minimum_size.x
	if _texture != null:
		draw_texture_rect(_texture, Rect2(0, 0, wide, _tall + _drop), false)
		return
	if _arm < 0 and _draw_blank(wide):
		_draw_label(wide)
		return
	var radius: int = roundi(_tall * 0.5) if _round else maxi(6, roundi(_tall * 0.25))
	var under: StyleBoxFlat = StyleBoxFlat.new()
	under.bg_color = DARK
	under.set_corner_radius_all(radius)
	under.anti_aliasing_size = 0.6
	draw_style_box(under, Rect2(0, _drop, wide, _tall))
	var face: StyleBoxFlat = StyleBoxFlat.new()
	face.bg_color = FACE
	face.border_color = EDGE
	face.set_border_width_all(maxi(1, roundi(_tall * 0.05)))
	face.set_corner_radius_all(radius)
	face.anti_aliasing_size = 0.6
	draw_style_box(face, Rect2(0, 0, wide, _tall))
	if _arm >= 0:
		_draw_cross()
		return
	_draw_label(wide)


## 有空白键帽切图就画切图：单字圆帽整张画，其余用长帽九宫（按键帽高等比缩）。
func _draw_blank(wide: float) -> bool:
	var whole: Rect2 = Rect2(0, 0, wide, _tall + _drop)
	if _blank_round != null and is_equal_approx(wide, _tall):
		draw_texture_rect(_blank_round, whole, false)
		return true
	if _blank_wide == null:
		return false
	var ratio: float = whole.size.y / _blank_wide.get_height()
	var box: StyleBoxTexture = StyleBoxTexture.new()
	box.texture = _blank_wide
	for side: int in 4:
		box.set_texture_margin(side, 20.0 if side == SIDE_BOTTOM else 16.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(ratio, ratio))
	draw_style_box(box, Rect2(Vector2.ZERO, whole.size / ratio))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


func _draw_label(wide: float) -> void:
	var font: Font = UiSkinHd.font(true)
	var ink: Vector2 = font.get_string_size(_label, 0, -1, _font_size)
	var ascent: float = font.get_ascent(_font_size)
	var descent: float = font.get_descent(_font_size)
	var base: float = roundf((_tall - ascent - descent) * 0.5 + ascent)
	draw_string(font, Vector2(roundf((wide - ink.x) * 0.5), base), _label, 0, -1, _font_size, DARK)


## 十字只描边，按下的那一臂整臂涂深，四个方向一眼能分。
func _draw_cross() -> void:
	var c: float = _tall * 0.5
	var a: float = roundf(_tall * 0.38)
	var t: float = maxf(3.0, roundf(_tall * 0.14))
	var line: float = maxf(1.0, roundf(_tall * 0.05))
	draw_rect(Rect2(c - t, c - a, t * 2, a * 2), ARM_LINE, false, line)
	draw_rect(Rect2(c - a, c - t, a * 2, t * 2), ARM_LINE, false, line)
	draw_rect(Rect2(c - t + line, c - t + line, (t - line) * 2, (t - line) * 2), FACE)
	var arms: Array[Rect2] = [
		Rect2(c - t, c - a, t * 2, a - t),
		Rect2(c - t, c + t, t * 2, a - t),
		Rect2(c - a, c - t, a - t, t * 2),
		Rect2(c + t, c - t, a - t, t * 2),
	]
	for index: int in arms.size():
		if _arm == index or _arm == 4:
			draw_rect(arms[index], DARK)
