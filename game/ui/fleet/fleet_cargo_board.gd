# A3 ⑩ 舰队人事·积载分配（定稿帧 19，用户 11-20 批准）：共用面板外壳（FleetPanelShell）里上排船卡
# （线稿、船名、“已用 a / b”、舱位条，选中金底），下面一张搬运表“货物｜暂存｜◀ 卸下 装上 ▶｜船名”，
# 每行一对金色圆钮，焦点行两钮之间显示本次搬运数量；页脚左“船名 已用 a / b”加舱位条，右下“全部装上”木牌
# 与金色“完成”。规则层每答一次就写回、重算、再问（ShipCargoAllocateFlow，说明为 CargoBoardSpec）：
# 点船卡答 tab，圆钮答 set_amount（这艘船上该货调整后的总量，流程夹在 0..上限），“全部装上”答 load_all；
# “完成”、右键、Esc 交回 GameUi（取消：暂存有货先问丢弃，否则问“可以吗？”，与原版退出同一条路）。
# 长列表（行多于 6、船多于 4）用翻页铆扣（RivetScroll），不出滚动条。
# 本次搬运数量默认取“装上”能搬的量（暂存里这种货，没有暂存时取船上这种货，供卸下）；可直接输入数字，
# 滚轮 ±1。只用鼠标能做完全部操作；键盘 ↑↓ 换行、←→ 卸下／装上、PageUp／PageDown 换船。
class_name FleetCargoBoard
extends UiScreen

## 1920 设计值（定稿帧 19），相对面板左上角。
const CARDS: Rect2 = Rect2(30, 94, 1380, 124)
const CARD_GAP: float = 16.0
const CARD_WIDTH: float = 333.0
const CARD_PICTURE: Vector2 = Vector2(112, 84)
const CARD_BAR: Vector2 = Vector2(170, 14)
const TABLE: Rect2 = Rect2(32, 240, 1376, 464)
const HEADER_HEIGHT: float = 78.0
const ROW_HEIGHT: float = 63.0
## 表的四列（相对表左沿）：货物、暂存、卸下／装上、船舱。
const COLUMNS: Array[float] = [0.0, 290.0, 566.0, 970.0, 1376.0]
## 两枚圆钮与数量框（相对表左沿的中心 x）。
const UNLOAD_X: float = 674.0
const LOAD_X: float = 780.0
const COIN: float = 40.0
const STEP_BOX: Vector2 = Vector2(52, 40)
const LOAD_ALL: Rect2 = Rect2(960, 738, 218, 60)
const FOOT_BAR: Vector2 = Vector2(68, 16)
const BODY_SIZE: int = 32
const HEADER_SIZE: int = 32
## 表格配色（定稿帧 19 实测）：表头略深、行底浅纸、焦点行与当前船卡同一档实金、细棕格线、深棕内框。
const TABLE_FILL: Color = Color("f0e4c8")
const HEADER_FILL: Color = Color("e6d4ae")
const FOCUS_FILL: Color = FleetPanelShell.PICKED_FILL
const HOVER_FILL: Color = Color(ParchmentSkin.LINE, 0.16)
const GRID: Color = Color("b89a64")
const SECONDARY_INK: Color = Color("f0e2c4")
const TABLE_EDGE: Color = Color("8a6a3c")
## 舱位条（定稿帧 19）：方角深色槽，已用段深棕、余量浅褐，外圈一道浅边。
const HOLD_EDGE: Color = Color("3b2613")
const HOLD_USED: Color = Color("574129")
const HOLD_FREE: Color = Color("caad7b")
const HOLD_RIM: Color = Color("eedebc")
const FOOT_GAP: float = 28.0

var shell: FleetPanelShell = FleetPanelShell.new()
var _spec: CargoBoardSpec
var _art: ArtResolver
var _row: int = 0
## 本次搬运数量：玩家输入过就沿用（同一船同一行），否则按行取默认。
var _step: int = 0
var _step_custom: bool = false
var _step_key: String = ""
var _cards: Array[Button] = []
var _rows: Array[Control] = []
var _unload: Array[Button] = []
var _load: Array[Button] = []
var _box: LineEdit
var _load_all: Button
var _row_scroll: ScrollContainer
var _rivets: Array[RivetScroll] = []
var _hovered_row: int = -1
var _row_scroll_top: int = 0
var _row_pinned_bottom: bool = false
var _row_keep_visible: bool = false
var _row_scroll_pending: bool = false
var _keep_scroll_ship: int = -1
var _keep_scroll_uid: int = -1
var _built_k: float = 1.0
## 按下“完成”进入退出／丢弃确认期间冻结面板：不再接焦点、点击或快捷键，确认提交后随确认一起收起。
var _frozen: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shell)
	shell.done_pressed.connect(_done)
	if host != null and not host.menu_requested.is_connected(_on_menu_requested):
		host.menu_requested.connect(_on_menu_requested)
	UiScale.listen(_rescale)
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		FleetPanelShell.open = is_visible_in_tree()
		if not visible:
			shell.title_bar(null)
	elif what == NOTIFICATION_EXIT_TREE:
		FleetPanelShell.open = false
		_keep_scroll_ship = -1
		_keep_scroll_uid = -1
	elif what == NOTIFICATION_PREDELETE:
		UiScale.unlisten(_rescale)
		if is_instance_valid(host) and host.menu_requested.is_connected(_on_menu_requested):
			host.menu_requested.disconnect(_on_menu_requested)


func _on_menu_requested(menu: MenuSpec) -> void:
	if not menu is CargoBoardSpec:
		_keep_scroll_ship = -1
		_keep_scroll_uid = -1


func present(menu: MenuSpec) -> bool:
	if HdMenuLayout.art == null or not menu is CargoBoardSpec:
		return false
	if host != null and not host.menu_requested.is_connected(_on_menu_requested):
		host.menu_requested.connect(_on_menu_requested)
	var next: CargoBoardSpec = menu as CargoBoardSpec
	var kept: bool = (
		_keep_scroll_uid >= 0
		and _keep_scroll_uid == next.ship_uid()
		and _keep_scroll_ship == next.ship
	)
	var same_ship: bool = (
		_spec != null
		and next.ship == _spec.ship
		and next.ship_uid() == _spec.ship_uid()
		and (kept or visible)
	)
	_keep_scroll_ship = -1
	_keep_scroll_uid = -1
	if same_ship:
		if not kept:
			_capture_row_scroll(false)
	else:
		_row = 0
		_step_custom = false
		_step_key = ""
		_row_scroll_top = 0
		_row_pinned_bottom = false
		_row_keep_visible = false
		_row_scroll_pending = false
	_spec = next
	_art = HdMenuLayout.art
	_frozen = false
	_hovered_row = -1
	shell.modulate = Color.WHITE
	_row = clampi(_row, 0, maxi(0, _rows_data().size() - 1))
	show()
	# 顶栏“港名－来源”（同帧 16、18：人事进写“人事”，船厂交付进写“造船厂”）。
	shell.title_bar(_spec.section)
	_rebuild()
	return true


func _rescale() -> void:
	if not visible or _spec == null:
		return
	_capture_row_scroll(true)
	_rebuild()


func _capture_row_scroll(for_rescale: bool) -> void:
	if not _row_scroll_pending:
		_row_pinned_bottom = false
		_row_keep_visible = false
		if not is_instance_valid(_row_scroll):
			_row_scroll_top = 0
			return
		var bar: VScrollBar = _row_scroll.get_v_scroll_bar()
		var top: float = float(_row_scroll.scroll_vertical)
		var bottom: float = top + _row_scroll.size.y
		_row_scroll_top = _row_scroll.scroll_vertical
		_row_pinned_bottom = (
			bar.max_value > bar.page + 0.5 and bar.value + bar.page >= bar.max_value - 1.0
		)
		if not _frozen and _row >= 0 and _row < _rows.size() and is_instance_valid(_rows[_row]):
			var focused: Control = _rows[_row]
			_row_keep_visible = (
				focused.position.y >= top - 0.5
				and focused.position.y + focused.size.y <= bottom + 0.5
			)
	if for_rescale and not _row_pinned_bottom:
		var old_k: float = _built_k if _built_k > 0.0 else _k()
		var new_k: float = _k()
		if not is_equal_approx(old_k, new_k):
			_row_scroll_top = roundi(float(_row_scroll_top) * new_k / old_k)


## 每答一次流程都会再问（重算后的积载表），先留着免得闪；取消后流程问丢弃或“可以吗？”，面板冻结垫在确认卡后面。
## 确认卡作答后不再续留：选“是”干净退出，选“否”由流程立刻重问 present() 重新展示并解冻。
func lingers(choice: Choice) -> bool:
	if host != null:
		HdNumberGhost.release_port(host)
	_keep_scroll_ship = -1
	_keep_scroll_uid = -1
	if _frozen:
		var resume_same_ship: bool = _will_resume_after_confirm(choice)
		_frozen = false
		shell.modulate = Color.WHITE
		if resume_same_ship:
			_keep_scroll_ship = _spec.ship
			_keep_scroll_uid = _spec.ship_uid()
			_capture_row_scroll(false)
		return false
	if choice.cancelled:
		_frozen = true
		_freeze()
		return true
	if _spec != null and CargoBoardSpec.command(choice) != CargoBoardSpec.Command.TAB:
		_keep_scroll_ship = _spec.ship
		_keep_scroll_uid = _spec.ship_uid()
		_capture_row_scroll(false)
	return true


## 退出确认作答后是否回到同一积载流程：0xd3 有余货时答否或取消均返回，0xdb 无余货时仅答否返回。
func _will_resume_after_confirm(choice: Choice) -> bool:
	if _spec == null:
		return false
	if _has_pool_cargo():
		return choice.cancelled or choice.value != 1
	return not choice.cancelled and choice.value == 0


func _has_pool_cargo() -> bool:
	if _spec == null:
		return false
	for item: Dictionary in _spec.board.get("pool", []):
		var amount: int = item.get("amount", 0)
		if amount > 0:
			return true
	return false


func keeps_for(kind: StringName) -> bool:
	if kind != &"pick" and not visible:
		_keep_scroll_ship = -1
		_keep_scroll_uid = -1
	return kind == &"confirm"


func _freeze() -> void:
	_hovered_row = -1
	_paint_rows()
	shell.modulate = Color(0.68, 0.68, 0.68, 1.0)
	for node: Node in shell.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for node: Node in shell.find_children("*", "ScrollContainer", true, false):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for row: Control in _rows:
		if is_instance_valid(row):
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_box):
		_box.editable = false
		_box.focus_mode = Control.FOCUS_NONE
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_freeze_rivets()
	_freeze_rivets.call_deferred()
	if is_inside_tree():
		var owner: Control = get_viewport().gui_get_focus_owner()
		if owner != null and is_ancestor_of(owner):
			owner.release_focus()


func _freeze_rivets() -> void:
	if not _frozen:
		return
	for rivets: RivetScroll in _rivets:
		if not is_instance_valid(rivets):
			continue
		for hint: FacilityScrollHint in [rivets.up, rivets.down]:
			if is_instance_valid(hint):
				hint.focus_mode = Control.FOCUS_NONE
				hint.mouse_filter = Control.MOUSE_FILTER_IGNORE


func spec() -> CargoBoardSpec:
	return _spec


func cards() -> Array[Button]:
	return _cards


func unload_buttons() -> Array[Button]:
	return _unload


func load_buttons() -> Array[Button]:
	return _load


func load_all_button() -> Button:
	return _load_all


func step_box() -> LineEdit:
	return _box


func step() -> int:
	return _step


func focus_row() -> int:
	return _row


func handle_input(event: InputEvent) -> bool:
	if (
		_frozen
		or _spec == null
		or not visible
		or host == null
		or not host.active
		or host.menu_id != _spec.id
	):
		return false
	var digit: String = HdEditableNumber.digit_char(event)
	if not digit.is_empty() and is_instance_valid(_box) and _box.editable and not _box.has_focus():
		NameText.focus(_box)
		_box.text = digit
		_box.caret_column = 1
		_on_step_text(digit)
		return true
	if digit == "0":
		return true
	if is_instance_valid(_box) and _box.has_focus() and event is InputEventKey:
		return false
	var action: StringName = _action_of(event)
	match action:
		&"app_up", &"app_down":
			_set_row(_row + (-1 if action == &"app_up" else 1), true)
		&"app_left", &"app_right", &"app_confirm":
			_move(_row, action != &"app_left")
		&"app_page_up", &"app_page_down":
			_tab(_spec.ship + (-1 if action == &"app_page_up" else 1))
		_:
			return false
	return true


## 本屏认的键：↑↓ 换行、←→ 卸下／装上、确认键装上、PageUp／PageDown 换船（鼠标确认不算，由按钮自己接）。
func _action_of(event: InputEvent) -> StringName:
	for action: StringName in [
		&"app_up", &"app_down", &"app_left", &"app_right", &"app_page_up", &"app_page_down"
	]:
		if GameInputActions.pressed(event, action, true):
			return action
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		return &"app_confirm"
	return &""


func _k() -> float:
	return UiScale.factor / 1.5


func _ships() -> Array:
	return _spec.board.get("ships", []) if _spec != null else []


func _ship_data() -> Dictionary:
	var ships: Array = _ships()
	if _spec == null or _spec.ship < 0 or _spec.ship >= ships.size():
		return {}
	return ships[_spec.ship]


func _rows_data() -> Array:
	return _ship_data().get("rows", [])


func _rebuild() -> void:
	# RC-452（用户 12-05）：放不下就整屏等比缩小到放得下；先撤销上次缩放，排完（各出口）再按需缩。
	PanelFit.reset(self)
	_fit_when_ready.call_deferred()
	if not visible or _spec == null:
		return
	var k: float = _k()
	_built_k = k
	var body: Control = shell.build(_art, host.label(TextRef.ui("fleet.cargo.title")), k)
	_cards.clear()
	_rows.clear()
	_unload.clear()
	_load.clear()
	_rivets.clear()
	_row_scroll = null
	_hovered_row = -1
	_box = null
	_ship_cards(body, k)
	_table(body, k)
	_footer(body, k)
	FleetPanelShell.thin_text(body, k)
	shell.set_done_text(host.label(TextRef.ui("fleet.panel.done")))
	_set_row(_row)
	if _frozen:
		_freeze()


## 上排船卡：线稿、船名、“已用 a / b”、舱位条；选中金底。多于四条时整排可横向滚动。
func _ship_cards(body: Control, k: float) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Ships"
	row.add_theme_constant_override(&"separation", roundi(CARD_GAP * k))
	var ships: Array = _ships()
	if ships.size() > 4:
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.name = "ShipScroll"
		scroll.position = CARDS.position * k
		scroll.size = CARDS.size * k
		body.add_child(scroll)
		scroll.add_child(row)
		# 长列表统一翻页铆扣（UI-15，用户 11-21 再定）：左右沿正中，点一下翻一张船卡。
		_rivets.append(RivetScroll.attach(scroll, _art, true, (CARD_WIDTH + CARD_GAP) * k))
	else:
		row.position = CARDS.position * k
		row.size = CARDS.size * k
		body.add_child(row)
	for index: int in ships.size():
		var entry: Dictionary = ships[index]
		var card: Button = _card(index, entry, k)
		row.add_child(card)
		_cards.append(card)


func _card(index: int, data: Dictionary, k: float) -> Button:
	var card: Button = Button.new()
	card.name = "Ship%d" % index
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = Vector2(CARD_WIDTH, CARDS.size.y) * k
	FleetPanelShell.card_style(card, k, index == _spec.ship)
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 14 * k
	box.offset_right = -14 * k
	box.add_theme_constant_override(&"separation", roundi(14 * k))
	card.add_child(box)
	box.add_child(_thumb(_ship_type(data), k))
	var text: VBoxContainer = VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", roundi(4 * k))
	box.add_child(text)
	var name: Label = HdWidgets.line(text, _ship_name(index), 30, ParchmentSkin.INK, k)
	name.name = "Name"
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	TextFit.apply(name, TextFit.Mode.SHRINK)
	var used: int = data.get("used", 0)
	var capacity: int = data.get("capacity", 0)
	var count: Label = HdWidgets.line(
		text, host.label(TextRef.ui("fleet.cargo.used", [used, capacity])), 26, ParchmentSkin.INK, k
	)
	count.name = "Used"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 三位数舱位（“已用 98 / 140”）在 1920 档会顶出卡边：放不下就缩字。
	TextFit.apply(count, TextFit.Mode.SHRINK)
	var bar: Control = _hold_bar(used, capacity, CARD_BAR * k, k)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	text.add_child(bar)
	card.pressed.connect(func() -> void: _tab(index))
	return card


func _ship_name(index: int) -> String:
	if index < 0 or index >= _spec.ship_names.size():
		return ""
	return host.label(_spec.ship_names[index])


## 船型取自选船名单的船况卡（与船卡同序：名单就是各活动船）。
func _ship_type(data: Dictionary) -> int:
	var uid: int = data.get("uid", -1)
	for index: int in _spec.options.size():
		if _spec.options[index].value == uid:
			var detail: Dictionary = _spec.row(index)
			return detail.get("ship_type", -1)
	return -1


func _thumb(type_id: int, k: float) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.name = "Picture"
	rect.texture = ShipArt.thumbnail(_art, type_id) if type_id >= 0 else null
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = CARD_PICTURE * k
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 定稿帧 19 船头朝右（同 18）；线稿船头朝左，水平翻转。
	rect.flip_h = true
	if rect.texture != null:
		ShipArt.fit(rect, CARD_PICTURE * k)
		RosterBoard._ink(rect)
	return rect


## 搬运表：表头一行，下面每种货一行；行多时表身可滚。
func _table(body: Control, k: float) -> void:
	var frame: Panel = Panel.new()
	frame.name = "Table"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = TABLE.position * k
	frame.size = TABLE.size * k
	frame.add_theme_stylebox_override(
		&"panel", FleetPanelShell._flat(TABLE_FILL, GRID, maxf(1.0, roundf(2 * k)), 2 * k)
	)
	body.add_child(frame)
	frame.add_child(_header(k))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "RowScroll"
	scroll.follow_focus = true
	var room: float = TABLE.size.y - HEADER_HEIGHT
	var visible_rows: int = maxi(1, floori(room / ROW_HEIGHT))
	var rows: Array = _rows_data()
	# 行多于一屏（6 行）时上下各让出一条铆扣带：行区少一行、按整行高，铆扣钉在带里正中，不压圆钮
	# （UI-15，用户 11-21 再定；主导 11-22 要求铆扣不与行内控件相叠）。
	var band: float = 0.0
	if rows.size() > visible_rows:
		visible_rows = maxi(1, visible_rows - 1)
		band = (room - visible_rows * ROW_HEIGHT) * 0.5
	scroll.position = Vector2(0, HEADER_HEIGHT + band) * k
	scroll.size = Vector2(TABLE.size.x, visible_rows * ROW_HEIGHT if band > 0.0 else room) * k
	frame.add_child(scroll)
	_row_scroll = scroll
	var rivets: RivetScroll = RivetScroll.attach(scroll, _art, false, visible_rows * ROW_HEIGHT * k)
	rivets.outset = band * 0.5 * k
	_rivets.append(rivets)
	var list: VBoxContainer = VBoxContainer.new()
	list.name = "Rows"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 0)
	scroll.add_child(list)
	for index: int in rows.size():
		var entry: Dictionary = rows[index]
		var line: Control = _goods_row(index, entry, k)
		list.add_child(line)
		_rows.append(line)
	if _row_pinned_bottom or _row_scroll_top > 0 or _row_keep_visible:
		_row_scroll_pending = true
		scroll.scroll_vertical = _row_scroll_top
		_restore_row_scroll.call_deferred(
			scroll, _row_scroll_top, _row_pinned_bottom, _row_keep_visible
		)
	else:
		_row_scroll_pending = false
	for at: int in range(1, COLUMNS.size() - 1):
		var grid: ColorRect = ColorRect.new()
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.color = GRID
		grid.position = Vector2(COLUMNS[at] * k, 0)
		grid.size = Vector2(maxf(1.0, roundf(k)), TABLE.size.y * k)
		frame.add_child(grid)
	# 内框：一圈深棕细线把表头与行区框在一起，盖在行与格线之上（只画边、不填底）。
	var edge: Panel = Panel.new()
	edge.name = "TableEdge"
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line: StyleBoxFlat = FleetPanelShell._flat(
		Color.TRANSPARENT, TABLE_EDGE, maxf(1.0, roundf(2 * k)), 2 * k
	)
	line.draw_center = false
	edge.add_theme_stylebox_override(&"panel", line)
	frame.add_child(edge)
	var under: ColorRect = ColorRect.new()
	under.name = "HeaderRule"
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.color = TABLE_EDGE
	under.position = Vector2(0, HEADER_HEIGHT * k)
	under.size = Vector2(TABLE.size.x * k, maxf(1.0, roundf(k)))
	frame.add_child(under)


## 搬运表重建后恢复滚动偏移或触底状态，并保证原先可见的焦点行在变倍率后仍留在视野内。
func _restore_row_scroll(
	scroll: ScrollContainer, target_top: int, pin_bottom: bool, keep_row_visible: bool
) -> void:
	if not is_instance_valid(scroll) or scroll != _row_scroll:
		return
	_row_scroll_pending = false
	_row_pinned_bottom = false
	_row_keep_visible = false
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var max_scroll: int = maxi(0, roundi(bar.max_value - bar.page))
	scroll.scroll_vertical = max_scroll if pin_bottom else clampi(target_top, 0, max_scroll)
	if keep_row_visible and _row >= 0 and _row < _rows.size() and is_instance_valid(_rows[_row]):
		_ensure_row_visible(scroll, _rows[_row])
	var rivets: RivetScroll = scroll.get_node_or_null(^"Rivets") as RivetScroll
	if rivets != null:
		rivets.refresh()


## 按滚动区局部坐标把目标行滚入视野，避免整屏 PanelFit 缩放时 ensure_control_visible 步长偏短。
func _ensure_row_visible(scroll: ScrollContainer, focused: Control) -> void:
	if not is_instance_valid(scroll) or not is_instance_valid(focused):
		return
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var max_scroll: int = maxi(0, roundi(bar.max_value - bar.page))
	var top: float = float(scroll.scroll_vertical)
	var bottom: float = top + scroll.size.y
	var row_top: float = focused.position.y
	var row_bottom: float = row_top + focused.size.y
	if row_top < top - 0.5:
		scroll.scroll_vertical = clampi(floori(row_top), 0, max_scroll)
	elif row_bottom > bottom + 0.5:
		scroll.scroll_vertical = clampi(ceili(row_bottom - scroll.size.y), 0, max_scroll)


## 舱位条（定稿帧 19）：方角，外圈浅边、内圈深边，已用段深棕、余量浅褐。
static func _hold_bar(value: int, total: int, side: Vector2, k: float) -> Control:
	var rim: float = maxf(1.0, roundf(k))
	var back: Panel = Panel.new()
	back.name = "Bar"
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.custom_minimum_size = side
	back.size = side
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var outer: StyleBoxFlat = FleetPanelShell._flat(HOLD_FREE, HOLD_EDGE, rim, 0.0)
	outer.set_expand_margin_all(rim)
	outer.shadow_color = HOLD_RIM
	outer.shadow_size = roundi(rim)
	back.add_theme_stylebox_override(&"panel", outer)
	var fill: ColorRect = ColorRect.new()
	fill.name = "Fill"
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.color = HOLD_USED
	var ratio: float = clampf(float(value) / float(total), 0.0, 1.0) if total > 0 else 0.0
	fill.position = Vector2(rim, rim)
	fill.size = Vector2(maxf(0.0, (side.x - rim * 2) * ratio), side.y - rim * 2)
	back.add_child(fill)
	return back


func _header(k: float) -> Control:
	var head: Panel = Panel.new()
	head.name = "Header"
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.size = Vector2(TABLE.size.x, HEADER_HEIGHT) * k
	head.add_theme_stylebox_override(&"panel", FleetPanelShell._flat(HEADER_FILL, GRID, 0.0, 0.0))
	var texts: Array[String] = [
		host.label(TextRef.ui("fleet.cargo.goods")),
		host.label(TextRef.ui("fleet.cargo.pending")),
		(
			"◀ %s　　%s ▶"
			% [
				host.label(TextRef.ui("fleet.cargo.unload")),
				host.label(TextRef.ui("fleet.cargo.load"))
			]
		),
		_ship_name(_spec.ship),
	]
	for at: int in texts.size():
		var label: Label = HdWidgets.line(head, texts[at], HEADER_SIZE, ParchmentSkin.INK, k)
		label.name = "Head%d" % at
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = Vector2(COLUMNS[at], 0) * k
		label.size = Vector2(COLUMNS[at + 1] - COLUMNS[at], HEADER_HEIGHT) * k
		TextFit.apply(label, TextFit.Mode.SHRINK)
	return head


func _goods_row(index: int, data: Dictionary, k: float) -> Control:
	var line: Panel = Panel.new()
	line.name = "Row%d" % index
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.custom_minimum_size = Vector2(TABLE.size.x, ROW_HEIGHT) * k
	line.gui_input.connect(
		func(event: InputEvent) -> void:
			if _frozen:
				return
			var left_click: bool = (
				event is InputEventMouseButton
				and (event as InputEventMouseButton).pressed
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
			)
			var touch: bool = (
				event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed
			)
			if left_click or touch:
				_set_row(index)
	)
	line.mouse_entered.connect(_set_hover_row.bind(index))
	line.mouse_exited.connect(
		func() -> void:
			if _hovered_row == index:
				_set_hover_row(-1)
	)
	var name: String = (
		host.label(_spec.item_names[index]) if index < _spec.item_names.size() else ""
	)
	var pending: int = data.get("pending", 0)
	var amount: int = data.get("amount", 0)
	var cells: Array[String] = [name, str(pending), "", str(amount)]
	for at: int in cells.size():
		if at == 2:
			continue
		var label: Label = HdWidgets.line(line, cells[at], BODY_SIZE, ParchmentSkin.INK, k)
		label.name = ["Goods", "Pending", "", "Aboard"][at]
		label.horizontal_alignment = (
			HORIZONTAL_ALIGNMENT_LEFT if at == 0 else HORIZONTAL_ALIGNMENT_CENTER
		)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var left: float = COLUMNS[at] + (64.0 if at == 0 else 0.0)
		label.position = Vector2(left, 0) * k
		label.size = Vector2(COLUMNS[at + 1] - left, ROW_HEIGHT) * k
		TextFit.apply(label, TextFit.Mode.SHRINK)
	var unload: Button = _coin(false, k)
	unload.position = Vector2(UNLOAD_X - COIN * 0.5, (ROW_HEIGHT - COIN) * 0.5) * k
	unload.disabled = amount <= 0
	_dim_when_disabled(unload)
	unload.pressed.connect(func() -> void: _move(index, false))
	line.add_child(unload)
	_unload.append(unload)
	var load: Button = _coin(true, k)
	load.position = Vector2(LOAD_X - COIN * 0.5, (ROW_HEIGHT - COIN) * 0.5) * k
	var limit: int = data.get("limit", -1)
	load.disabled = pending <= 0 or limit <= amount
	_dim_when_disabled(load)
	load.pressed.connect(func() -> void: _move(index, true))
	line.add_child(load)
	_load.append(load)
	return line


## 金色圆钮（卸下 ←、装上 →）：有金币钮切图就用，缺图时程序画同色实心圆（同 FleetPanelShell.round_step）。
func _coin(load: bool, k: float) -> Button:
	var coin: Button = FleetPanelShell.round_step(_art, 1 if load else -1, COIN * k, k)
	coin.name = "Load" if load else "Unload"
	coin.text = "→" if load else "←"
	coin.add_theme_font_size_override(&"font_size", TextFit.font_size(24, k))
	coin.custom_minimum_size = Vector2.ONE * COIN * k
	coin.size = Vector2.ONE * COIN * k
	return coin


## 定稿帧 19 的圆钮都是金色：不能搬的钮仍用金币样式，只淡一半，不换成灰钮。
static func _dim_when_disabled(coin: Button) -> void:
	coin.add_theme_stylebox_override(&"disabled", coin.get_theme_stylebox(&"normal"))
	coin.modulate.a = 0.5 if coin.disabled else 1.0


## 页脚：左“船名 已用 a / b”加舱位条；右下“全部装上”木牌（暂存空时灰掉）、金色“完成”。
func _footer(body: Control, k: float) -> void:
	var ship: Dictionary = _ship_data()
	var used: int = ship.get("used", 0)
	var capacity: int = ship.get("capacity", 0)
	var note: Label = shell.footer_note(
		host.label(TextRef.ui("fleet.cargo.footer", [_ship_name(_spec.ship), used, capacity]))
	)
	if note != null:
		# 页脚字随后由 thin_text 换成细字（空格加宽），按那个字体量宽再留 FOOT_GAP，免得条贴住“140”
		# （主导 11-22）。
		var font: FontVariation = FontVariation.new()
		font.base_font = UiSkinHd.font(false)
		font.variation_embolden = FleetPanelShell.TEXT_EMBOLDEN
		font.spacing_space = roundi(FleetPanelShell.TEXT_SPACE * k)
		var size: int = note.get_theme_font_size(&"font_size")
		var width: float = font.get_string_size(note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var bar: Control = _hold_bar(used, capacity, FOOT_BAR * k, k)
		bar.name = "FootBar"
		bar.position = Vector2(
			note.position.x + width + FOOT_GAP * k,
			note.position.y + (note.size.y - FOOT_BAR.y * k) * 0.5
		)
		body.add_child(bar)
	_load_all = Button.new()
	_load_all.name = "LoadAll"
	_load_all.position = LOAD_ALL.position * k
	_load_all.size = LOAD_ALL.size * k
	_load_all.custom_minimum_size = LOAD_ALL.size * k
	ParchmentSkin.button(_load_all, _art, "quiet", TextFit.font_size(30, k))
	_wood_plate(_load_all)
	_load_all.text = host.label(TextRef.ui("fleet.cargo.load_all"))
	var pool: Array = _spec.board.get("pool", [])
	_load_all.disabled = pool.is_empty() or _spec.ship_uid() < 0
	_load_all.pressed.connect(_on_load_all)
	body.add_child(_load_all)


## “全部装上”的深棕铆钉木牌（fleet.secondary.*，同帧 17“撤销上一条”）；缺图时保留 parchment.quiet。
func _wood_plate(target: Button) -> void:
	if not HdWidgets.has_cut(_art, "fleet.secondary.normal"):
		return
	var states: Dictionary[StringName, String] = {
		&"normal": "normal",
		&"focus": "normal",
		&"hover": "hover",
		&"pressed": "pressed",
		&"hover_pressed": "pressed",
		&"disabled": "disabled",
	}
	for state: StringName in states:
		var key: String = "fleet.secondary." + states[state]
		if not HdWidgets.has_cut(_art, key):
			key = "fleet.secondary.normal"
		var style: StyleBoxTexture = StyleBoxTexture.new()
		style.texture = HdWidgets._texture(_art, key)
		style.set_content_margin_all(0)
		target.add_theme_stylebox_override(state, style)
	for ink: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
		target.add_theme_color_override(ink, SECONDARY_INK)
	target.add_theme_color_override(&"font_focus_color", SECONDARY_INK)


func _set_hover_row(index: int) -> void:
	var target: int = -1 if _frozen else index
	if target == _hovered_row:
		return
	_hovered_row = target
	_paint_rows()


func _paint_rows() -> void:
	for at: int in _rows.size():
		if not is_instance_valid(_rows[at]):
			continue
		var fill: Color = Color.TRANSPARENT
		if at == _row:
			fill = FOCUS_FILL
		elif not _frozen and at == _hovered_row:
			fill = HOVER_FILL
		(_rows[at] as Panel).add_theme_stylebox_override(
			&"panel", FleetPanelShell._flat(fill, GRID, 0.0, 0.0)
		)


## 焦点行：金底，两钮之间放数量框（本次搬运数量）。
func _set_row(index: int, ensure_visible: bool = false) -> void:
	var rows: Array = _rows_data()
	if rows.is_empty():
		_row = 0
		return
	_row = clampi(index, 0, rows.size() - 1)
	var key: String = "%d:%d" % [_spec.ship_uid(), _row]
	if key != _step_key:
		_step_key = key
		_step_custom = false
	if not _step_custom:
		_step = _default_step(_row)
	var k: float = _k()
	_paint_rows()
	if ensure_visible and is_instance_valid(_row_scroll) and _row < _rows.size():
		_ensure_row_visible(_row_scroll, _rows[_row])
	if is_instance_valid(_box):
		_box.get_parent().remove_child(_box)
		_box.queue_free()
	_box = LineEdit.new()
	_box.name = "StepBox"
	_box.text = str(_step)
	_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.max_length = 4
	# LineEdit 默认最少四个字宽，会撑出框外盖住“装上”钮；宽度只听 STEP_BOX。
	_box.add_theme_constant_override(&"minimum_character_width", 0)
	_box.expand_to_text_length = false
	_box.custom_minimum_size = STEP_BOX * k
	_box.size = STEP_BOX * k
	_box.position = (
		Vector2((UNLOAD_X + LOAD_X) * 0.5 - STEP_BOX.x * 0.5, (ROW_HEIGHT - STEP_BOX.y) * 0.5) * k
	)
	_box.add_theme_font_override(&"font", UiSkinHd.font(false))
	_box.add_theme_font_size_override(&"font_size", TextFit.font_size(24, k))
	_box.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	_box.add_theme_stylebox_override(
		&"normal", FleetPanelShell._flat(TABLE_FILL, GRID, maxf(1.0, roundf(k)), 2 * k)
	)
	_box.add_theme_stylebox_override(
		&"focus", FleetPanelShell._flat(Color.WHITE, GRID, maxf(1.0, roundf(2 * k)), 2 * k)
	)
	_box.text_changed.connect(_on_step_text)
	_box.focus_exited.connect(func() -> void: _box.text = str(_step))
	_box.text_submitted.connect(func(_text: String) -> void: _box.release_focus())
	_box.gui_input.connect(_on_box_input)
	_rows[_row].add_child(_box)
	# 尺寸放在样式与最少字宽都设好、进了场景之后再定：先定的话会按 LineEdit 默认最小宽撑开，之后不再缩回。
	_box.size = STEP_BOX * k


## 默认本次搬运数量：暂存里有这种货就取“装上”能搬的量，否则取船上这种货（供卸下）；至少 1。
func _default_step(index: int) -> int:
	var rows: Array = _rows_data()
	if index < 0 or index >= rows.size():
		return 1
	var data: Dictionary = rows[index]
	var pending: int = data.get("pending", 0)
	var amount: int = data.get("amount", 0)
	var limit: int = data.get("limit", -1)
	if pending > 0 and limit > amount:
		return maxi(1, mini(pending, limit - amount))
	return maxi(1, amount)


func _on_step_text(text: String) -> void:
	var digits: String = ""
	for ch: String in text:
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits != text:
		_box.text = digits
		_box.caret_column = digits.length()
	_step = maxi(1, digits.to_int())
	_step_custom = true


func _on_box_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not (event as InputEventMouseButton).pressed:
		return
	var wheel: int = (event as InputEventMouseButton).button_index
	if wheel in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_step = maxi(1, _step + (1 if wheel == MOUSE_BUTTON_WHEEL_UP else -1))
		_step_custom = true
		_box.text = str(_step)
		_box.accept_event()


## 一枚圆钮：这艘船上这种货的总量加减本次搬运数量（流程夹在 0..上限）。点别的行的钮先把焦点移过去，
## 用那一行的默认数量。
func _move(index: int, load: bool) -> void:
	if _frozen or host == null or not host.active or _spec == null or host.menu_id != _spec.id:
		return
	var rows: Array = _rows_data()
	if index < 0 or index >= rows.size():
		return
	if index != _row:
		_set_row(index)
	var data: Dictionary = rows[index]
	var amount: int = data.get("amount", 0)
	var target: int = amount + _step if load else amount - _step
	host.submit(CargoBoardSpec.set_amount(index, maxi(0, target)))


func _tab(index: int) -> void:
	if _frozen or host == null or not host.active or _spec == null or host.menu_id != _spec.id:
		return
	var ships: Array = _ships()
	if ships.is_empty():
		return
	var at: int = clampi(index, 0, ships.size() - 1)
	if at == _spec.ship:
		return
	host.submit(CargoBoardSpec.tab(at))


func _on_load_all() -> void:
	if _frozen or host == null or not host.active or _spec == null or host.menu_id != _spec.id:
		return
	host.submit(CargoBoardSpec.load_all())


func _done() -> void:
	if _frozen or host == null or not host.active or _spec == null or host.menu_id != _spec.id:
		return
	host.cancel()
