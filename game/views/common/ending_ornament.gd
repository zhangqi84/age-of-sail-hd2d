# A4 结局演出的金线花饰（引擎画，不切图）：
#   rule  章题上下的长金线，正中一枚菱形（结-03）；
#   tick  小标题两侧的“—◆—”（结-07 其后、结-10 制作名单栏目名）。
# 只画线，不接输入。
class_name EndingOrnament
extends Control

const GOLD: Color = Color("d8b86a")

var style: StringName = &"rule"
## 1920 设计倍率。
var k: float = 1.0


func _init(kind: StringName = &"rule") -> void:
	style = kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var middle: float = size.y * 0.5
	var width: float = maxf(1.0, 2.0 * k)
	var diamond: Vector2 = Vector2(11.0, 7.0) * k
	if style == &"rule":
		var center: float = size.x * 0.5
		draw_line(Vector2(0, middle), Vector2(center - diamond.x * 1.6, middle), GOLD, width)
		draw_line(Vector2(center + diamond.x * 1.6, middle), Vector2(size.x, middle), GOLD, width)
		_diamond(Vector2(center, middle), diamond)
		return
	# tick：短线—菱形—短线，铺满控件宽度。
	var third: float = size.x / 3.0
	draw_line(Vector2(0, middle), Vector2(third - diamond.x * 0.4, middle), GOLD, width)
	draw_line(Vector2(third * 2.0 + diamond.x * 0.4, middle), Vector2(size.x, middle), GOLD, width)
	_diamond(Vector2(size.x * 0.5, middle), diamond)


func _diamond(center: Vector2, half: Vector2) -> void:
	draw_colored_polygon(
		PackedVector2Array(
			[
				center + Vector2(-half.x, 0),
				center + Vector2(0, -half.y),
				center + Vector2(half.x, 0),
				center + Vector2(0, half.y)
			]
		),
		GOLD
	)
