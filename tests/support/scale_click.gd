# RC-420：按下 → 界面倍率通知（UiScale.announce）→ 松开 的共用帮手。
# 各屏收到 announce 会重排，重建型的屏会换掉按钮实例；按下与松开之间换掉就吞了这次点击（#1662 同类）。
# 修后 announce 在指针按着时推迟到松开后那一帧。各屏用例用它点一次，断言这次点击照样生效。
class_name ScaleClick
extends RefCounted


## 移到 target 正中按下左键；按着时发一次 announce（percent 非 0 时先把用户倍率改成该百分比，
## 模拟倍率真的变了），再松开。事件经视口 push_input，与 RealInput 同一路径。
## push_input 不进 Input 单例，按着期间用探针代替系统鼠标与窗口焦点状态；结束时还原探针与倍率。
static func press_through_announce(test: GutTest, target: BaseButton, percent: int = 0) -> void:
	var tree: SceneTree = test.get_tree()
	await tree.process_frame
	await tree.process_frame
	var shown: bool = is_instance_valid(target) and target.is_visible_in_tree()
	test.assert_true(shown, "要点的按钮看得见")
	if not shown:
		return
	var viewport: Viewport = target.get_viewport()
	var at: Vector2 = target.get_global_rect().get_center()
	var top: Control = await RealInput.hovered(tree, viewport, at)
	var inside: bool = top != null and not top is BaseButton and target.is_ancestor_of(top)
	var hit: bool = top == target or inside
	test.assert_true(hit, "按下落在 %s 身上，实为 %s" % [target.name, top])
	var probe: Callable = UiScale.held_probe
	var focus: Callable = UiScale.focus_probe
	var user: float = UiScale.user_factor
	var held: Array[bool] = [true]
	UiScale.held_probe = func() -> bool: return held[0]
	UiScale.focus_probe = func() -> bool: return true
	_button(viewport, at, true)
	await tree.process_frame
	if percent != 0:
		UiScale.user_factor = percent / 100.0
		UiScale.factor = UiScale.viewport_factor * UiScale.user_factor
	UiScale.announce()
	await tree.process_frame
	held[0] = false
	_button(viewport, at, false)
	await tree.process_frame
	await tree.process_frame
	UiScale.held_probe = probe
	UiScale.focus_probe = focus
	if percent != 0:
		UiScale.user_factor = user
		UiScale.factor = UiScale.viewport_factor * user
		UiScale.announce()
		await tree.process_frame


static func _button(viewport: Viewport, at: Vector2, down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = at
	event.global_position = at
	viewport.push_input(event)
