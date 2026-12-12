# 载入提示（丙级系统框，用户 2026-11-03 定稿“甲 金线深底”，效果图 local/notice-cards/c/c_a_2_loading.png）：
# 画面正中一枚转动的罗盘（compass.dial + compass.needle，同海上舰队栏），下面一句宋体字；
# 背后整屏压暗（DIM），亮的港口地面上也看得清。
# 原来是左上角一行裸字。文字照旧由宿主写 text、show/hide；本控件只管样子与指针转动。
class_name LoadingCard
extends Label

## 1920 像素：罗盘直径、罗盘与文字的间距、字号。
const DIAL: float = 240.0
const GAP: float = 36.0
const FONT_SIZE: float = 40.0
## 整屏压暗的不透明度。
const DIM: float = 0.6
## 指针转一圈的秒数。
const TURN: float = 2.4

var dim: ColorRect
var dial: TextureRect
var needle: TextureRect


func _init() -> void:
	name = "Loading"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	dim = ColorRect.new()
	dim.color = Color(0, 0, 0, DIM)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.show_behind_parent = true
	dim.hide()
	add_child(dim)
	dial = _part()
	needle = _part()


func set_art(art: ArtResolver) -> void:
	if art == null:
		return
	dial.texture = UiSkinHd.texture(art, "compass.dial")
	needle.texture = UiSkinHd.texture(art, "compass.needle")
	add_theme_font_override(&"font", UiSkinHd.serif(true))


## 罗盘居中放在 safe 正中偏上，文字在它下面一整行宽。
func place(safe: Rect2) -> void:
	var k: float = UiScale.factor / 1.5
	var side: float = DIAL * k
	var line: float = ceilf(FONT_SIZE * k * 1.6)
	add_theme_font_size_override(&"font_size", ceili(FONT_SIZE * k))
	var top: float = safe.get_center().y - (side + GAP * k + line) * 0.5
	size = Vector2(safe.size.x, line)
	position = Vector2(safe.position.x, top + side + GAP * k)
	for part: TextureRect in [dial, needle]:
		part.size = Vector2.ONE * side
		part.position = Vector2((size.x - side) * 0.5, -side - GAP * k)
		part.pivot_offset = Vector2.ONE * side * 0.5
	var view: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else safe.end
	dim.position = -position
	dim.size = view
	dim.visible = true
	var shown: bool = dial.texture != null
	dial.visible = shown
	needle.visible = shown


## 显示，并把压暗、罗盘和字当帧交给渲染服务器：控件自己的绘制要到帧末才提交，紧接着 force_draw 再冻结时
## 画面上会缺这些（RC-369 实拍）。下一帧控件照常重画，覆盖这里提交的内容。
func show_now() -> void:
	show()
	_submit_rect(dim)
	for part: TextureRect in [dial, needle]:
		if part.texture != null and part.visible:
			var item: RID = part.get_canvas_item()
			RenderingServer.canvas_item_clear(item)
			RenderingServer.canvas_item_add_texture_rect(
				item, Rect2(Vector2.ZERO, part.size), part.texture.get_rid()
			)
	var canvas: RID = get_canvas_item()
	RenderingServer.canvas_item_clear(canvas)
	var font: Font = get_theme_font(&"font")
	var px: int = get_theme_font_size(&"font_size")
	var ascent: float = font.get_ascent(px)
	var base: float = (size.y - font.get_height(px)) * 0.5 + ascent
	var center: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER
	var shift: Vector2 = Vector2(
		get_theme_constant(&"shadow_offset_x"), get_theme_constant(&"shadow_offset_y")
	)
	var shadow: Color = get_theme_color(&"font_shadow_color")
	var origin: Vector2 = Vector2(0, base)
	font.draw_string(canvas, origin + shift, text, center, size.x, px, shadow)
	font.draw_string(canvas, origin, text, center, size.x, px, get_theme_color(&"font_color"))


func _submit_rect(rect: ColorRect) -> void:
	var item: RID = rect.get_canvas_item()
	RenderingServer.canvas_item_clear(item)
	if rect.visible:
		RenderingServer.canvas_item_add_rect(item, Rect2(Vector2.ZERO, rect.size), rect.color)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		turn()


## 指针角度按时钟走：冻结期间 LoadingPulse 补画的帧与平时的帧连得上，不跳。
## 控件的变换到自己重绘时才提交，冻结中等不到，所以直接交给渲染服务器（首次录像里指针停着不动）。
func turn() -> void:
	needle.rotation = fmod(Time.get_ticks_msec() / 1000.0 / TURN, 1.0) * TAU
	RenderingServer.canvas_item_set_transform(needle.get_canvas_item(), needle.get_transform())


func _part() -> TextureRect:
	var part: TextureRect = TextureRect.new()
	part.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	part.hide()
	add_child(part)
	return part
