# A3 码-04 补给表一屏（定稿帧 15）：工作台大面板，卷轴标题“补给”；左上“装上｜卸下”页签；表头四项
# （图标、名称、单价）与“舱位”；每船一行：船图线稿、船名与船型、四格现有份数、舱位条与“已用／容量”；
# 左下一键补给与右下“本次花费　现金”。接管 SupplyTableSpec：点格交回格号，点页签交回 TOGGLE，返回走取消。
# 选格后规则层照旧弹数量框：表留在画面上（只看不能点），数量卡贴在表右侧（beside），成交后表重画。
class_name SupplyTableView
extends UiScreen

## 1920 设计值（定稿帧 15）：面板、数量卡左上与宽。
## 面板下沿让出左下提示条（提示条顶约 1012）。
const PANEL: Rect2 = Rect2(24, 140, 1230, 856)
## 数量卡用紧凑数量框 A（减 数字 加一行约 556 宽），比定稿帧 15 的 496 宽，表相应收窄让位；
## 顶边压低到店员脸下方（主导 11-20：别压住店员的脸）。
const CARD: Rect2 = Rect2(1272, 560, 624, 0)
const SHIP_COLUMN: float = 300.0
## 窄档让位时船名列与列间距的下限（1920 设计单位）。
const SHIP_COLUMN_MIN: float = 200.0
const CELL_GAP_MIN: float = 12.0
## 舱位条最短（窄档让位时）。
const BAR_MIN: float = 110.0
## 船型小字字号、船图与船名的间距。
const TYPE_SIZE: int = 22
const SHIP_TEXT_GAP: float = 16.0
## 表右缘与数量卡左缘的间距（屏幕像素，各档一样，主导 11-20）。
const ROOM_GAP: float = 16.0
const SHIP_PICTURE: Vector2 = Vector2(150, 84)
const CELL: Vector2 = Vector2(120, 60)
const CELL_GAP: float = 30.0
const BAR: Vector2 = Vector2(190, 22)
const ROW_HEIGHT: float = 150.0
## 铆扣带最窄高度（1920 设计值）：每行上下本有留白、格子居中，带窄一点铆扣也压不到格子。
const RIVET_BAND: float = 16.0
const ICON: float = 30.0
const GOLD: Color = Color("d4a531")
const TRACK: Color = Color("2e2418")
const FILL: Color = Color("d9a640")
## 表头图标（定稿帧 15）。资材、炮弹暂用耐久、火炮图标（说明 D6，主导 11-20 定不补图）。
const ICONS: Dictionary[StringName, String] = {
	&"water": "parchment.loss.water",
	&"food": "parchment.loss.food",
	&"materials": "icon.status.durability",
	&"ammunition": "icon.status.cannon",
}

var _spec: SupplyTableSpec
var _art: ArtResolver
var _cells: Array[Button] = []
var _tabs: HdTabs
var _quick: Button
var _current: int = 0
## 表右缘不得超过这里（屏幕像素，数量卡左缘减间距）；-1 表示不限。界面倍率变了就重算。
var _right_limit: float = -1.0
## 本次排版用的船名列宽与列间距（窄档让位时比常量小）。
var _ship_column: float = SHIP_COLUMN
var _gap: float = CELL_GAP
var _bar: float = BAR.x
var _limit_factor: float = 0.0
## 正在等这张表作答（选格、页签、返回）；作答后表留着给数量卡垫底，但不再接点击。
var _live: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(_rebuild)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is SupplyTableSpec or HdMenuLayout.art == null:
		return false
	if host != null and not host.menu_requested.is_connected(_other_menu):
		host.menu_requested.connect(_other_menu)
	_spec = menu as SupplyTableSpec
	_art = HdMenuLayout.art
	_current = maxi(0, _spec.focus)
	_live = true
	show()
	_rebuild()
	return true


## 别的菜单来了（离开补给、设施根菜单）：表收起。
func _other_menu(menu: MenuSpec) -> void:
	if not menu is SupplyTableSpec:
		_live = false
		hide()


## 选了格或页签后留着（数量卡垫底、重画前不闪）；买不起一份时规则层要先说一句单价，表让开。
## 数量框作答（确认或取消）后照旧留着，规则层随即重问这张表。
func lingers(choice: Choice) -> bool:
	if not _live:
		return true
	_live = false
	if choice.cancelled:
		return false
	return not _short_of_money(choice.value)


## A3 码-04：选格后的数量卡贴在表右侧，表垫在底下不收；页签与预设重问时也不闪。
func keeps_for(kind: StringName) -> bool:
	return kind in [&"number", &"menu"]


func _short_of_money(index: int) -> bool:
	if _spec == null or _spec.dumping or index < 0 or index >= _spec.cells.size():
		return false
	var cell: Dictionary = _spec.cells[index]
	var price: int = cell.get("price", 0)
	return price > 0 and IntOps.s32(_spec.money) < price


## RC-355（主导 11-22）：提示条照定稿帧 15 放右下角，不压面板左下角。
func hints_right() -> bool:
	return true


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func spec() -> SupplyTableSpec:
	return _spec


func cells() -> Array[Button]:
	return _cells


func current() -> int:
	return _current


## 数量卡摆位：表在场时返回表右侧数量卡的位置与宽度（高为 0）；不在场返回空矩形。
static func beside(ui: GameUi) -> Rect2:
	var view: SupplyTableView = A3Screens.of(ui).supply_table
	if not is_instance_valid(view) or not view.visible:
		return Rect2()
	var k: float = view._k()
	return Rect2(CARD.position * k, CARD.size * k)


## 数量卡摆好后调用：卡的左缘 card_left 压到表时把表右缘收到卡左边 GAP 以外，并重排。
static func make_room(ui: GameUi, card_left: float) -> void:
	var view: SupplyTableView = A3Screens.of(ui).supply_table
	if not is_instance_valid(view) or not view.visible:
		return
	var limit: float = card_left - ROOM_GAP
	if view._limit_factor == UiScale.factor and view._right_limit >= 0.0:
		limit = minf(limit, view._right_limit)
	var bench: Control = view.get_node_or_null(^"Bench") as Control
	if bench != null and bench.get_global_rect().end.x <= limit + 0.5:
		return
	view._right_limit = limit
	view._limit_factor = UiScale.factor
	view._rebuild()


## 方向键在格间移动（到头不绕），LB/RB（翻页键）切页签，确认键改数量。
func handle_input(event: InputEvent) -> bool:
	if not _live or _cells.is_empty():
		return false
	var kinds: int = HarborRules.KINDS.size()
	if _quick_input(event, kinds):
		return true
	var moves: Dictionary[StringName, int] = {
		&"app_left": -1, &"app_right": 1, &"app_up": -kinds, &"app_down": kinds
	}
	for action: StringName in moves:
		if GameInputActions.pressed(event, action, true):
			var next: int = _current + moves[action]
			var sideways: bool = absi(moves[action]) == 1
			var same_row: bool = IntOps.div_trunc(next, kinds) == IntOps.div_trunc(_current, kinds)
			if next >= 0 and next < _cells.size() and (not sideways or same_row):
				_focus(next)
			return true
	for action: StringName in [&"app_page_up", &"app_page_down"]:
		if GameInputActions.pressed(event, action, true):
			_toggle()
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		_pick(_current)
		return true
	return false


func _quick_input(event: InputEvent, kinds: int) -> bool:
	if is_instance_valid(_quick):
		if _quick.has_focus():
			if GameInputActions.pressed(event, &"app_up", true):
				_focus(_current)
				return true
			if (
				GameInputActions.pressed(event, &"app_confirm")
				and not event is InputEventMouseButton
			):
				_open_quick()
				return true
		elif (
			_current + kinds >= _cells.size() and GameInputActions.pressed(event, &"app_down", true)
		):
			_quick.grab_focus()
			return true
	return false


func _k() -> float:
	return UiScale.factor / 1.5


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	var k: float = _k()
	size = get_viewport_rect().size
	_cells.clear()
	_quick = null
	var panel: Rect2 = _panel_rect(k)
	var bench: PanelContainer = HdWorkbench.build(
		self, _art, host.label(TextRef.ui("harbor.table.title")), k
	)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", roundi(10 * k))
	bench.add_child(column)
	var labels: PackedStringArray = [
		host.label(TextRef.ui("supply.load")), host.label(TextRef.ui("supply.dump"))
	]
	_tabs = HdTabs.make(_art, labels, k, 1 if _spec.dumping else 0)
	_tabs.name = "Tabs"
	_tabs.changed.connect(func(_index: int) -> void: _toggle())
	for tab: Button in _tabs.tabs:
		tab.focus_mode = Control.FOCUS_NONE
	column.add_child(_tabs)
	column.add_child(_header(k))
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override(&"separation", 0)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index: int in _spec.ships.size():
		if index > 0:
			HdWidgets.rule(rows, _art, k)
		rows.add_child(_ship_row(_spec.ships[index], k))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "ShipScroll"
	scroll.follow_focus = true
	scroll.add_child(rows)
	column.add_child(scroll)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)
	var foot: Control = _footer(k)
	column.add_child(foot)
	_fit_rows(bench, column, scroll, rows, panel.size.y * k, k)
	HdWorkbench.place(self, panel, k)
	if _cells.is_empty():
		return
	if _live:
		_focus(clampi(_current, 0, _cells.size() - 1))
	else:
		# 数量卡在场时重排（让位）：只画选中框，不抢数量框的焦点。
		for at: int in _cells.size():
			_dress(_cells[at], at == _current)


## 面板矩形（1920 设计单位）：数量卡压到表时按 _right_limit 收窄——先收船名列多出的空白（至少放得下
## 船图与最长的船型小字，1280 档也不带省略号），再缩舱位条，最后收列间距。
## RC-355（UI-15 翻页铆扣）：船多时（最多 10 条）行区放不下就少放一行、按整行高，上下让出铆扣带挂
## RivetScroll，不出滚动条、表不伸出屏幕（同帧 19 积载、帧 17 队形）。放得下时照原样，行区按内容高。
func _fit_rows(
	bench: PanelContainer,
	column: VBoxContainer,
	scroll: ScrollContainer,
	rows: VBoxContainer,
	height: float,
	k: float
) -> void:
	var gap: float = float(column.get_theme_constant(&"separation"))
	var used: float = bench.get_theme_stylebox(&"panel").get_minimum_size().y
	for child: Node in column.get_children():
		if child != scroll and child is Control:
			used += (child as Control).get_combined_minimum_size().y
	used += gap * (column.get_child_count() - 1)
	var room: float = maxf(ROW_HEIGHT * k, height - used)
	var total: float = rows.get_combined_minimum_size().y
	var rivets: RivetScroll = RivetScroll.attach(scroll, _art)
	if total <= room + 0.5:
		scroll.custom_minimum_size.y = total
		return
	# 行高、分隔线高按控件实际取整算，1280 档也整行放下、末行不被截（同帧 17 队形，主导 11-22）。
	var rule: float = ceilf(maxf(2.0, 4 * k))
	var pitch: float = ceilf(ROW_HEIGHT * k) + rule
	# 能整行放下几行就放几行；剩下的空不够上下两条铆扣带时再少放一行（10 条船 1920 档也能放三行）。
	var shown: int = maxi(1, floori((room + rule) / pitch))
	if room - (shown * pitch - rule) < 2.0 * RIVET_BAND * k:
		shown = maxi(1, shown - 1)
	var view: float = shown * pitch - rule
	var band: float = (room - view) * 0.5
	scroll.custom_minimum_size.y = view
	for at: int in [column.get_children().find(scroll), column.get_children().find(scroll) + 2]:
		var strip: Control = Control.new()
		strip.name = "RivetBand"
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.custom_minimum_size.y = maxf(0.0, band - gap)
		column.add_child(strip)
		column.move_child(strip, at)
	rivets.step = shown * pitch
	rivets.outset = band * 0.5


func _panel_rect(k: float) -> Rect2:
	var panel: Rect2 = PANEL
	var ship_need: float = maxf(SHIP_COLUMN_MIN, _ship_need(k))
	_ship_column = maxf(SHIP_COLUMN, ship_need)
	_gap = CELL_GAP
	_bar = BAR.x
	var room: float = PANEL.size.x
	if _right_limit >= 0.0 and _limit_factor == UiScale.factor and k > 0.0:
		room = minf(room, _right_limit / k - PANEL.position.x)
	var deficit: float = _content_width() - room
	if deficit > 0.0:
		var from_ship: float = clampf(_ship_column - ship_need, 0.0, deficit)
		_ship_column -= from_ship
		deficit -= from_ship
		var from_bar: float = clampf(_bar - BAR_MIN, 0.0, deficit)
		_bar -= from_bar
		deficit -= from_bar
		var gaps: float = HarborRules.KINDS.size() + 1.0
		_gap = maxf(CELL_GAP_MIN, CELL_GAP - deficit / gaps)
	panel.size.x = room
	return panel


## 一行内容要的宽（1920 设计单位）：船名列、四格、舱位条、列间距与面板两侧内边距。
func _content_width() -> float:
	var kinds: int = HarborRules.KINDS.size()
	return _ship_column + kinds * CELL.x + (kinds + 1) * _gap + _bar + 2.0 * HdWorkbench.PAD.x + 4.0


## 船名列至少要的宽（1920 设计单位）：船图、间距与本表最长船型小字（按实际字号量）。
func _ship_need(k: float) -> float:
	var widest: float = 0.0
	var font: Font = UiSkinHd.font(false)
	var size: int = TextFit.font_size(TYPE_SIZE, k)
	for ship: Dictionary in _spec.ships:
		var type_name: Variant = ship.get("type_name")
		if type_name is TextRef:
			var ref: TextRef = type_name
			var shown: String = host.label(ref)
			widest = maxf(
				widest, font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			)
	return SHIP_PICTURE.x + SHIP_TEXT_GAP + (widest + 2.0) / k


func _header(k: float) -> HBoxContainer:
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "Header"
	head.add_theme_constant_override(&"separation", roundi(_gap * k))
	var ship: Label = HdWidgets.line(
		head, host.label(TextRef.ui("harbor.table.ship")), 26, ParchmentSkin.MUTED, k, true
	)
	ship.custom_minimum_size.x = _ship_column * k
	ship.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	for kind: StringName in HarborRules.KINDS:
		var box: VBoxContainer = VBoxContainer.new()
		box.name = "Head_" + String(kind)
		box.custom_minimum_size.x = CELL.x * k
		box.add_theme_constant_override(&"separation", roundi(4 * k))
		var top: HBoxContainer = HBoxContainer.new()
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		top.add_theme_constant_override(&"separation", roundi(6 * k))
		var icon: TextureRect = TextureRect.new()
		var key: String = ICONS.get(kind, "")
		icon.texture = UiSkinHd.texture(_art, key)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2.ONE * ICON * k
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(icon)
		HdWidgets.line(
			top, host.label(TextRef.ui("supply." + String(kind))), 26, ParchmentSkin.INK, k, true
		)
		box.add_child(top)
		var price: Label = HdWidgets.line(box, _price_text(kind), 22, ParchmentSkin.MUTED, k)
		price.name = "Price"
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(box)
	var space: Label = HdWidgets.line(
		head, host.label(TextRef.ui("harbor.table.space")), 26, ParchmentSkin.INK, k, true
	)
	space.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return head


## 单价取第一格同项（各船同价）；卸下不收钱，单价行留空；淡水写“免费”。
func _price_text(kind: StringName) -> String:
	if _spec.dumping:
		return ""
	for cell: Dictionary in _spec.cells:
		if cell.get("kind", &"") == kind:
			var price: int = cell.get("price", 0)
			if price <= 0:
				return host.label(TextRef.ui("harbor.table.free"))
			return host.label(TextRef.ui("harbor.table.price", [price]))
	return ""


func _ship_row(ship: Dictionary, k: float) -> HBoxContainer:
	var uid: int = ship.get("uid", -1)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Ship%d" % uid
	row.custom_minimum_size.y = ROW_HEIGHT * k
	row.add_theme_constant_override(&"separation", roundi(_gap * k))
	var who: HBoxContainer = HBoxContainer.new()
	who.custom_minimum_size.x = _ship_column * k
	who.add_theme_constant_override(&"separation", roundi(16 * k))
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var type_id: int = ship.get("ship_type", -1)
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.texture = ShipArt.thumbnail(_art, type_id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = SHIP_PICTURE * k
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	RosterBoard._ink(picture)
	who.add_child(picture)
	var names: VBoxContainer = VBoxContainer.new()
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title: Label = HdWidgets.line(
		names, host.label(TextRef.ui("ship.name", [uid])), 30, ParchmentSkin.INK, k, true
	)
	title.name = "Name"
	TextFit.apply(title, TextFit.Mode.SHRINK)
	var type_name: Variant = ship.get("type_name")
	if type_name is TextRef:
		var ref: TextRef = type_name
		var sub: Label = HdWidgets.line(names, host.label(ref), 22, ParchmentSkin.MUTED, k)
		sub.name = "Type"
		TextFit.apply(sub, TextFit.Mode.ELLIPSIS)
	who.add_child(names)
	row.add_child(who)
	for kind: StringName in HarborRules.KINDS:
		var index: int = _spec.cell_index(uid, kind)
		row.add_child(_cell(index, k))
	row.add_child(_space(ship, k))
	return row


func _cell(index: int, k: float) -> Control:
	var holder: CenterContainer = CenterContainer.new()
	holder.custom_minimum_size.x = CELL.x * k
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if index < 0:
		return holder
	var cell: Dictionary = _spec.cells[index]
	var button: Button = Button.new()
	button.name = "Cell%d" % index
	var stock: int = cell.get("stock_units", 0)
	button.text = DisplayFormat.money(stock)
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = CELL * k
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(28, k))
	for state: StringName in [
		&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"
	]:
		button.add_theme_color_override(state, ParchmentSkin.INK)
	button.pressed.connect(_pick.bind(index))
	button.mouse_entered.connect(
		func() -> void:
			if _live:
				_focus(index)
	)
	holder.add_child(button)
	_cells.append(button)
	button.set_meta(&"cell", index)
	return holder


## 行尾舱位条（已用／容量）与数字。
func _space(ship: Dictionary, k: float) -> VBoxContainer:
	var used: int = ship.get("used", 0)
	var capacity: int = ship.get("capacity", 0)
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "Space"
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override(&"separation", roundi(8 * k))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track: Panel = Panel.new()
	track.name = "Bar"
	track.custom_minimum_size = Vector2(_bar, BAR.y) * k
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_stylebox_override(&"panel", _round(TRACK, k))
	var fill: Panel = Panel.new()
	fill.name = "Fill"
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.add_theme_stylebox_override(&"panel", _round(FILL, k))
	var ratio: float = clampf(float(used) / float(capacity), 0.0, 1.0) if capacity > 0 else 0.0
	fill.size = Vector2(_bar * k * ratio, BAR.y * k)
	fill.visible = ratio > 0.0
	track.add_child(fill)
	box.add_child(track)
	var numbers: Label = HdWidgets.line(
		box,
		"%s／%s" % [DisplayFormat.money(used), DisplayFormat.money(capacity)],
		22,
		ParchmentSkin.MUTED,
		k
	)
	numbers.name = "SpaceText"
	return box


func _round(color: Color, k: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(roundi(BAR.y * 0.5 * k))
	return box


## 底部：左边一键补给（只在装上页），右边“本次花费　现金”。不写后果说明（用户 11-12）。
func _footer(k: float) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "FooterBox"
	box.add_theme_constant_override(&"separation", roundi(10 * k))
	var foot: HBoxContainer = HBoxContainer.new()
	foot.name = "Footer"
	foot.add_theme_constant_override(&"separation", roundi(24 * k))
	box.add_child(foot)
	if not _spec.dumping:
		_quick = HdWidgets.button(
			foot, _art, host.label(TextRef.ui("harbor.quick.open")), &"primary", k, Vector2(256, 52)
		)
		_quick.name = "QuickSupply"
		_quick.pressed.connect(_open_quick)
	var gap: Control = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(gap)
	var spent: Label = HdWidgets.line(
		foot,
		host.label(TextRef.ui("harbor.table.spent", [_spec.spent])),
		26,
		ParchmentSkin.INK,
		k,
		true
	)
	spent.name = "Spent"
	var cash: Label = HdWidgets.line(
		foot,
		host.label(TextRef.ui("harbor.table.cash", [DisplayFormat.purse(_spec.money)])),
		26,
		ParchmentSkin.INK,
		k,
		true
	)
	cash.name = "Cash"
	return box


func _focus(index: int) -> void:
	if index < 0 or index >= _cells.size():
		return
	_current = index
	for at: int in _cells.size():
		_dress(_cells[at], at == index)
	_cells[index].grab_focus()


## 选中格金框，其余细墨框（定稿帧 15）。
func _dress(button: Button, chosen: bool) -> void:
	var k: float = _k()
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.06) if chosen else Color.TRANSPARENT
	box.border_color = GOLD if chosen else ParchmentSkin.INK
	box.set_border_width_all(maxi(1, roundi((4 if chosen else 2) * k)))
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, box)


func _pick(index: int) -> void:
	if not _live or host == null or not host.active:
		return
	if index < 0 or index >= _spec.cells.size():
		return
	_current = index
	host.submit(Choice.answer(index))


func _open_quick() -> void:
	if not _live or host == null or not host.active:
		return
	host.submit(Choice.answer(SupplyTableSpec.QUICK))


func _toggle() -> void:
	if not _live or host == null or not host.active:
		return
	host.submit(Choice.answer(SupplyTableSpec.TOGGLE))
