# 背靠船舷警示（定稿 B/12）：你被逼到船舷时，屏幕左缘（你身后的船舷那一侧）一条红光慢慢明暗起伏。
# 只是提示，不挡点击；原因由状态条第二行写明（“背靠船舷，不能退”）。
class_name HdDuelDeckRailGlow
extends TextureRect

const RED: Color = Color("e0201a")
## 设计像素（1920 下）的红光宽度。
const WIDTH: float = 150.0
## 一次明暗起伏的秒数、最暗与最亮的不透明度。
const PERIOD: float = 1.6
const LOW: float = 0.7
const HIGH: float = 1.0

var _time: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	var gradient: Gradient = Gradient.new()
	# 贴边一段实红，再渐隐到透明（定稿 B/12 是一眼能看见的一道红光，主导 11-20）。
	gradient.set_color(0, Color(RED, 1.0))
	gradient.set_color(1, Color(RED, 0.0))
	gradient.add_point(0.25, Color(RED, 0.85))
	var fill: GradientTexture2D = GradientTexture2D.new()
	fill.gradient = gradient
	fill.width = 64
	fill.height = 4
	texture = fill
	hide()


## 贴屏幕左缘、整屏高（area 为牌桌大小）。
func place(area: Vector2, k: float) -> void:
	position = Vector2.ZERO
	size = Vector2(WIDTH * k, area.y)


func _process(delta: float) -> void:
	if not visible:
		return
	_time = fmod(_time + delta, PERIOD)
	var wave: float = 0.5 - 0.5 * cos(_time / PERIOD * TAU)
	modulate.a = lerpf(LOW, HIGH, wave)
