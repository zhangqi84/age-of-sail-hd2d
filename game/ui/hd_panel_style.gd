# HD-2D 皮肤面板：细金线框（用户 2026-11-02 定方案乙：“木纹边框显得有点宽，在所有画面里都稍微有一点抢戏”）。
# 2 像素黄铜线，外加 1 像素深色描边与一圈内暗线，圆角 6，半透明深底，不画木纹与四角铆钉。
# 尺寸按 1920 像素写（local/sea-sidebar/common.css 的 .goldline）。
# frame 只用来取内容边距：各画面的文字内边距沿用原九宫格边框宽度，换框不挪版式。
class_name HdPanelStyle
extends StyleBox

const FILL: Color = Color(22 / 255.0, 18 / 255.0, 14 / 255.0, 0.78)
## 对话框底：不透明（用户 2026-11-08：立绘只画到腰，半透明对话框会透出立绘的截断边）。
const OPAQUE: Color = Color(22 / 255.0, 18 / 255.0, 14 / 255.0, 1.0)
const BRASS: Color = Color("b8893c")
const OUTLINE: Color = Color("2a1a0a")
const INNER: Color = Color("3a2610")
## 1920 像素：黄铜线宽与圆角。
const LINE: float = 2.0
const RADIUS: float = 6.0

var frame: StyleBoxTexture
## 1920 像素到当前像素的换算；由 UiSkinHd.panel 按当前界面倍率给。
var k: float = 1.0
## 底色：菜单等面板半透明 FILL，对话框 OPAQUE。
var fill: Color = FILL
var _boxes: Array[StyleBoxFlat] = []


## 脚本字段不随 duplicate() 复制，改边距前用它取副本。
func copy() -> HdPanelStyle:
	var result: HdPanelStyle = HdPanelStyle.new()
	result.frame = frame
	result.k = k
	result.fill = fill
	for side: int in 4:
		result.set_content_margin(side, get_content_margin(side))
	return result


## 三层：外描边、黄铜线加底色、内暗线。线宽按倍率取整，至少 1 像素。
func boxes() -> Array[StyleBoxFlat]:
	if not _boxes.is_empty():
		return _boxes
	var line: int = maxi(1, roundi(LINE * k))
	var radius: int = maxi(1, roundi(RADIUS * k))
	var outline: StyleBoxFlat = _flat(Color(0, 0, 0, 0), OUTLINE, 1, radius + 1)
	outline.set_expand_margin_all(1)
	var body: StyleBoxFlat = _flat(fill, BRASS, line, radius)
	var inner: StyleBoxFlat = _flat(Color(0, 0, 0, 0), INNER, 1, maxi(0, radius - line))
	inner.set_expand_margin_all(-line)
	_boxes = [outline, body, inner]
	return _boxes


static func _flat(fill: Color, edge: Color, width: int, radius: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.draw_center = fill.a > 0.0
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	return box


func _draw(canvas: RID, area: Rect2) -> void:
	for box: StyleBoxFlat in boxes():
		box.draw(canvas, area)
