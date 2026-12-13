# 鼠标按下当帧下沉，松开、移出或隐藏立即还原。只改画布绘制，不移动布局和命中矩形。
class_name MenuPress
extends RefCounted

const DOWN: StringName = &"menu_depressed"


static func watch(button: BaseButton) -> void:
	if button.button_down.is_connected(begin.bind(button)):
		return
	button.button_down.connect(begin.bind(button))
	button.button_up.connect(end.bind(button))
	button.mouse_exited.connect(end.bind(button))


static func begin(button: BaseButton) -> void:
	if not is_instance_valid(button) or button.disabled or button.has_meta(DOWN):
		return
	button.set_meta(DOWN, true)
	button.visibility_changed.connect(end.bind(button), CONNECT_ONE_SHOT)
	var transform: Transform2D = button.get_transform()
	var inset: Vector2 = Vector2(minf(3.0, button.size.x * 0.025), minf(2.0, button.size.y * 0.04))
	transform = transform.translated_local(
		inset + Vector2.DOWN * clampf(3.0 * UiScale.factor, 2, 5)
	)
	transform = transform.scaled_local(Vector2.ONE - 2 * inset / button.size.max(Vector2.ONE))
	var rid: RID = button.get_canvas_item()
	RenderingServer.canvas_item_set_transform(rid, transform)
	RenderingServer.canvas_item_set_self_modulate(
		rid, button.self_modulate * Color(0.8, 0.76, 0.67)
	)


static func end(button: BaseButton) -> void:
	if not is_instance_valid(button) or not button.has_meta(DOWN):
		return
	button.remove_meta(DOWN)
	var restore: Callable = end.bind(button)
	if button.visibility_changed.is_connected(restore):
		button.visibility_changed.disconnect(restore)
	var rid: RID = button.get_canvas_item()
	RenderingServer.canvas_item_set_transform(rid, button.get_transform())
	RenderingServer.canvas_item_set_self_modulate(rid, button.self_modulate)
