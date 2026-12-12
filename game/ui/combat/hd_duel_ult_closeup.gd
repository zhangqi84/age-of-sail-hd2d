# 奥义特写（docs/art/hd2d-duel-clash.md C13；美术 #990 art_source/ui/hd2d/duel_cards/README.md“奥义特写”）：
# duel_ult.<人物> 铺满全屏（等比裁切），上下黑边按 safe_zones.json 的 bars；
# “奥义”小字与招名金色大字整组排进该人物的安全区：大字按区宽缩放（最大 150 设计号），小字在大字左上方，整组垂直居中。
# 约 1.5 秒（随演出速度缩放）；速度为 0 时不播。
class_name HdDuelUltCloseup
extends Control

const SAFE_FILE: String = "res://content/art/shared/ui_hd2d/duel_ult/safe_zones.json"
const DESIGN: Vector2 = Vector2(1920, 1080)
const DEFAULT_SAFE: Rect2 = Rect2(0.03, 0.26, 0.39, 0.4)
const DEFAULT_BARS: float = 0.0833
## 设计号：大字最大 150、小字 46；小字比大字右缩 40、两行间距 12（按大字号同比缩放）。
const NAME_POINTS: float = 150.0
const TITLE_POINTS: float = 46.0
const TITLE_INDENT: float = 40.0
## 负值：字身上下留白较大，两行要往里收才贴近效果图 b6。
const LINE_GAP: float = -28.0
## “奥  义”字距（相对小字号）。
const TITLE_SPACING: float = 0.6
## 描边宽（相对字号，Label 的 outline_size 是两侧合计）。
const OUTLINE_RATIO: float = 0.16
const NAME_INK: Color = Color("f3d27a")
const NAME_OUTLINE: Color = Color("3e2410")
const TITLE_INK: Color = Color("f6e2a8")
const DURATION: float = 1.5
const FADE_IN: float = 0.15
const FADE_OUT: float = 0.25
## 招名金色渐变：上浅下深，只染字身，描边（深棕）不动。
const GOLD_SHADER: String = """
shader_type canvas_item;
uniform vec4 top_color : source_color = vec4(1.0, 0.96, 0.78, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.80, 0.55, 0.18, 1.0);
uniform float height = 150.0;
varying float local_y;
void vertex() {
	local_y = VERTEX.y;
}
void fragment() {
	vec4 base = COLOR;
	if (base.r > 0.5) {
		float t = clamp(local_y / max(height, 1.0), 0.0, 1.0);
		base.rgb = mix(top_color.rgb, bottom_color.rgb, t);
	}
	COLOR = base;
}
"""

static var _zones: Dictionary = {}
static var _zones_loaded: bool = false

var art: ArtResolver
var picture: TextureRect
var bars: Array[ColorRect] = []
var title: Label
var move_name: Label
var person: StringName = &""


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(picture)
	for index: int in 2:
		var bar: ColorRect = ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
		bars.append(bar)
	title = _label(TITLE_INK)
	move_name = _label(NAME_INK)
	var gold: ShaderMaterial = ShaderMaterial.new()
	gold.shader = Shader.new()
	gold.shader.code = GOLD_SHADER
	move_name.material = gold
	hide()


## 摆出一帧特写（不播动画）：person 为特写键（joao、catalina…），heading 为“奥义”，text 为招名。
func show_frame(key: StringName, heading: String, text: String) -> void:
	person = key
	picture.texture = UiSkinHd.icon(art, String(key), "duel_ult") if art != null else null
	title.text = heading
	move_name.text = text
	modulate = Color.WHITE
	show()
	layout()


## 播一段特写：淡入、停留、淡出，共约 DURATION ÷ speed 秒。
func play(key: StringName, heading: String, text: String, speed: float) -> void:
	if speed <= 0.0 or not is_inside_tree():
		return
	show_frame(key, heading, text)
	modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(self, ^"modulate:a", 1.0, FADE_IN / speed)
	tween.tween_interval((DURATION - FADE_IN - FADE_OUT) / speed)
	tween.tween_property(self, ^"modulate:a", 0.0, FADE_OUT / speed)
	await tween.finished
	hide()


func layout() -> void:
	var screen: Vector2 = size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	var zone: Dictionary = safe_zone(person)
	var bar_ratio: float = zone.get("bars", DEFAULT_BARS)
	var bar_height: float = screen.y * bar_ratio
	bars[0].position = Vector2.ZERO
	bars[0].size = Vector2(screen.x, bar_height)
	bars[1].position = Vector2(0, screen.y - bar_height)
	bars[1].size = Vector2(screen.x, bar_height)
	# 等比铺满裁切后，安全区（相对画面）换算到屏幕。
	var zoom: float = maxf(screen.x / DESIGN.x, screen.y / DESIGN.y)
	var shown: Vector2 = DESIGN * zoom
	var origin: Vector2 = (screen - shown) * 0.5
	var area: Rect2 = zone.get("safe", DEFAULT_SAFE)
	var safe: Rect2 = Rect2(origin + area.position * shown, area.size * shown)
	# 规划 C3：窄窗（如 4:3）裁掉画面两侧时安全区会落到窗口外，收进窗口里再排字；16:9 下不变。
	safe = safe.intersection(Rect2(Vector2.ZERO, screen))
	var font: Font = UiSkinHd.serif(true)
	var points: float = NAME_POINTS * zoom
	var width: float = (
		font.get_string_size(move_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(points)).x
	)
	if width > safe.size.x and width > 0.0:
		points *= safe.size.x / width
	# 取整往下，免得四舍五入后字宽冒出安全区。
	points = floorf(points)
	var ratio: float = points / NAME_POINTS
	var spaced: FontVariation = FontVariation.new()
	spaced.base_font = font
	spaced.spacing_glyph = roundi(TITLE_POINTS * ratio * TITLE_SPACING)
	_style(title, spaced, TITLE_POINTS * ratio)
	_style(move_name, font, points)
	var title_height: float = font.get_height(roundi(TITLE_POINTS * ratio))
	var name_height: float = font.get_height(roundi(points))
	var top: float = (
		safe.position.y + (safe.size.y - title_height - name_height - LINE_GAP * ratio) * 0.5
	)
	title.position = Vector2(safe.position.x + TITLE_INDENT * ratio, top)
	title.size = Vector2(safe.size.x, title_height)
	move_name.position = Vector2(safe.position.x, top + title_height + LINE_GAP * ratio)
	move_name.size = Vector2(safe.size.x, name_height)
	(move_name.material as ShaderMaterial).set_shader_parameter(&"height", name_height)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible:
		layout()


## 该人物的安全区与黑边：{"safe": Rect2（相对画面）, "bars": 相对画面高}；缺数据给缺省。
static func safe_zone(key: StringName) -> Dictionary:
	if not _zones_loaded:
		_zones_loaded = true
		var parsed: Variant = JSON.parse_string(PackFiles.read_text(SAFE_FILE))
		if parsed is Dictionary:
			_zones = parsed
	var fallback: Dictionary = {"safe": DEFAULT_SAFE, "bars": DEFAULT_BARS}
	var entry: Dictionary = _zones.get(String(key), {})
	var values: Array = entry.get("safe", [])
	if values.size() != 4:
		return fallback
	var x0: float = values[0]
	var y0: float = values[1]
	var x1: float = values[2]
	var y1: float = values[3]
	var bar: float = entry.get("bars", DEFAULT_BARS)
	return {"safe": Rect2(x0, y0, x1 - x0, y1 - y0), "bars": bar}


func _label(ink: Color) -> Label:
	var result: Label = Label.new()
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_color_override(&"font_color", ink)
	result.add_theme_color_override(&"font_outline_color", NAME_OUTLINE)
	result.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	add_child(result)
	return result


func _style(label: Label, font: Font, points: float) -> void:
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", maxi(1, roundi(points)))
	label.add_theme_constant_override(&"outline_size", maxi(1, roundi(points * OUTLINE_RATIO)))
	label.add_theme_constant_override(&"shadow_offset_x", roundi(points * 0.03))
	label.add_theme_constant_override(&"shadow_offset_y", roundi(points * 0.03))
