# 验收：无（RC-367 开船掉帧）
# 避让矩形（玩家舰队的屏幕框）变了要不要重排：开船时框逐帧在动，菜单与对白框每次整块重排要 10～20 毫秒。
# 面板不在场时只记值，打开时本来就会按最新的框排一次；在场时离上次排版用的框差不到 THRESHOLD 像素不重排。
class_name AvoidRectGate
extends RefCounted

const THRESHOLD: float = 4.0
const META: StringName = &"avoid_rect_laid"


## panel 为要重排的面板，value 为新的避让框；返回是否要重排。
static func due(panel: Control, value: Rect2) -> bool:
	if not is_instance_valid(panel):
		return false
	if panel.visible and panel.has_meta(META):
		var laid: Rect2 = panel.get_meta(META)
		if laid.has_area() == value.has_area() and _near(laid, value):
			return false
	panel.set_meta(META, value)
	return panel.visible


static func _near(a: Rect2, b: Rect2) -> bool:
	var start: Vector2 = (a.position - b.position).abs()
	var end: Vector2 = (a.end - b.end).abs()
	return maxf(maxf(start.x, start.y), maxf(end.x, end.y)) < THRESHOLD
