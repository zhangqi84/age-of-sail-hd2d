# #265 用户审定 A：使用#282正式九宫格和静态金箭头，不再临时调色或绘制替代图形。
class_name MenuSelectionStyle
extends StyleBox

var frame: StyleBoxTexture
var arrow: Texture2D
var arrow_size: Vector2
# 保留兼容紧凑布局复制字段；正式选中框始终覆盖整格。
var frame_inset: float
var suppress_when_focused: bool = false
## 可视选中框与44pt点击热区分离；0沿用整格绘制。
var visual_height: float = 0.0
## 仅设施确认稿把箭头移入框内；通用R4菜单维持框外。
var arrow_inside: bool = false
var arrow_inset: float = 0.0
## HD-2D 皮肤（ui-hd2d.md §1.3、§4）：箭头指向左，放在选中条右端外侧，箭尖压进条内 arrow_inset。
var arrow_right: bool = false
## #424 用户验收：HD 选中箭头改为与选中条同色的小三角（透明则仍画箭头贴图）；描边取条的边框色。
var triangle_fill: Color = Color.TRANSPARENT
var triangle_edge: Color = Color.TRANSPARENT
## 小三角尖朝外（海上主命令指向右侧子菜单）；默认尖朝左指向选中条。
var triangle_outward: bool = false


func _init(texture_frame: StyleBoxTexture = null, arrow_texture: Texture2D = null) -> void:
	frame = texture_frame
	arrow = arrow_texture
	# 必须继承StyleBox：StyleBoxFlat的原生draw会绕过脚本_draw，丢掉箭头与九宫格。
	arrow_size = UiScale.size(16, 16)
	frame_inset = 0.0
	set_content_margin(SIDE_LEFT, UiScale.px(32))
	set_content_margin(SIDE_RIGHT, UiScale.px(16))
	set_content_margin(SIDE_TOP, UiScale.px(12))
	set_content_margin(SIDE_BOTTOM, UiScale.px(12))


func _draw(canvas: RID, area: Rect2) -> void:
	var owner: CanvasItem = get_current_item_drawn()
	if owner is BaseButton:
		var button: BaseButton = owner as BaseButton
		if button.disabled or (suppress_when_focused and button.has_focus()):
			return
	if visual_height > 0.0 and area.size.y > visual_height:
		area.position.y += (area.size.y - visual_height) * 0.5
		area.size.y = visual_height
	if frame != null:
		_draw_frame(canvas, area)
	if arrow != null or triangle_fill.a > 0.0:
		# 设施箭头放在框内，其余菜单沿用框外位置；两者均在可视框内垂直居中。
		var x: float = area.position.x - arrow_size.x - UiScale.px(4)
		if arrow_right:
			x = area.end.x - arrow_inset
		elif arrow_inside:
			x = area.position.x + arrow_inset
		_draw_arrow(canvas, Rect2(Vector2(x, area.get_center().y - arrow_size.y * 0.5), arrow_size))


func _draw_frame(canvas: RID, area: Rect2) -> void:
	frame.draw(canvas, area)


func _draw_arrow(canvas: RID, area: Rect2) -> void:
	if triangle_fill.a <= 0.0:
		arrow.draw_rect(canvas, area, false)
		return
	# 默认尖朝左，指向选中条；triangle_outward 时尖朝右。
	var tip: float = area.end.x if triangle_outward else area.position.x
	var base: float = area.position.x if triangle_outward else area.end.x
	var points: PackedVector2Array = [
		Vector2(tip, area.get_center().y),
		Vector2(base, area.position.y),
		Vector2(base, area.end.y),
	]
	RenderingServer.canvas_item_add_polygon(canvas, points, [triangle_fill])
	if triangle_edge.a > 0.0:
		var outline: PackedVector2Array = points.duplicate()
		outline.append(points[0])
		RenderingServer.canvas_item_add_polyline(
			canvas, outline, [triangle_edge], maxf(1.0, UiScale.px(1)), true
		)
