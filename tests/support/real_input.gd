# C2（规划 2026-11-10）：鼠标类用例走真实点击路径的共用帮手。
# 事件经视口 push_input 分发，先后经过各节点 _input（如 FrameScrollController 截取列表点击）、
# GUI 拾取与 _unhandled_input，和玩家实际点击同一路径；不直接 emit pressed（RC-279 的教训）。
class_name RealInput
extends RefCounted


## 指针移到 at（全局坐标）；等两帧让悬停、mouse_entered 生效。
static func move(tree: SceneTree, viewport: Viewport, at: Vector2) -> void:
	# GUT 的输出面板不是游戏界面，却会压在直接挂到场景树的控件上抢走点击。
	var gut_layer: CanvasLayer = tree.root.get_node_or_null(^"GutRunner/GutLayer") as CanvasLayer
	if gut_layer != null:
		gut_layer.visible = false
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	viewport.push_input(motion)
	await tree.process_frame
	await tree.process_frame


## 在 at 处先移过去再按下、松开（左键默认）；每步之间等一帧。
static func click(
	tree: SceneTree, viewport: Viewport, at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT
) -> void:
	await move(tree, viewport, at)
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		event.button_mask = (1 << (button - 1)) if down else 0
		event.position = at
		event.global_position = at
		viewport.push_input(event)
		await tree.process_frame
	await tree.process_frame


## 点控件正中；控件不可见时直接返回假，交给用例断言。
static func click_control(tree: SceneTree, target: Control) -> bool:
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		return false
	await click(tree, target.get_viewport(), target.get_global_rect().get_center())
	return true


## 迁移存量“直接发 pressed”用：等两帧布局，断言按钮看得见、没禁用、落点没被别的控件或它里面的子按钮截走，
## 再真实点它。spot 是落点在按钮矩形里的比例，默认正中。
static func press(test: GutTest, target: BaseButton, spot: Vector2 = Vector2(0.5, 0.5)) -> void:
	var tree: SceneTree = test.get_tree()
	await tree.process_frame
	await tree.process_frame
	var shown: bool = is_instance_valid(target) and target.is_visible_in_tree()
	test.assert_true(shown, "要点的按钮看得见")
	if not shown:
		return
	test.assert_false(target.disabled, "要点的按钮没禁用：%s" % target.name)
	var viewport: Viewport = target.get_viewport()
	var area: Rect2 = target.get_global_rect()
	var at: Vector2 = area.position + area.size * spot
	var top: Control = await hovered(tree, viewport, at)
	var inside: bool = top != null and not top is BaseButton and target.is_ancestor_of(top)
	var hit: bool = top == target or inside
	test.assert_true(hit, "点 %s 落在它身上，实为 %s" % [target.name, top])
	await click(tree, viewport, at)


## 指针当前停在哪个控件上（全局坐标 at）；用来断言点击会落到谁身上。
static func hovered(tree: SceneTree, viewport: Viewport, at: Vector2) -> Control:
	await move(tree, viewport, at)
	return viewport.gui_get_hovered_control()


## 滚轮一格（up 为真向上）。
static func wheel(tree: SceneTree, viewport: Viewport, at: Vector2, up: bool) -> void:
	await click(tree, viewport, at, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN)


## 在已显示的数字框中全选后键入，逐键等待 SpinBox 的延迟回填。
static func type_digits(box: SpinBox, digits: String) -> void:
	NameText.focus(box.get_line_edit(), true)
	for digit: String in digits:
		var code: int = digit.unicode_at(0)
		for pressed: bool in [true, false]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = code as Key
			event.physical_keycode = code as Key
			event.unicode = code if pressed else 0
			event.pressed = pressed
			box.get_viewport().push_input(event)
			await box.get_tree().process_frame
