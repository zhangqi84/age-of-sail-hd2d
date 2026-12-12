# 翻页铆扣（UI-15，用户 2026-10-23 选方案 A）：木框凹槽加铆扣，钉在框边正中；透明触点与美术尺寸独立。
# 切图按 2 倍源像素绘制（凹槽 64×36、铆扣 48×28），按设计尺寸线性缩放。C1 第二步起取代皮肤 B 的 #283 程序占位。
class_name FacilityScrollHint
extends Button

const SLOT_SIZE: Vector2 = Vector2(32, 18)
const CLASP_SIZE: Vector2 = Vector2(24, 14)

var _slot: TextureRect
var _clasp: TextureRect


func _init(down: bool = false) -> void:
	focus_mode = Control.FOCUS_NONE
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_slot = _picture()
	_clasp = _picture()
	_clasp.flip_v = down
	hide()


func project(
	art: ArtResolver,
	area: Rect2,
	scale: float,
	available: bool,
	image_center: Vector2 = Vector2.INF
) -> void:
	position = area.position
	size = area.size
	disabled = not available
	_slot.texture = art.resolve(&"ui:hd2d.scroll.frame_slot", &"shared") as Texture2D
	_clasp.texture = (
		art.resolve(
			&"ui:hd2d.scroll.rivet.bright" if available else &"ui:hd2d.scroll.rivet.dim", &"shared"
		)
		as Texture2D
	)
	_slot.size = SLOT_SIZE * scale
	_clasp.size = CLASP_SIZE * scale
	# 热区可向安全区内平移；贴图中心仍钉在原边框，不能跟着热区重排。
	var center: Vector2 = size * 0.5 if image_center == Vector2.INF else image_center - position
	_slot.position = center - _slot.size * 0.5
	_clasp.position = center - _clasp.size * 0.5


func _picture() -> TextureRect:
	var result: TextureRect = TextureRect.new()
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(result)
	return result
