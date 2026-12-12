# 验收：无（RC-354，主导 11-22 裁定：不加新部件、画面不变，把现有的“返回”字样做成可点）
# 鼠标验收 §1“每个可取消的菜单都带可点的返回钮”：名单＋详情卡左侧残影菜单末行“离开”、人事一屏侧栏的
# “返回”行、提示条里的“返回”那一格，点一下都等同右键——向视口补发一次右键，走 GameUi._right_click_back
# 同一条取消路径（打开的画面先处理，其余 cancel），不另写返回逻辑。当前不可取消（标题、必答菜单）、
# 界面不在作答、或不在 GameUi 之下（城市 HUD 提示条）时一律不响应。
class_name BackClick
extends RefCounted


## node 所在的 GameUi 此刻能不能“返回”。
static func can_back(node: Node) -> bool:
	var ui: GameUi = owner_ui(node)
	return ui != null and ui.active and ui._cancel and node.is_inside_tree()


static func owner_ui(node: Node) -> GameUi:
	var at: Node = node
	while at != null:
		if at is GameUi:
			return at as GameUi
		at = at.get_parent()
	return null


## 左键按下：能返回就补发一次右键（按下与松开），并吃掉这次左键；返回是否处理了。
static func click(node: Control, event: InputEvent) -> bool:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not can_back(node):
		return false
	node.accept_event()
	_send.call_deferred(node.get_viewport(), press.global_position)
	return true


static func _send(viewport: Viewport, at: Vector2) -> void:
	if viewport == null:
		return
	for pressed: bool in [true, false]:
		var right: InputEventMouseButton = InputEventMouseButton.new()
		right.button_index = MOUSE_BUTTON_RIGHT
		right.pressed = pressed
		right.position = at
		right.global_position = at
		viewport.push_input(right)


## 在 parent 上叠一块透明热区（不改画面），点了等同右键返回。rect 为 parent 内的局部矩形，空矩形表示
## 铺满 parent；proportional 为真时按比例锚定（parent 是会随倍率缩放的快照）。
static func overlay(parent: Control, rect: Rect2 = Rect2(), proportional: bool = false) -> Control:
	var hit: Control = Control.new()
	hit.name = "BackHit"
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not rect.has_area():
		hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elif proportional and parent.size.x > 0.0 and parent.size.y > 0.0:
		hit.anchor_left = rect.position.x / parent.size.x
		hit.anchor_top = rect.position.y / parent.size.y
		hit.anchor_right = rect.end.x / parent.size.x
		hit.anchor_bottom = rect.end.y / parent.size.y
		hit.offset_left = 0.0
		hit.offset_top = 0.0
		hit.offset_right = 0.0
		hit.offset_bottom = 0.0
	else:
		hit.position = rect.position
		hit.size = rect.size
	hit.gui_input.connect(func(event: InputEvent) -> void: click(hit, event))
	parent.add_child(hit)
	return hit
