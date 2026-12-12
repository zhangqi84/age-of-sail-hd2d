# 横向平铺的条带：切图按控件高度等比缩放，再沿横向重复铺满（单挑血条的金段与红色残影，美术 #976）。
# edge_width > 0 时在 edge_at_end 指定的一端画一道亮线（血条金段末端，README“3px 亮线 #FFF4C8”）。
class_name HdTiledStrip
extends Control

var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()
var edge_color: Color = Color("fff4c8")
## 亮线宽（像素，已按界面倍率换算）；0 不画。
var edge_width: float = 0.0
## 亮线画在右端（我方血条的扣血端）；false 画在左端（对手镜像）。
var edge_at_end: bool = true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if texture == null or size.x <= 0.0 or size.y <= 0.0 or texture.get_height() <= 0:
		return
	var scale_y: float = size.y / texture.get_height()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(scale_y, scale_y))
	draw_texture_rect(
		texture, Rect2(Vector2.ZERO, Vector2(size.x / scale_y, texture.get_height())), true
	)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if edge_width > 0.0:
		var x: float = size.x - edge_width if edge_at_end else 0.0
		draw_rect(Rect2(x, 0.0, minf(edge_width, size.x), size.y), edge_color)
