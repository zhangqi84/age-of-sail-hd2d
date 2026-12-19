# A3 ⑩ 舰队人事·水手编组（定稿帧 18，用户 11-20 批准）：共用面板外壳（FleetPanelShell）里左边船卡
# （线稿、船名、“水手 现有 / 定员”、人数条），右边详情（大线稿、滑条、−10 −1 +1 +10 圆钮、“最多 N 人”），
# 页脚“水手池：待分配 N 人”与金色“完成”。规则层照旧两问：选船（FleetPanelSpec）→ 人数（input_number，
# 交互层改成 FleetNumberSpec 交回本屏就地作答）。点另一条船或“完成”时先交人数，再接着选船或退出；
# 右键、Esc 交回 GameUi（人数题取消即不改，选船题取消照旧问解散）。只用鼠标能做完全部操作。
class_name FleetCrewBoard
extends UiScreen

## 点了另一条船或“完成”、先交了人数之后要做的事。
enum Next { NONE, PICK, DONE }

## 1920 设计值（定稿帧 18），相对面板左上角。
const LIST: Rect2 = Rect2(36, 106, 546, 614)
const DETAIL: Rect2 = Rect2(614, 106, 798, 614)
const CARD_HEIGHT: float = 140.0
const CARD_GAP: float = 16.0
const CARD_PICTURE: Vector2 = Vector2(160, 112)
const BAR: Vector2 = Vector2(330, 16)
## 右栏大线稿：定稿帧 18 船身实测约 190 宽（线稿画布里船身约占六成），紧贴在船名左侧，滑条紧跟其下。
const BIG_PICTURE: Vector2 = Vector2(310, 175)
const SLIDER_WIDTH: float = 640.0
const STEP_SIDE: float = 92.0
const STEPS: Array[int] = [-10, -1, 1, 10]
const MAX_CARDS: int = 4

var shell: FleetPanelShell = FleetPanelShell.new()
var _spec: FleetPanelSpec
var _number: FleetNumberSpec
var _art: ArtResolver
## 作答中的船（选项下标）；-1 为还没选。
var _chosen: int = -1
var _focus: int = 0
var _value: int = 0
## 在选船题上就动了滑条或圆钮：先选这条船，人数题来了用这个数。
var _pending: int = -1
var _next: Next = Next.NONE
var _next_index: int = -1
var _cards: Array[Button] = []
var _slider: HSlider
var _value_label: Label
var _pool_label: Label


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
	# GameUi 开新问题前会先收起各屏：这里不看 visible，只看是不是刚选了船。
	if menu is FleetNumberSpec and _spec != null and _chosen >= 0:
		_number = menu as FleetNumberSpec
		show()
		shell.title_bar(_spec.section)
		var crew: int = _row(_chosen).get("crew", _number.minimum)
		var start: int = _pending if _pending >= 0 else crew
		_value = clampi(start, _number.minimum, _number.maximum)
		_pending = -1
		_rebuild()
		return true
	if not menu is FleetPanelSpec or (menu as FleetPanelSpec).kind != FleetPanelSpec.CREW:
		return false
	_spec = menu as FleetPanelSpec
	_art = HdMenuLayout.art
	_number = null
	_chosen = -1
	show()
	shell.title_bar(_spec.section)
	_rebuild()
	_follow_up.call_deferred()
	return true


## 先交了人数之后接着做：点的那条船接着选，“完成”接着退出。
func _follow_up() -> void:
	var next: Next = _next
	_next = Next.NONE
	if next == Next.PICK:
		_pick(_next_index)
	elif next == Next.DONE and host != null:
		host.cancel()


## 选了船、等人数时留在画面上；人数题取消也留着（流程回到选船）。
func lingers(choice: Choice) -> bool:
	if _number != null:
		return true
	if not choice.cancelled and _chosen >= 0:
		return true
	# 不再留屏（取消选船、交给解散确认或退出）：清掉作答中的状态，免得后面别处的数量题被认成本屏的。
	_chosen = -1
	_next = Next.NONE
	_pending = -1
	return false


## 交互层问：现在的 input_number 归不归本屏。
func wants_number() -> bool:
	return visible and _spec != null and _chosen >= 0 and _number == null


func spec() -> FleetPanelSpec:
	return _spec


func number() -> FleetNumberSpec:
	return _number


func value() -> int:
	return _value


func cards() -> Array[Button]:
	return _cards


## 页脚“待分配”人数：人数题作答中按滑条预算（交了才真正生效）。
func pool_now() -> int:
	if _spec == null:
		return 0
	if _number == null or _chosen < 0:
		return _spec.pool
	var crew: int = _row(_chosen).get("crew", 0)
	return maxi(0, _spec.pool - (_value - crew))


func handle_input(event: InputEvent) -> bool:
	if HdEditableNumber.digit_char(event) == "0":
		return true
	if _spec == null:
		return false
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_set_focus(clampi(_focus + (-1 if action == &"app_up" else 1), 0, _cards.size() - 1))
			return true
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			_step(-1 if action == &"app_left" else 1)
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if _number != null:
			host.submit(Choice.answer(_value))
		else:
			_pick(_focus)
		return true
	return false


func _k() -> float:
	return UiScale.factor / 1.5


func _row(index: int) -> Dictionary:
	return _spec.row(index) if _spec != null else {}


func _rebuild() -> void:
	# RC-452（用户 12-05）：放不下就整屏等比缩小到放得下；先撤销上次缩放，排完（各出口）再按需缩。
	PanelFit.reset(self)
	_fit_when_ready.call_deferred()
	if not visible or _spec == null:
		return
	var k: float = _k()
	var heading: TextRef = _spec.heading if _spec.heading != null else _spec.title
	var body: Control = shell.build(_art, host.label(heading), k)
	_cards.clear()
	_list(body, k)
	body.add_child(FleetPanelShell.divider((LIST.end.x + DETAIL.position.x) * 0.5, k))
	_detail(body, k)
	FleetPanelShell.thin_text(body, k)
	_pool_label = shell.footer_note(
		host.label(TextRef.ui("fleet.crew.pool_line", [pool_now()])), "status.crew"
	)
	shell.set_done_text(host.label(TextRef.ui("fleet.panel.done")))
	var index: int = _chosen if _chosen >= 0 else clampi(_focus, 0, maxi(0, _cards.size() - 1))
	_set_focus(index)


## 左栏船卡：线稿、船名、“水手 现有 / 定员”、人数条；选中只用金底（不画三角）。
func _list(body: Control, k: float) -> void:
	var list: VBoxContainer = VBoxContainer.new()
	list.name = "Ships"
	list.position = LIST.position * k
	list.size = LIST.size * k
	list.add_theme_constant_override(&"separation", roundi(CARD_GAP * k))
	body.add_child(list)
	var scroll: ScrollContainer = null
	if _spec.options.size() > MAX_CARDS:
		# 船多于四条时整栏可滚，焦点卡跟着滚进来。
		body.remove_child(list)
		scroll = ScrollContainer.new()
		scroll.name = "ShipScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		scroll.position = LIST.position * k
		scroll.size = LIST.size * k
		body.add_child(scroll)
		scroll.add_child(list)
		RivetScroll.attach(scroll, _art)  # 翻页铆扣（UI-15，用户 11-21 再定）。
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index: int in _spec.options.size():
		var card: Button = _card(index, k)
		list.add_child(card)
		_cards.append(card)


func _card(index: int, k: float) -> Button:
	var option: MenuOption = _spec.options[index]
	var data: Dictionary = _row(index)
	var card: Button = Button.new()
	card.name = "Ship%d" % index
	card.focus_mode = Control.FOCUS_ALL
	card.custom_minimum_size = Vector2(LIST.size.x, CARD_HEIGHT) * k
	card.disabled = not option.enabled
	FleetPanelShell.card_style(card, k, false)
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 18 * k
	box.offset_right = -18 * k
	box.add_theme_constant_override(&"separation", roundi(20 * k))
	card.add_child(box)
	var card_type: int = data.get("ship_type", -1)
	box.add_child(_ship_picture(card_type, CARD_PICTURE * k))
	var text: VBoxContainer = VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", roundi(4 * k))
	box.add_child(text)
	var name: Label = HdWidgets.line(text, host.label(_ship_name(index)), 32, ParchmentSkin.INK, k)
	name.name = "Name"
	TextFit.apply(name, TextFit.Mode.SHRINK)
	var crew: int = _shown_crew(index)
	var capacity: int = data.get("capacity", 0)
	var count: String = host.label(TextRef.ui("fleet.crew.row", [crew, capacity]))
	HdWidgets.line(text, count, 30, ParchmentSkin.INK, k).name = "Count"
	text.add_child(FleetPanelShell.bar(crew, capacity, BAR * k))
	card.mouse_entered.connect(func() -> void: _set_focus(index))
	card.pressed.connect(func() -> void: _pick(index))
	return card


## 船卡上的人数：作答中的船按滑条当前值（RC-395：与右栏、水手池同时变），其余按已交的人数。
func _shown_crew(index: int) -> int:
	if _number != null and index == _chosen:
		return _value
	return _row(index).get("crew", 0)


## RC-395：人数变了就地改作答中那张船卡的“现有 / 定员”与人数条，不重建整栏（焦点、滚动不动）。
func _sync_card() -> void:
	if _chosen < 0 or _chosen >= _cards.size():
		return
	var card: Button = _cards[_chosen]
	var capacity: int = _row(_chosen).get("capacity", 0)
	var count: Label = card.find_child("Count", true, false) as Label
	if count != null:
		count.text = host.label(TextRef.ui("fleet.crew.row", [_shown_crew(_chosen), capacity]))
	var old: Control = card.find_child("Bar", true, false) as Control
	if old == null:
		return
	var holder: Node = old.get_parent()
	var at: int = old.get_index()
	var bar: Control = FleetPanelShell.bar(_shown_crew(_chosen), capacity, BAR * _k())
	holder.remove_child(old)
	old.queue_free()
	holder.add_child(bar)
	holder.move_child(bar, at)


## 选项名是 ui:fleet.ship（带 uid，表现层换成船名）。
func _ship_name(index: int) -> TextRef:
	var label: TextRef = _spec.options[index].label
	if label != null and label.id == &"ui:fleet.crew.ship_count" and not label.args.is_empty():
		var first: Variant = label.args[0]
		if first is TextRef:
			return first
	return label


## 右栏：大线稿、船名、人数；滑条与 0／上限刻度；四枚圆钮；“最多 N 人（定员 C）”。
func _detail(body: Control, k: float) -> void:
	var frame: PanelContainer = FleetPanelShell.inset(DETAIL, k)
	frame.name = "Detail"
	body.add_child(frame)
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", roundi(18 * k))
	frame.add_child(column)
	var index: int = _chosen if _chosen >= 0 else _focus
	if index < 0 or index >= _spec.options.size():
		return
	var data: Dictionary = _row(index)
	var head: HBoxContainer = HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override(&"separation", roundi(32 * k))
	column.add_child(head)
	var big_type: int = data.get("ship_type", -1)
	head.add_child(_ship_picture(big_type, BIG_PICTURE * k, true))
	var titles: VBoxContainer = VBoxContainer.new()
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(titles)
	HdWidgets.line(titles, host.label(_ship_name(index)), 36, ParchmentSkin.INK, k).name = "Title"
	var capacity: int = data.get("capacity", 0)
	var held: int = data.get("crew", 0)
	var crew: int = _value if _number != null else held
	_value_label = HdWidgets.line(
		titles, host.label(TextRef.ui("fleet.crew.row", [crew, capacity])), 34, ParchmentSkin.INK, k
	)
	_value_label.name = "Value"
	var high: int = _number.maximum if _number != null else _upper(index)
	var low: int = _number.minimum if _number != null else 0
	_slider = FleetPanelShell.slider(_art, low, high, crew, SLIDER_WIDTH * k, k)
	_slider.name = "Slider"
	_slider.value_changed.connect(func(amount: float) -> void: _set_value(roundi(amount)))
	column.add_child(_slider)
	column.add_child(FleetPanelShell.scale_marks(low, high, SLIDER_WIDTH * k, k))
	var steps: HBoxContainer = HBoxContainer.new()
	steps.name = "Steps"
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	steps.add_theme_constant_override(&"separation", roundi(64 * k))
	column.add_child(steps)
	for delta: int in STEPS:
		var step: Button = FleetPanelShell.round_step(_art, delta, STEP_SIDE * k, k)
		step.pressed.connect(func() -> void: _step(delta))
		steps.add_child(step)
	var note: TextRef = TextRef.ui("fleet.crew.most", [high, capacity])
	var most: Label = HdWidgets.line(column, host.label(note), 30, ParchmentSkin.INK, k)
	most.name = "Most"
	most.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## 选船题上（还没进人数题）滑条的上限：定员与“现有＋待分配”取小（同规则层的上限）。
func _upper(index: int) -> int:
	var data: Dictionary = _row(index)
	var capacity: int = data.get("capacity", 0)
	var crew: int = data.get("crew", 0)
	return mini(capacity, crew + _spec.pool)


## 船卡用小尺寸线稿 original:ship_type:N:lineart_small，右栏大图用 :lineart（定稿说明）。
func _ship_picture(type_id: int, side: Vector2, big: bool = false) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.name = "BigShip" if big else "Ship"
	rect.texture = ShipArt.picture(_art, type_id) if big else ShipArt.thumbnail(_art, type_id)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = side
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 定稿帧 18 船头朝右；线稿画的是船头朝左（艉楼在右），舰队面板里水平翻转。
	rect.flip_h = true
	ShipArt.fit(rect, side)
	RosterBoard._ink(rect)
	return rect


func _set_focus(index: int) -> void:
	if index < 0 or index >= _cards.size():
		return
	var changed: bool = index != _focus
	_focus = index
	for at: int in _cards.size():
		FleetPanelShell.card_style(_cards[at], _k(), at == (_chosen if _chosen >= 0 else index))
	if is_inside_tree() and not _cards[index].has_focus():
		_cards[index].grab_focus()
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


## 点一条船：人数题作答中先交人数再选它；否则直接选。
func _pick(index: int) -> void:
	if index < 0 or index >= _spec.options.size() or not _spec.options[index].enabled:
		return
	if _number != null:
		if index == _chosen:
			return
		_next = Next.PICK
		_next_index = index
		host.submit(Choice.answer(_value))
		return
	_chosen = index
	host.submit(Choice.answer(_spec.options[index].value))


func _done() -> void:
	if _number != null:
		_next = Next.DONE
		host.submit(Choice.answer(_value))
	elif host != null:
		host.cancel()


func _step(delta: int) -> void:
	if _number == null:
		# 还在选船：先选焦点这条船，人数题来了用调过的数。
		var index: int = _focus
		var base: int = _row(index).get("crew", 0)
		_pending = clampi(base + delta, 0, _upper(index))
		_pick(index)
		return
	_set_value(_value + delta)


func _set_value(amount: int) -> void:
	if _number == null:
		var index: int = _focus
		_pending = clampi(amount, 0, _upper(index))
		_pick(index)
		return
	_value = clampi(amount, _number.minimum, _number.maximum)
	if is_instance_valid(_slider) and roundi(_slider.value) != _value:
		_slider.set_value_no_signal(_value)
	if is_instance_valid(_value_label):
		var capacity: int = _row(_chosen).get("capacity", 0)
		_value_label.text = host.label(TextRef.ui("fleet.crew.row", [_value, capacity]))
	if is_instance_valid(_pool_label):
		_pool_label.text = host.label(TextRef.ui("fleet.crew.pool_line", [pool_now()]))
	_sync_card()
