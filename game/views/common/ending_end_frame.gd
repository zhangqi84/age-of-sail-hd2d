## 结-10 末帧：主线名单滚完后停住的游戏标志，标志下一行献词（用户 11-23 定，照定稿末帧）。
## 整块是一个全屏、不拦鼠标的 Control；没有标志贴图时整块不显示。
class_name EndingEndFrame
extends Control

## 1080 设计值：标志框大小、相对画面中心上移量、献词字号、献词离标志框下沿的距离、献词行高。
const LOGO: Vector2 = Vector2(860, 330)
const LIFT: float = 60.0
const LINE_SIZE: int = 28
const LINE_GAP: float = 44.0
const LINE_HEIGHT: float = 48.0

var logo: TextureRect
var line: Label


func _init(ink: Color) -> void:
	name = "EndFrame"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo = TextureRect.new()
	logo.name = "EndLogo"
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)
	line = Label.new()
	line.name = "EndLogoLine"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_color_override(&"font_color", ink)
	add_child(line)
	hide()


## 显示末帧：标志立即出现，献词随 fade（与视图同一套补间，跳过时一步到位）淡入。
func show_frame(texture: Texture2D, text: String, fade: Callable) -> void:
	logo.texture = texture
	line.text = text
	visible = texture != null
	line.modulate.a = 0.0
	fade.call(line, "modulate:a", 1.0, 1.2)


func place(viewport: Vector2, unit: float) -> void:
	position = Vector2.ZERO
	size = viewport
	logo.size = LOGO * unit
	logo.position = ((viewport - logo.size) * 0.5 - Vector2(0, LIFT * unit)).round()
	line.add_theme_font_override(&"font", UiSkinHd.font())
	line.add_theme_font_size_override(&"font_size", TextFit.font_size(LINE_SIZE, unit))
	line.position = Vector2(0.0, roundf(logo.position.y + logo.size.y + LINE_GAP * unit))
	line.size = Vector2(viewport.x, roundf(LINE_HEIGHT * unit))
