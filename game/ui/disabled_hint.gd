# 开局引导（用户 10-26 选定）：灰掉的菜单项悬停、获得焦点或被点击时，在旁边弹出“暂时不能用 / 原因 / 下一步”。
# 说明来自 MenuOption.hint（规则层只读给出），本控件只负责显示；灰项照旧不回答菜单。
# 每个 GameUi 根节点共用一个气泡，挂在根上、画在菜单之上；按钮离开场景树时收起。
# 丙级系统框（用户 2026-11-03“甲 金线深底”）：HD 皮肤用细金线深底，首行橙色，朝按钮一侧画小三角。
class_name DisabledHint
extends PanelContainer

const GAP: float = 16.0
## 灰项按钮上登记的“被选中”回应（Callable）。
const REFUSE: StringName = &"refuse_chosen"
## 指向按钮的小三角（1920 像素）：宽、高。
const ARROW: Vector2 = Vector2(12, 20)

var _title: Label
var _reason: Label
var _next: Label
var _owner: Button
## 小三角在哪一侧：1 右侧（气泡在按钮左边）、-1 左侧、0 不画（气泡在按钮下方）；y 为三角中心高度。
var _arrow_side: int = 0
var _arrow_y: float = 0.0
## 设施里的纸签样式（不画小三角，深墨字）。
var _paper: bool = false


## 给灰项接上说明；没有说明或按钮可用时只记 option 元数据。返回按钮本身，便于链式调用。
static func watch(button: Button, option: MenuOption, host: GameUi) -> Button:
	button.set_meta(&"option", option)
	if option.note != null:
		# DEC-MODERNIZE（RC-068）：附注在 HD 设施行里由 UiSkinHd.dress_row 用次要色靠右另画。
		var note: String = host.label(option.note)
		button.set_meta(&"note_text", note)
	HdRowCells.remember(button, option, host.label)
	if not button.disabled:
		return button
	if option.hint.is_empty():
		# RC-160：没有说明的灰项被点中或按确认时也响拒绝音，不能毫无反馈。
		button.set_meta(REFUSE, _refuse_sound.bind(host))
		button.gui_input.connect(_native_input.bind(button))
		return button
	# 键盘、手柄上下移动也能停在带说明的灰项上（GameUi._unhandled_input 按此元数据放行）。
	button.set_meta(&"lock_hint", true)
	var show_hint: Callable = func() -> void: _bubble(host).open(button, option, host)
	# 收起时不新建气泡：按钮在拆场景时也会触发，这时不能再往界面根上加节点。
	var hide_hint: Callable = func() -> void:
		var bubble: DisabledHint = (
			host._root.get_node_or_null(^"DisabledHint") as DisabledHint
			if is_instance_valid(host)
			else null
		)
		if bubble != null:
			bubble.close(button)
	button.mouse_entered.connect(show_hint)
	button.focus_entered.connect(show_hint)
	button.mouse_exited.connect(hide_hint)
	button.focus_exited.connect(hide_hint)
	button.tree_exiting.connect(hide_hint)
	var refuse_chosen: Callable = func() -> void:
		_refuse_sound(host)
		show_hint.call()
	button.set_meta(REFUSE, refuse_chosen)
	button.gui_input.connect(_native_input.bind(button))
	return button


## 灰项被选中（点击或确认键）：响拒绝音，有说明的弹出说明。可用按钮或没有登记的不理会。
## 列表的指针控制器与确认键映射先于 gui_input 截走输入，由它们直接调用。
static func refuse(button: Button) -> void:
	if not is_instance_valid(button) or not button.disabled or not button.has_meta(REFUSE):
		return
	var action: Callable = button.get_meta(REFUSE)
	if action.is_valid():
		action.call()


static func _refuse_sound(host: GameUi) -> void:
	if is_instance_valid(host):
		host.ui_sound.emit(&"reject")


## 没被列表或确认键映射截走的输入（不归指针控制器管的菜单）：左键按下或确认键。
static func _native_input(event: InputEvent, button: Button) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	var pressed: bool = click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	if pressed or (click == null and GameInputActions.pressed(event, &"app_confirm")):
		refuse(button)


static func _bubble(host: GameUi) -> DisabledHint:
	var bubble: DisabledHint = host._root.get_node_or_null(^"DisabledHint") as DisabledHint
	if bubble == null:
		bubble = DisabledHint.new()
		bubble.name = "DisabledHint"
		host._root.add_child(bubble)
	return bubble


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = true
	z_index = 10
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_title = _line(column, UiSkinHd.ALERT)
	_reason = _line(column, UiSkinHd.CREAM)
	_next = _line(column, UiSkinHd.SECONDARY)
	hide()


func open(button: Button, option: MenuOption, host: GameUi) -> void:
	_open(button, option.hint, host.label, host)


func watch_combat(button: Button, hint: Array[TextRef], hud: HdBattleHud) -> void:
	if hint.is_empty() or not button.disabled:
		return
	button.set_meta(&"lock_hint", true)
	var reveal: Callable = func() -> void:
		if not hud.paused:
			_open(button, hint, hud.label, null)
	button.focus_entered.connect(reveal)
	button.focus_exited.connect(close.bind(button))
	button.mouse_entered.connect(reveal)
	button.mouse_exited.connect(close.bind(button))
	button.tree_exiting.connect(close.bind(button))
	button.set_meta(
		REFUSE,
		func() -> void:
			if not hud.paused:
				hud.ui_sound.emit(&"reject")
				reveal.call()
	)
	button.gui_input.connect(_native_input.bind(button))


func _open(button: Button, hint: Array[TextRef], resolve: Callable, host: GameUi) -> void:
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		return
	_owner = button
	_paper = host != null and paper_mode(host)
	_title.text = resolve.call(TextRef.ui("facility.locked.title", [button.text]))
	# A3 通-02：设施里是一张小纸签，只写原因（和下一步），不写“××：暂时不能用”标题。
	_title.visible = not _paper
	_reason.text = resolve.call(hint[0])
	var next: TextRef = hint[1] if hint.size() > 1 else null
	_next.text = resolve.call(next) if next != null else ""
	_next.visible = next != null
	# 说明都是一句话，不自动换行，气泡按最长一行定宽（自动换行的标签在顶层面板里会按一字一行撑高）。
	for label: Label in [_title, _reason, _next]:
		label.add_theme_font_size_override(&"font_size", UiScale.font_size(UiSkinHd.MENU_SIZE))
	_reason.add_theme_color_override(&"font_color", ParchmentSkin.INK if _paper else UiSkinHd.CREAM)
	_next.add_theme_color_override(
		&"font_color", ParchmentSkin.MUTED if _paper else UiSkinHd.SECONDARY
	)
	if _paper:
		# 纸签跟设施版式倍率走（三档等比），字号同定稿帧 22（1920 像素）。
		var pad: float = host.facility_view.layout_scale() / 1.5
		for label: Label in [_reason, _next]:
			label.add_theme_font_size_override(&"font_size", TextFit.font_size(22, pad))
		var tag: StyleBoxTexture = HdPaper.nine(HdMenuLayout.art, "tag.paper", 1.0, pad)
		tag.content_margin_left = 20 * pad
		tag.content_margin_right = 24 * pad
		tag.content_margin_top = 8 * pad
		tag.content_margin_bottom = 10 * pad
		add_theme_stylebox_override(&"panel", tag)
	elif HdMenuLayout.art != null:
		var k: float = UiScale.factor / 1.5
		var frame: HdPanelStyle = UiSkinHd.panel(HdMenuLayout.art).copy()
		for side: int in 4:
			frame.set_content_margin(side, (22 if side in [SIDE_LEFT, SIDE_RIGHT] else 12) * k)
		add_theme_stylebox_override(&"panel", frame)
	size = Vector2.ZERO
	show()
	_place.call_deferred(button)


## 设施画面（HD、纸签切图在库）里用羊皮纸小纸签。
static func paper_mode(host: GameUi) -> bool:
	return (
		HdMenuLayout.art != null
		and HdWidgets.has_cut(HdMenuLayout.art, "tag.paper")
		and is_instance_valid(host)
		and is_instance_valid(host.facility_view)
		and host.facility_view.visible
	)


func close(button: Button) -> void:
	if button == _owner:
		_owner = null
		hide()


## 放在按钮所在面板的右侧，与按钮顶边对齐；右边放不下放左侧，两边都放不下就放在按钮下方。不出视口。
func _place(button: Button) -> void:
	if not is_instance_valid(button) or button != _owner:
		return
	var anchor: Rect2 = button.get_global_rect()
	var panel: Control = button.get_parent() as Control
	while panel != null and not panel is PanelContainer:
		panel = panel.get_parent() as Control
	var frame: Rect2 = panel.get_global_rect() if panel != null else anchor
	var viewport: Vector2 = get_viewport_rect().size
	var gap: float = GAP * UiScale.factor / 1.5
	var at: Vector2 = Vector2(frame.end.x + gap, anchor.position.y)
	_arrow_side = -1
	if at.x + size.x > viewport.x:
		at.x = frame.position.x - gap - size.x
		_arrow_side = 1
	if at.x < 0.0:
		at = Vector2(anchor.position.x, anchor.end.y + gap)
		_arrow_side = 0
	at.x = clampf(at.x, 0.0, maxf(0.0, viewport.x - size.x))
	at.y = clampf(at.y, 0.0, maxf(0.0, viewport.y - size.y))
	global_position = at
	_arrow_y = clampf(anchor.get_center().y - at.y, 0.0, size.y)
	queue_redraw()


func _draw() -> void:
	if _arrow_side == 0 or _paper:
		return
	var k: float = UiScale.factor / 1.5
	var x: float = size.x if _arrow_side > 0 else 0.0
	var tip: Vector2 = Vector2(x + _arrow_side * ARROW.x * k, _arrow_y)
	var half: float = ARROW.y * k * 0.5
	var base: PackedVector2Array = [Vector2(x, _arrow_y - half), tip, Vector2(x, _arrow_y + half)]
	draw_colored_polygon(base, Color(0.09, 0.07, 0.05, 0.95))
	draw_polyline(base, UiSkinHd.GOLD_LINE, maxf(1.0, k))


func _line(column: VBoxContainer, color: Color) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_override(&"font", UiSkinHd.font())
	column.add_child(label)
	return label
