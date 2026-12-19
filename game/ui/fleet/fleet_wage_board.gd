# A3 ⑩ 舰队人事·酬金设定（定稿帧 20，用户 11-20 批准）：共用面板外壳（FleetPanelShell）里左边名单
# （头像、全名、职务、现薪），右边详情（大头像、“全名　职务”、“现薪 → 新薪”、金额框、−50 −10 +10 +50
# 圆钮、“可设 现薪 ～ 2,000”），页脚“每月工资合计 现在 → 改后”与金色“确定”。规则层照旧：选人
# （FleetPanelSpec）→ 参谋问薪或本人婉拒（对话框照常出）→ 金额（input_number，交互层改成 FleetNumberSpec
# 交回本屏就地作答）。下限显示现薪、圆钮到此为止（主导 11-20）；低于现薪照原版由规则层拒。
# 右键、Esc 交回 GameUi。只用鼠标能做完全部操作。
class_name FleetWageBoard
extends UiScreen

## 1920 设计值（定稿帧 20），相对面板左上角。
const LIST: Rect2 = Rect2(48, 90, 928, 626)
const DETAIL: Rect2 = Rect2(992, 88, 420, 632)
const ROW_HEIGHT: float = 114.0
const ROW_GAP: float = 14.0
const FACE: Vector2 = Vector2(148, 112)
const BIG_FACE: Vector2 = Vector2(214, 224)
## 头像底：定稿帧 20 头像是深色方框里的画像。
const FACE_BACK: Color = Color("3b2a1e")
const FACE_EDGE: Color = Color("8a6420")
## 会计问薪那句写在标题行右侧（代替对白框，1920 设计值，相对面板左上角）。
const ASK: Rect2 = Rect2(560, 22, 852, 58)
const AMOUNT: Vector2 = Vector2(364, 96)
const STEP_SIDE: float = 68.0
const STEPS: Array[int] = [-50, -10, 10, 50]
const MAX_ROWS: int = 5

var shell: FleetPanelShell = FleetPanelShell.new()
var _spec: FleetPanelSpec
var _number: FleetNumberSpec
var _art: ArtResolver
## 作答中的人（选项下标）；-1 为还没选。
var _chosen: int = -1
var _focus: int = 0
var _value: int = 0
var _rows: Array[Button] = []
var _change_label: Label
var _amount_label: Label
var _field: SpinBox
var _total_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shell)
	shell.done_pressed.connect(_done)
	UiScale.listen(_rebuild)
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		FleetPanelShell.open = is_visible_in_tree()
		if not visible:
			shell.title_bar(null)
	elif what == NOTIFICATION_EXIT_TREE:
		FleetPanelShell.open = false
	elif what == NOTIFICATION_PREDELETE:
		UiScale.unlisten(_rebuild)


func present(menu: MenuSpec) -> bool:
	if HdMenuLayout.art == null:
		return false
	# GameUi 开新问题前会先收起各屏：这里不看 visible，只看是不是刚选了人。
	if menu is FleetNumberSpec and _spec != null and _chosen >= 0:
		_number = menu as FleetNumberSpec
		show()
		shell.title_bar(_spec.section)
		_value = clampi(_number.initial, _low(), _number.maximum)
		_rebuild()
		return true
	if not menu is FleetPanelSpec or (menu as FleetPanelSpec).kind != FleetPanelSpec.WAGE:
		return false
	_spec = menu as FleetPanelSpec
	_art = HdMenuLayout.art
	_number = null
	_chosen = -1
	show()
	shell.title_bar(_spec.section)
	_rebuild()
	return true


## 选了人、等金额时留在画面上（中间参谋问薪的对话框照常出）；金额题取消也留着（流程回到选人）。
func lingers(choice: Choice) -> bool:
	if _number != null:
		return true
	if not choice.cancelled and _chosen >= 0:
		return true
	_chosen = -1
	return false


## 交互层问：现在的 input_number 归不归本屏。
func wants_number() -> bool:
	return visible and _spec != null and _chosen >= 0 and _number == null


func number() -> FleetNumberSpec:
	return _number


func value() -> int:
	return _value


func rows() -> Array[Button]:
	return _rows


## 页脚“每月工资合计”：现在的合计，与按金额框预算的改后合计。
func totals() -> Vector2i:
	var now: int = 0
	if _spec != null:
		for data: Dictionary in _spec.rows:
			var wage: int = data.get("wage", 0)
			now += wage
	var after: int = now
	if _number != null and _chosen >= 0:
		after = now - _wage(_chosen) + _value
	return Vector2i(now, after)


func handle_input(event: InputEvent) -> bool:
	if _number != null and HdEditableNumber.handle_digit(event, _field):
		return true
	if HdEditableNumber.digit_char(event) == "0":
		return true
	return _navigation_input(event)


func _navigation_input(event: InputEvent) -> bool:
	if _spec == null:
		return false
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true) and _number == null:
			_set_focus(clampi(_focus + (-1 if action == &"app_up" else 1), 0, _rows.size() - 1))
			return true
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true) and _number != null:
			_step(-10 if action == &"app_left" else 10)
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if _number != null:
			_done()
		else:
			_pick(_focus)
		return true
	return false


func _k() -> float:
	return UiScale.factor / 1.5


func _row(index: int) -> Dictionary:
	return _spec.row(index) if _spec != null else {}


func _wage(index: int) -> int:
	var wage: int = _row(index).get("wage", 0)
	return wage


## 金额下限：现薪（主导 11-20：下限显示现薪、圆钮到此为止）。
func _low() -> int:
	if _number == null:
		return 0
	return clampi(_wage(_chosen), _number.minimum, _number.maximum)


func _rebuild() -> void:
	# RC-452（用户 12-05）：放不下就整屏等比缩小到放得下；先撤销上次缩放，排完（各出口）再按需缩。
	PanelFit.reset(self)
	_fit_when_ready.call_deferred()
	if not visible or _spec == null:
		return
	var k: float = _k()
	var heading: TextRef = _spec.heading if _spec.heading != null else _spec.title
	var body: Control = shell.build(_art, host.label(heading) if heading != null else "", k)
	_rows.clear()
	_list(body, k)
	body.add_child(FleetPanelShell.divider((LIST.end.x + DETAIL.position.x) * 0.5, k))
	_detail(body, k)
	_ask_line(body, k)
	FleetPanelShell.thin_text(body, k)
	_total_label = shell.footer_note(_total_text())
	shell.set_done_text(host.label(TextRef.ui("fleet.panel.confirm")))
	var index: int = _chosen if _chosen >= 0 else clampi(_focus, 0, maxi(0, _rows.size() - 1))
	_set_focus(index)


## 会计问薪那句（金额题作答中）：写在标题行右侧，代替被面板盖住的对白框。
func _ask_line(body: Control, k: float) -> void:
	if _number == null or _number.spoken.is_empty():
		return
	var ask: Label = HdWidgets.line(body, _number.spoken, 30, ParchmentSkin.INK, k)
	ask.name = "Ask"
	ask.position = ASK.position * k
	ask.size = ASK.size * k
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	TextFit.apply(ask, TextFit.Mode.SHRINK)


func _total_text() -> String:
	var pair: Vector2i = totals()
	return host.label(TextRef.ui("fleet.wage.total", [pair.x, pair.y]))


## 左栏名单：头像、全名、职务、现薪；选中只用金底（不画三角）。
func _list(body: Control, k: float) -> void:
	var list: VBoxContainer = VBoxContainer.new()
	list.name = "People"
	list.add_theme_constant_override(&"separation", roundi(ROW_GAP * k))
	var parent: Control = body
	if _spec.options.size() > MAX_ROWS:
		# 人多于五位时整栏可滚，焦点行跟着滚进来。
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.name = "PeopleScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		scroll.position = LIST.position * k
		scroll.size = LIST.size * k
		body.add_child(scroll)
		RivetScroll.attach(scroll, _art)  # 翻页铆扣（UI-15，用户 11-21 再定）。
		parent = scroll
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		list.position = LIST.position * k
		list.size = LIST.size * k
	parent.add_child(list)
	for index: int in _spec.options.size():
		var row: Button = _person_row(index, k)
		list.add_child(row)
		_rows.append(row)


func _person_row(index: int, k: float) -> Button:
	var option: MenuOption = _spec.options[index]
	var data: Dictionary = _row(index)
	var row: Button = Button.new()
	row.name = "Person%d" % index
	row.focus_mode = Control.FOCUS_ALL
	row.custom_minimum_size = Vector2(LIST.size.x, ROW_HEIGHT) * k
	row.disabled = not option.enabled
	FleetPanelShell.card_style(row, k, false)
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 2 * k
	box.offset_right = -28 * k
	box.add_theme_constant_override(&"separation", roundi(22 * k))
	row.add_child(box)
	box.add_child(_face(data, FACE * k, "Face"))
	var text: VBoxContainer = VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", roundi(6 * k))
	box.add_child(text)
	var name: Label = HdWidgets.line(text, host.label(_name(index)), 32, ParchmentSkin.INK, k)
	name.name = "Name"
	TextFit.apply(name, TextFit.Mode.SHRINK)
	var post: Variant = data.get("post")
	if post is TextRef:
		var post_ref: TextRef = post
		HdWidgets.line(text, host.label(post_ref), 30, ParchmentSkin.INK, k).name = "Post"
	var wage: Label = HdWidgets.line(
		box, DisplayFormat.money(_wage(index)), 32, ParchmentSkin.INK, k
	)
	wage.name = "Wage"
	wage.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.mouse_entered.connect(func() -> void: _hover(index))
	row.pressed.connect(func() -> void: _pick(index))
	return row


## 全名（规则层给的 name）；没给就用选项名。
func _name(index: int) -> TextRef:
	var name: Variant = _row(index).get("name")
	if name is TextRef:
		return name
	return _spec.options[index].label


## 方框头像（同定稿帧 16 人事一屏的取法），深色方框底、细金边；缺图时留空框。
func _face(data: Dictionary, side: Vector2, node_name: String) -> PanelContainer:
	var frame: PanelContainer = PanelContainer.new()
	frame.name = node_name
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = side
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var back: StyleBoxFlat = StyleBoxFlat.new()
	back.bg_color = FACE_BACK
	back.border_color = FACE_EDGE
	back.set_border_width_all(2)
	frame.add_theme_stylebox_override(&"panel", back)
	var rect: TextureRect = TextureRect.new()
	rect.name = "Picture"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.clip_contents = true
	frame.add_child(rect)
	var person: Variant = data.get("person")
	if person is Person:
		var who: Person = person
		var portrait: StringName = PortraitIds.person(who, PortraitIds.nation(who, Callable()))
		rect.texture = DialogMedallion.face_for(_art, portrait)
	return frame


## 右栏：大头像、“全名　职务”、现薪 → 新薪、金额框、四枚圆钮、可设范围。
func _detail(body: Control, k: float) -> void:
	var frame: PanelContainer = FleetPanelShell.inset(DETAIL, k)
	frame.name = "Detail"
	body.add_child(frame)
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", roundi(8 * k))
	frame.add_child(column)
	var index: int = _chosen if _chosen >= 0 else _focus
	if index < 0 or index >= _spec.options.size():
		return
	var data: Dictionary = _row(index)
	var face: Control = _face(data, BIG_FACE * k, "BigFace")
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(face)
	var title: String = host.label(_name(index))
	var post: Variant = data.get("post")
	if post is TextRef:
		var post_ref: TextRef = post
		title += "　" + host.label(post_ref)
	var heading: Label = HdWidgets.line(column, title, 32, ParchmentSkin.INK, k)
	heading.name = "Who"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var current: int = _wage(index)
	var shown: int = _value if _number != null else current
	_change_label = HdWidgets.line(
		column,
		host.label(TextRef.ui("fleet.wage.change", [current, shown])),
		30,
		ParchmentSkin.INK,
		k
	)
	_change_label.name = "Change"
	_change_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var amount: PanelContainer = PanelContainer.new()
	amount.name = "Amount"
	amount.custom_minimum_size = AMOUNT * k
	amount.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = FleetPanelShell.INSET_FILL
	box.border_color = FleetPanelShell.PICKED_EDGE
	box.set_border_width_all(roundi(maxf(2.0, roundf(4 * k))))
	box.set_corner_radius_all(roundi(2 * k))
	amount.add_theme_stylebox_override(&"panel", box)
	column.add_child(amount)
	_amount_label = HdWidgets.line(
		amount, host.label(TextRef.ui("fleet.wage.amount", [shown])), 36, ParchmentSkin.INK, k
	)
	_amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _number != null:
		_amount_label.hide()
		_field = HdEditableNumber.field(
			_low(), _number.maximum, shown, TextFit.font_size(36, k), _set_value
		)
		amount.add_child(_field)
		HdEditableNumber.bind_submit(_field, null, _set_value, [shell.done_button()])
	var steps: HBoxContainer = HBoxContainer.new()
	steps.name = "Steps"
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	steps.add_theme_constant_override(&"separation", roundi(26 * k))
	column.add_child(steps)
	for delta: int in STEPS:
		var step: Button = FleetPanelShell.round_step(_art, delta, STEP_SIDE * k, k)
		step.pressed.connect(func() -> void: _step(delta))
		steps.add_child(step)
	var high: int = _number.maximum if _number != null else WageSetFlow.MAX_WAGE
	var bounds: Label = HdWidgets.line(
		column,
		host.label(TextRef.ui("fleet.wage.range", [current, high])),
		30,
		ParchmentSkin.INK,
		k
	)
	bounds.name = "Range"
	bounds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refresh_steps()


func _hover(index: int) -> void:
	if _number == null:
		_set_focus(index)


func _set_focus(index: int) -> void:
	if index < 0 or index >= _rows.size():
		return
	var changed: bool = index != _focus
	_focus = index
	for at: int in _rows.size():
		FleetPanelShell.card_style(_rows[at], _k(), at == (_chosen if _chosen >= 0 else index))
	if is_inside_tree() and not _rows[index].has_focus():
		_rows[index].grab_focus()
	if changed and _chosen < 0:
		_rebuild_detail()


func _rebuild_detail() -> void:
	var body: Control = shell.body()
	if body == null:
		return
	var old: Node = body.get_node_or_null("Detail")
	if old != null:
		body.remove_child(old)
		old.queue_free()
	_detail(body, _k())
	FleetPanelShell.thin_text(body.get_node("Detail"), _k())


## 点一个人：金额题作答中只换焦点不换人（先“确定”或返回）；否则选他。
func _pick(index: int) -> void:
	if index < 0 or index >= _spec.options.size() or not _spec.options[index].enabled:
		return
	if _number != null:
		return
	_chosen = index
	# 选中这一位：金底与右栏跟着换（键盘焦点在别处时也一样），再交答案。
	_set_focus(index)
	_rebuild_detail()
	host.submit(Choice.answer(_spec.options[index].value))


## “确定”：金额题作答中交金额；否则退出名单（交回指令菜单）。
func _done() -> void:
	if _number != null:
		if not HdEditableNumber.consume_or_commit(_field, null, _set_value):
			host.submit(Choice.answer(_value))
	elif host != null:
		host.cancel()


func _step(delta: int) -> void:
	if _number == null:
		return
	HdEditableNumber.adjust(_field, _value + delta, _set_value)


func _set_value(amount: int) -> void:
	if _number == null:
		return
	_value = clampi(amount, _low(), _number.maximum)
	_field.set_value_no_signal(_value)
	var current: int = _wage(_chosen)
	if is_instance_valid(_change_label):
		_change_label.text = host.label(TextRef.ui("fleet.wage.change", [current, _value]))
	if is_instance_valid(_amount_label):
		_amount_label.text = host.label(TextRef.ui("fleet.wage.amount", [_value]))
	if is_instance_valid(_total_label):
		_total_label.text = _total_text()
	_refresh_steps()


## 圆钮：没进金额题时灰；减到现薪、加到上限即灰（主导 11-20：圆钮到下限为止）。
func _refresh_steps() -> void:
	var body: Control = shell.body()
	if body == null:
		return
	var steps: Node = body.find_child("Steps", true, false)
	if steps == null:
		return
	for index: int in steps.get_child_count():
		var step: Button = steps.get_child(index) as Button
		var delta: int = STEPS[index]
		if _number == null:
			step.disabled = true
		elif delta < 0:
			step.disabled = _value <= _low()
		else:
			step.disabled = _value >= _number.maximum
