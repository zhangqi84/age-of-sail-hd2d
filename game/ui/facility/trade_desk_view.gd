# 单货柜台（用户 2026-11-05 选买卖方向 B，效果图 local/trade-ui/b_*）：HD 皮肤下接管 TradeDeskSpec。
# 左货单、中成交卡，店员留在画面；选货、选船、定量只改 spec，按下成交、讲价等才交回规则层。
# 坐标按 1920×1080 效果图，原点与倍率跟 FacilityView 同一套；每次收到规格或换货时重排。
class_name TradeDeskView
extends UiScreen

const LEFT: Rect2 = Rect2(16, 104, 540, 916)
const CARD: Rect2 = Rect2(568, 104, 738, 916)
const INNER_LEFT: float = 622.0
const INNER_RIGHT: float = 1250.0
const LIST: Rect2 = Rect2(54, 218, 464, 640)
const ROW_HEIGHT: float = 74.0
const SELL_ROW_HEIGHT: float = 60.0
const GROUP_HEIGHT: float = 44.0
const TAB: Vector2 = Vector2(130, 52)
const SHIP_CARD: Vector2 = Vector2(201, 108)
const SHIP_GAP: float = 12.0
const BAR: Rect2 = Rect2(622, 304, 449, 14)
## 便宜、一般、贵按原版 40、60 分档。
const CHEAP_RATE: int = 40
const DEAR_RATE: int = 60
const GOOD: Color = Color8(62, 104, 58)
const BAD: Color = Color8(150, 50, 36)
const AMOUNT: Color = Color("7a4a12")
const FAIR: Color = Color8(190, 160, 112)
const NEUTRAL_TAG: Color = Color8(92, 80, 66)
## 实物小卡（用户 11-05 选样式 1，美术规格）：大卡放成交卡左上，小卡放货单行。
const ITEM_CARD: Rect2 = Rect2(622, 156, 270, 330)
const ITEM_ROW_HEIGHT: float = 86.0
const ITEM_THUMB: Rect2 = Rect2(8, 9, 68, 68)
const ITEM_NAME_X: float = 92.0
const CARD_PAPER: Color = Color8(214, 192, 146)
const CARD_EDGE: Color = Color8(112, 78, 40)
const CARD_LINE: Color = Color8(150, 112, 66)
const CARD_TITLE: float = 48.0
const SEG_SUPPLY: Color = Color8(160, 138, 104)
const SEG_GOODS: Array[Color] = [Color8(122, 74, 34), Color8(176, 116, 48)]
const SEG_ADD: Color = Color8(226, 170, 44)
const SEG_FREE: Color = Color8(236, 224, 196)
const ROW_KEYS: Dictionary[StringName, int] = {&"app_up": -1, &"app_down": 1}
const AMOUNT_KEYS: Dictionary[StringName, int] = {
	&"app_left": -1, &"app_right": 1, &"app_page_up": -10, &"app_page_down": 10
}

var _spec: TradeDeskSpec
var _art: ArtResolver
var _k: float = 1.0
var _board: Control
var _scroll: ScrollContainer
var _number: SpinBox
var _deal: Button
var _haggle: Button
var _total: Label
var _balance: Label
var _after: Label
var _gap: Label
var _bars: Array[Control] = []
var _trigger: bool = false
var _list_top: int = 0
## 上次画背包读数时的柜台、件数与闪金开始的毫秒：件数变了就闪金。
var _bag_seen: Array = [null, -1, -100000]


func covers_dialogue() -> bool:
	return true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(_rebuild)
	hide()


func present(menu: MenuSpec) -> bool:
	if menu.id != TradeDeskSpec.MENU or not menu is TradeDeskSpec or HdMenuLayout.art == null:
		return false
	_spec = menu as TradeDeskSpec
	_art = HdMenuLayout.art
	show()
	_rebuild()
	return true


func spec() -> TradeDeskSpec:
	return _spec


## ↑↓ 切货；←→、LB/RB 调数量；LT/RT（键盘 Q/E）切买卖；X 讲价；Y 换船、全卖或换装备。
func handle_input(event: InputEvent) -> bool:
	if _spec == null:
		return false
	var haggling: bool = _spec.stage == &"haggle"
	if _switch_pressed(event):
		if not haggling:
			_answer(TradeDeskSpec.SWITCH)
		return true
	return _move_input(event, haggling) or _action_input(event)


func _move_input(event: InputEvent, haggling: bool) -> bool:
	for action: StringName in ROW_KEYS:
		if GameInputActions.pressed(event, action, true):
			if not haggling:
				var next: int = _spec.selected + ROW_KEYS[action]
				_pick(wrapi(next, 0, maxi(1, _spec.rows.size())))
			return true
	for action: StringName in AMOUNT_KEYS:
		if GameInputActions.pressed(event, action, true):
			if _number != null:
				_number.value += AMOUNT_KEYS[action]
			return true
	return false


func _action_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return false
	if GameInputActions.pressed(event, &"app_confirm"):
		_press(_deal)
		return true
	if GameInputActions.pressed(event, &"app_destination") or _key(event, KEY_X):
		_press(_haggle)
		return true
	if GameInputActions.pressed(event, &"app_stop") or _key(event, KEY_Y):
		_side_action()
		return true
	return false


func _switch_pressed(event: InputEvent) -> bool:
	if _key(event, KEY_Q) or _key(event, KEY_E):
		return true
	if not event is InputEventJoypadMotion:
		return false
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion.axis != JOY_AXIS_TRIGGER_LEFT and motion.axis != JOY_AXIS_TRIGGER_RIGHT:
		return false
	var down: bool = motion.axis_value > 0.5
	var fresh: bool = down and not _trigger
	_trigger = down
	return fresh


static func _key(event: InputEvent, code: Key) -> bool:
	var key: InputEventKey = event as InputEventKey
	return key != null and key.pressed and not key.echo and key.keycode == code


func _side_action() -> void:
	if _spec.stage != &"trade":
		return
	var line: TradeDeskRow = _spec.row()
	match _spec.mode:
		&"market_buy":
			_next_ship()
		&"market_sell":
			if line != null:
				_answer(TradeDeskSpec.ALL)
		&"shop_sell":
			if line != null and line.tag_good:
				_answer(TradeDeskSpec.EQUIP)


func _next_ship() -> void:
	var usable: Array[int] = []
	for ship: TradeDeskShip in _spec.ships:
		if ship.enabled:
			usable.append(ship.uid)
	if usable.size() > 1:
		_pick_ship(usable[wrapi(usable.find(_spec.ship) + 1, 0, usable.size())])


func _press(button: Button) -> void:
	if is_instance_valid(button) and not button.disabled:
		button.pressed.emit()


func _pick(index: int) -> void:
	if index == _spec.selected or index >= _spec.rows.size() or _spec.stage != &"trade":
		return
	_spec.selected = index
	_spec.quantity = -1
	_spec.say = null
	_rebuild()


func _pick_ship(uid: int) -> void:
	_spec.ship = uid
	_spec.quantity = -1
	_rebuild()


func _answer(value: int) -> void:
	if visible and host != null:
		host.submit(Choice.answer(value))


func _give_up() -> void:
	if visible and host != null:
		host.submit(Choice.cancel())


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	if is_instance_valid(_scroll):
		_list_top = _scroll.scroll_vertical
	if is_instance_valid(_board):
		remove_child(_board)
		_board.queue_free()
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	var facility: FacilityView = host.facility_view
	_k = facility.layout_scale() / 1.5
	_board.position = facility.design_area().position
	_bars.clear()
	_number = null
	_deal = null
	_haggle = null
	_total = null
	_balance = null
	_after = null
	_gap = null
	_build_left()
	var panel: Panel = _panel(CARD)
	panel.name = "DealCard"
	var line: TradeDeskRow = _spec.row()
	if line == null:
		return
	if _spec.stage == &"haggle":
		_build_haggle(line)
	elif _spec.market():
		_build_market(line)
	else:
		_build_shop(line)
	_refresh_amount()


func _build_left() -> void:
	_panel(LEFT)
	var buy: Button = _button(
		Rect2(Vector2(66, 150), TAB), "trade.buy", "primary" if _spec.buying() else "quiet", 26
	)
	var sell: Button = _button(
		Rect2(Vector2(208, 150), TAB), "trade.sell", "quiet" if _spec.buying() else "primary", 26
	)
	var other: Button = sell if _spec.buying() else buy
	other.pressed.connect(_answer.bind(TradeDeskSpec.SWITCH))
	other.disabled = _spec.stage != &"trade"
	_quiet_ink(other)
	_label(
		_board,
		_ui("trade.switch_hint"),
		Rect2(350, 150, 155, 52),
		ParchmentSkin.MUTED,
		24,
		false,
		2
	)
	_scroll = ScrollContainer.new()
	_scroll.name = "TradeRows"
	_scroll.focus_mode = Control.FOCUS_NONE
	_put(_scroll, LIST)
	_board.add_child(_scroll)
	RivetScroll.attach(_scroll, null)  # 补翻页铆扣（UI-15，主导 11-21 定 C）。
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 0)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(rows)
	var chosen: Control = null
	for index: int in _spec.rows.size():
		var line: TradeDeskRow = _spec.rows[index]
		if line.group != null:
			rows.add_child(_group_row(line))
		var row: Button = _goods_row(index, line)
		rows.add_child(row)
		if index == _spec.selected:
			chosen = row
	_scroll.size.y = RivetScroll.whole_rows(rows, _scroll.size.y)  # 按整行高，不切半行（主导 11-22）。
	_scroll.scroll_vertical = _list_top
	if chosen != null:
		_scroll.ensure_control_visible.call_deferred(chosen)
	var bottom: float = 950.0
	if _spec.bag_size > 0:
		var bag: String = _ui("trade.bag", [_spec.bag_used, _spec.bag_size])
		var held: Label = _label(
			_board, bag, Rect2(66, bottom - 40, 340, 40), ParchmentSkin.MUTED, 24
		)
		# 买卖成交后背包读数当帧更新并闪金（用户 11-26：买了要看得出成了）；同一张柜台内才比。
		var began: int = _bag_seen[2]
		if _bag_seen[0] == _spec and _bag_seen[1] != _spec.bag_used:
			began = Time.get_ticks_msec()
		# 成交后柜台可能再重建一两次：光斑按开始时刻接着闪，不随旧板一起删掉。
		var left: float = 1.0 - (Time.get_ticks_msec() - began) / (HdTopBar.FLASH_SECONDS * 1000)
		if left > 0.0:
			TradeDeskMarks.flash(held, left)
		_bag_seen = [_spec, _spec.bag_used, began]
	for index: int in range(_spec.note.size() - 1, -1, -1):
		var ref: TextRef = _spec.note[index]
		var color: Color = BAD if ref.id == &"ui:trade.no_permit" else ParchmentSkin.MUTED
		bottom -= 40.0
		_label(_board, host.label(ref), Rect2(66, bottom, 340, 40), color, 24)
	var back: Button = _button(Rect2(414, 900, 104, 50), "trade.back", "quiet", 24)
	back.name = "TradeBack"
	back.pressed.connect(_give_up)
	_quiet_ink(back)


## 细框按钮在纸上，字用纸上的褐色。
func _quiet_ink(button: Button) -> void:
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
		button.add_theme_color_override(key, ParchmentSkin.MUTED)
	button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)


func _group_row(line: TradeDeskRow) -> Control:
	var row: Control = _fixed_row(GROUP_HEIGHT)
	var width: float = LIST.size.x
	_label(row, host.label(line.group), Rect2(12, 6, 300, 38), ParchmentSkin.MUTED, 24)
	var free: String = _ui("trade.group_free", [line.group_free])
	_label(row, free, Rect2(width - 212, 6, 200, 38), ParchmentSkin.MUTED, 24, false, 2)
	return row


func _goods_row(index: int, line: TradeDeskRow) -> Button:
	var row: Button = Button.new()
	row.name = "TradeRow%d" % index
	var item: bool = line.goods_id < 0
	var height: float = SELL_ROW_HEIGHT if line.amount >= 0 else ROW_HEIGHT
	if item:
		height = ITEM_ROW_HEIGHT
	row.custom_minimum_size = Vector2(0, height * _k)
	row.focus_mode = Control.FOCUS_NONE
	# 滚轮要穿过行交给列表。
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var chosen: bool = index == _spec.selected
	var clear: StyleBoxEmpty = StyleBoxEmpty.new()
	var bar: StyleBox = UiSkin.box(_art, &"hd2d.select.bar")
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		row.add_theme_stylebox_override(state, bar if chosen else clear)
	if line.enabled and _spec.stage == &"trade":
		MenuFocus.follow_pointer(row, func() -> bool: return host.active, _pick.bind(index))
	row.pressed.connect(_pick.bind(index))
	if not chosen:
		row.draw.connect(
			func() -> void:
				var y: float = row.size.y - 1
				row.draw_line(
					Vector2(8 * _k, y), Vector2(row.size.x - 8 * _k, y), ParchmentSkin.LINE
				)
		)
	var ink: Color = ParchmentSkin.INK if line.enabled else ParchmentSkin.OFF
	if item:
		_item_card(row, line, ITEM_THUMB, false)
	else:
		_icon(row, line, Rect2(10, (height - 48) * 0.5, 48, 48))
	var title: String = host.label(line.name)
	if line.amount >= 0:
		title = _ui("trade.row_amount", [title, line.amount])
	_label(row, title, Rect2(ITEM_NAME_X if item else 72.0, 0, 250, height), ink, 28, true)
	var width: float = LIST.size.x
	if line.tag != null:
		_tag(row, line, Rect2(width - 102, (height - 40) * 0.5, 94, 40))
	elif line.rate >= 0:
		var price: String = DisplayFormat.money(line.price)
		_label(row, price, Rect2(width - 240, 0, 148, height), ink, 28, true, 2)
		var change: int = line.rate - TradeDeskSpec.NORMAL_RATE
		var color: Color = ink if chosen else _change_color(change)
		var percent: String = _ui("trade.percent", [absi(change)])
		var slot: Rect2 = Rect2(width - 80, 0, 72, height)
		_label(row, percent, slot, color, 24, true, 2)
		var font: Font = UiSkinHd.font(true)
		var used: Vector2 = font.get_string_size(
			percent, HORIZONTAL_ALIGNMENT_LEFT, -1, ceili(24 * _k)
		)
		var at: Vector2 = Vector2(width - 8 - used.x / _k - 14, height * 0.5)
		TradeDeskMarks.triangle(row, Rect2(at - Vector2(10, 9), Vector2(20, 18)), _k, change, color)
	else:
		var value: String = DisplayFormat.money(line.price)
		_label(row, value, Rect2(width - 208, 0, 200, height), ink, 28, true, 2)
	return row


## 比常价便宜时绿：买入看 change < 0，卖出反过来。
func _change_color(change: int) -> Color:
	if change == 0:
		return ParchmentSkin.MUTED
	return GOOD if (change < 0) == _spec.buying() else BAD


func _build_market(line: TradeDeskRow) -> void:
	var buying: bool = _spec.buying()
	_head(line)
	_rule(272)
	_rate_bar(line)
	if buying:
		_label(_board, _ui("trade.load_ship"), Rect2(622, 362, 400, 36), ParchmentSkin.MUTED, 26)
		_ship_cards()
	else:
		_label(_board, _ui("trade.hold"), Rect2(622, 362, 400, 36), ParchmentSkin.MUTED, 26)
		_hold_bar(line)
	var maximum: int = _market_max(line)
	_quantity_row(
		_ui("trade.quantity" if buying else "trade.sell_quantity"),
		0,
		maximum,
		maximum if _spec.quantity < 0 else mini(_spec.quantity, maximum)
	)
	_rule(676)
	_label(_board, _ui("trade.total"), Rect2(622, 690, 300, 40), ParchmentSkin.MUTED, 26)
	_total = _label(_board, "", Rect2(800, 688, 450, 44), AMOUNT, 32, true, 2)
	var after_key: String = "trade.after_buy" if buying else "trade.after_sell"
	_label(_board, _ui(after_key), Rect2(622, 732, 300, 40), ParchmentSkin.MUTED, 26)
	_balance = _label(_board, "", Rect2(800, 732, 450, 40), ParchmentSkin.INK, 26, true, 2)
	_after = _label(_board, "", Rect2(622, 786, 628, 40), ParchmentSkin.MUTED, 24)
	if _spec.say != null or line.reason != null:
		var say: TextRef = line.reason if line.reason != null else _spec.say
		_after.add_theme_color_override(&"font_color", BAD if line.reason != null else AMOUNT)
		_after.text = host.label(say)
		_after = null
	var left_key: String = "trade.haggle" if buying else "trade.all"
	var left: Button = _button(Rect2(622, 840, 300, 72), left_key, "big", 30)
	_deal = _button(Rect2(942, 840, 308, 72), "trade.deal", "primary", 30)
	_deal.name = "TradeDeal"
	_deal.pressed.connect(_answer.bind(TradeDeskSpec.DEAL))
	if buying:
		_haggle = left
		_haggle.name = "TradeHaggle"
		_haggle.disabled = not line.enabled or not line.can_haggle or _spec.ship < 0
		_haggle.pressed.connect(_answer.bind(TradeDeskSpec.HAGGLE))
	else:
		left.name = "TradeAll"
		left.pressed.connect(_answer.bind(TradeDeskSpec.ALL))
	_hint("trade.hint_buy" if buying else "trade.hint_sell")


func _market_max(line: TradeDeskRow) -> int:
	if not _spec.buying():
		return line.amount
	var ship: TradeDeskShip = _spec.find_ship(_spec.ship)
	if ship == null or not line.enabled or line.price <= 0:
		return 0
	return mini(IntOps.div_trunc(_spec.money, line.price), ship.free)


func _head(line: TradeDeskRow) -> void:
	_icon(_board, line, Rect2(622, 152, 96, 96))
	_label(_board, host.label(line.name), Rect2(738, 146, 300, 64), ParchmentSkin.INK, 44, true)
	var held: String = _ui("trade.fleet_held", [line.held])
	if not _spec.buying():
		var ship: TradeDeskShip = _spec.find_ship(line.ship_uid)
		held = _ui("trade.on_ship", [host.label(ship.name), line.amount])
	_label(_board, held, Rect2(738, 208, 400, 36), ParchmentSkin.MUTED, 24)
	var caption: String = _ui("trade.unit_price" if _spec.buying() else "trade.port_price")
	_label(_board, caption, Rect2(950, 146, 300, 34), ParchmentSkin.MUTED, 24, false, 2)
	var price: String = DisplayFormat.money(line.price)
	_label(_board, price, Rect2(950, 174, 300, 66), ParchmentSkin.INK, 56, true, 2)


func _rate_bar(line: TradeDeskRow) -> void:
	var bar: Control = Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(bar, Rect2(BAR.position - Vector2(0, 18), BAR.size + Vector2(0, 18)))
	_board.add_child(bar)
	var buying: bool = _spec.buying()
	var rate: int = line.rate
	bar.draw.connect(
		func() -> void:
			var width: float = bar.size.x
			var top: float = 18 * _k
			var height: float = BAR.size.y * _k
			var low: Color = GOOD if buying else BAD
			var high: Color = BAD if buying else GOOD
			var cheap: float = width * CHEAP_RATE / 100.0
			var dear: float = width * DEAR_RATE / 100.0
			bar.draw_rect(Rect2(0, top, cheap, height), low)
			bar.draw_rect(Rect2(cheap, top, dear - cheap, height), FAIR)
			bar.draw_rect(Rect2(dear, top, width - dear, height), high)
			var x: float = width * clampi(rate, 0, 100) / 100.0
			var tip: Vector2 = Vector2(x, top + 4 * _k)
			var left: Vector2 = Vector2(x - 11 * _k, top - 14 * _k)
			var right: Vector2 = Vector2(x + 11 * _k, top - 14 * _k)
			bar.draw_colored_polygon(PackedVector2Array([tip, left, right]), ParchmentSkin.INK)
	)
	var names: Array[String] = ["trade.cheap", "trade.fair", "trade.dear"]
	if not buying:
		names = ["trade.low", "trade.fair", "trade.high"]
	var edges: Array[int] = [0, CHEAP_RATE, DEAR_RATE, 100]
	for index: int in names.size():
		var left: float = BAR.position.x + BAR.size.x * edges[index] / 100.0
		var right: float = BAR.position.x + BAR.size.x * edges[index + 1] / 100.0
		_label(
			_board,
			_ui(names[index]),
			Rect2(left, 322, right - left, 34),
			ParchmentSkin.MUTED,
			24,
			false,
			1
		)
	var change: int = rate - TradeDeskSpec.NORMAL_RATE
	var key: String = "trade.vs_normal_up" if change >= 0 else "trade.vs_normal_down"
	var slot: Rect2 = Rect2(1076, 290, 174, 36)
	_label(_board, _ui(key, [absi(change)]), slot, _change_color(change), 26, true, 2)
	var normal: String = _ui("trade.normal", [line.base_price])
	_label(_board, normal, Rect2(1076, 324, 174, 34), ParchmentSkin.MUTED, 24, false, 2)


func _ship_cards() -> void:
	var strip: ScrollContainer = ScrollContainer.new()
	strip.name = "TradeShips"
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	strip.focus_mode = Control.FOCUS_NONE
	strip.gui_input.connect(_ship_wheel.bind(strip))
	_put(strip, Rect2(622, 400, 628, SHIP_CARD.y))
	_board.add_child(strip)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", roundi(SHIP_GAP * _k))
	strip.add_child(row)
	for ship: TradeDeskShip in _spec.ships:
		var card: Control = _ship_card(ship)
		row.add_child(card)
		if ship.uid == _spec.ship:
			strip.ensure_control_visible.call_deferred(card)


## 船多于三艘时滚轮左右翻船。
func _ship_wheel(event: InputEvent, strip: ScrollContainer) -> void:
	var wheel: InputEventMouseButton = event as InputEventMouseButton
	if wheel == null or not wheel.pressed:
		return
	var step: int = roundi((SHIP_CARD.x + SHIP_GAP) * _k)
	if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		strip.scroll_horizontal += step
	elif wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
		strip.scroll_horizontal -= step


func _ship_card(ship: TradeDeskShip) -> Button:
	var card: Button = Button.new()
	card.name = "TradeShip%d" % ship.uid
	card.custom_minimum_size = SHIP_CARD * _k
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.disabled = not ship.enabled
	var chosen: bool = ship.uid == _spec.ship
	var style: StyleBox = (
		UiSkin.box(_art, &"hd2d.select.bar") if chosen else ParchmentSkin.box(_art, "field")
	)
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		card.add_theme_stylebox_override(state, style)
	card.pressed.connect(_pick_ship.bind(ship.uid))
	var ink: Color = ParchmentSkin.INK if ship.enabled else ParchmentSkin.OFF
	var width: float = SHIP_CARD.x
	_label(card, host.label(ship.name), Rect2(14, 8, width - 24, 40), ink, 25, true)
	var bar: Control = _cargo_bar(card, ship, Rect2(14, 50, width - 28, 18), chosen)
	bar.set_meta(&"chosen", chosen)
	_label(card, _ui("trade.ship_free", [ship.free]), Rect2(14, 72, 80, 34), ink, 24)
	var used: String = _ui("trade.ship_slots", [ship.goods.size(), ship.slots])
	_label(card, used, Rect2(width - 124, 72, 110, 34), ink, 24, false, 2)
	return card


## 舱位条：补给、各货物、这次要装的量、空舱。
func _cargo_bar(parent: Control, ship: TradeDeskShip, rect: Rect2, adding: bool) -> Control:
	var bar: Control = Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(bar, rect)
	parent.add_child(bar)
	bar.draw.connect(_draw_cargo.bind(bar, ship, adding))
	_bars.append(bar)
	return bar


func _draw_cargo(bar: Control, ship: TradeDeskShip, adding: bool) -> void:
	var total: float = maxf(1.0, ship.capacity)
	var width: float = bar.size.x
	bar.draw_rect(Rect2(Vector2.ZERO, bar.size), SEG_FREE)
	var x: float = 0.0
	var sizes: Array[int] = [ship.supplies]
	var colors: Array[Color] = [SEG_SUPPLY]
	for index: int in ship.goods.size():
		var amount: int = ship.goods[index][1]
		sizes.append(amount)
		colors.append(SEG_GOODS[index % SEG_GOODS.size()])
	if adding and _number != null and _spec.buying():
		sizes.append(roundi(_number.value))
		colors.append(SEG_ADD)
	for index: int in sizes.size():
		var length: float = width * sizes[index] / total
		bar.draw_rect(Rect2(x, 0, length, bar.size.y), colors[index])
		x += length
	bar.draw_rect(Rect2(Vector2.ZERO, bar.size), ParchmentSkin.LINE, false, 1.0)


func _hold_bar(line: TradeDeskRow) -> void:
	var ship: TradeDeskShip = _spec.find_ship(line.ship_uid)
	if ship == null:
		return
	_cargo_bar(_board, ship, Rect2(622, 404, 628, 24), false)
	var x: float = 622.0
	for other: TradeDeskRow in _spec.rows:
		if other.ship_uid != ship.uid or x > 1050.0:
			continue
		_icon(_board, other, Rect2(x, 442, 36, 36))
		var text: String = _ui("trade.legend", [host.label(other.name), other.amount])
		var shown: Label = _label(_board, text, Rect2(x + 44, 442, 200, 36), ParchmentSkin.INK, 24)
		x += 44.0 + shown.get_minimum_size().x / _k + 28.0
	var free: String = _ui("trade.group_free", [ship.free])
	_label(_board, free, Rect2(1050, 442, 200, 36), ParchmentSkin.INK, 24, false, 2)


func _quantity_row(title: String, low: int, high: int, value: int) -> void:
	_label(_board, title, Rect2(622, 524, 400, 36), ParchmentSkin.MUTED, 26)
	_number = SpinBox.new()
	_number.min_value = low
	_number.max_value = maxi(low, high)
	_number.step = 1
	_number.value = value
	_number.visible = false
	_board.add_child(_number)
	_number.value_changed.connect(_amount_changed)
	var k: float = _k
	var minus: BaseButton = HdNumberInput.step_button(_art, "minus", _number, -1, k)
	var plus: BaseButton = HdNumberInput.step_button(_art, "plus", _number, 1, k)
	minus.custom_minimum_size = Vector2.ZERO
	plus.custom_minimum_size = Vector2.ZERO
	_put(minus, Rect2(622, 571, 78, 66))
	_put(plus, Rect2(884, 571, 78, 66))
	for step: BaseButton in [minus, plus]:
		_board.add_child(step)
		var glyph: Control = step.get_child(0) as Control
		glyph.offset_left = 22 * k
		glyph.offset_right = -22 * k
		glyph.offset_top = 16 * k
		glyph.offset_bottom = -16 * k
	var field: Panel = Panel.new()
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_theme_stylebox_override(&"panel", ParchmentSkin.box(_art, "field"))
	_put(field, Rect2(712, 565, 160, 78))
	_board.add_child(field)
	var shown: Label = _label(field, "", Rect2(0, 0, 160, 78), ParchmentSkin.INK, 44, true, 1)
	shown.name = "TradeNumber"
	var slider: HSlider = HdNumberInput.slider(_number, _art, k)
	slider.name = "TradeSlider"
	slider.custom_minimum_size = Vector2.ZERO
	slider.size_flags_horizontal = Control.SIZE_FILL
	_put(slider, Rect2(984, 576, 258, 46))
	_board.add_child(slider)
	_label(_board, DisplayFormat.money(low), Rect2(984, 620, 100, 34), ParchmentSkin.MUTED, 24)
	var top: String = _ui("trade.max", [high])
	_label(_board, top, Rect2(1040, 620, 202, 34), ParchmentSkin.MUTED, 24, false, 2)


func _amount_changed(_value: float) -> void:
	_refresh_amount()


## 数量一动只刷新数字，不重排，免得拖滑条时控件被换掉。
func _refresh_amount() -> void:
	if _number != null:
		var amount: int = roundi(_number.value)
		(_board.find_child("TradeNumber", true, false) as Label).text = DisplayFormat.money(amount)
		if _spec.stage == &"haggle":
			_spec.offer = amount
			_gap.text = _ui("trade.gap_value", [maxi(0, _spec.asked - amount)])
			_deal.disabled = false
		else:
			_spec.quantity = amount
			_refresh_totals(amount)
	for bar: Control in _bars:
		bar.queue_redraw()


func _refresh_totals(amount: int) -> void:
	var line: TradeDeskRow = _spec.row()
	var sum: int = amount * line.price
	_total.text = _ui("trade.coins", [sum])
	var buying: bool = _spec.buying()
	_balance.text = host.label(DisplayFormat.purse(_spec.money + (-sum if buying else sum)))
	if buying:
		var ship: TradeDeskShip = _spec.find_ship(_spec.ship)
		_deal.disabled = amount <= 0 or ship == null or not line.enabled
		if _after != null and ship != null:
			_after.text = _ui("trade.free_after_buy", [ship.free - amount])
	else:
		var hold: TradeDeskShip = _spec.find_ship(line.ship_uid)
		if _after != null and hold != null:
			_after.text = _ui("trade.free_after_sell", [hold.free + amount])


func _build_haggle(line: TradeDeskRow) -> void:
	_head(line)
	_rule(272)
	_rate_bar(line)
	_face(Rect2(622, 380, 118, 118))
	var name_text: String = host.facility_view.nameplate.text
	_label(_board, name_text, Rect2(762, 394, 488, 36), ParchmentSkin.MUTED, 24)
	var say: String = host.label(_spec.say)
	var said: Label = _label(
		_board, say, Rect2(762, 430, 488, 76), ParchmentSkin.INK, 28, true, 0, true
	)
	said.name = "TradeSay"
	said.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var start: int = _spec.offer if _spec.offer > 0 else _spec.asked * 85 / 100
	_quantity_row(_ui("trade.your_offer"), 0, _spec.asked, mini(start, _spec.asked))
	_rule(676)
	_label(_board, _ui("trade.asked"), Rect2(622, 690, 300, 40), ParchmentSkin.MUTED, 26)
	var asked: String = DisplayFormat.money(_spec.asked)
	_label(_board, asked, Rect2(800, 690, 450, 40), ParchmentSkin.INK, 26, true, 2)
	_label(_board, _ui("trade.gap"), Rect2(622, 732, 300, 40), ParchmentSkin.MUTED, 26)
	_gap = _label(_board, "", Rect2(800, 732, 450, 40), ParchmentSkin.INK, 26, true, 2)
	var note: String = _ui("trade.haggle_note")
	_label(_board, note, Rect2(622, 786, 628, 40), ParchmentSkin.MUTED, 24)
	var quit: Button = _button(Rect2(622, 840, 300, 72), "trade.give_up", "big", 30)
	quit.pressed.connect(_give_up)
	_deal = _button(Rect2(942, 840, 308, 72), "trade.offer", "primary", 30)
	_deal.name = "TradeOffer"
	_deal.pressed.connect(_answer.bind(TradeDeskSpec.DEAL))
	_hint("trade.hint_haggle")


func _face(rect: Rect2) -> void:
	var facility: FacilityView = host.facility_view
	var texture: Texture2D = DialogMedallion.face_for(_art, facility.medallion_portrait())
	if texture == null:
		return
	var mask: TextureRect = TextureRect.new()
	mask.texture = facility.medallion.mask.texture
	mask.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(mask, rect)
	_board.add_child(mask)
	var face: TextureRect = TextureRect.new()
	face.texture = texture
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.add_child(face)
	var ring: Control = Control.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(ring, rect)
	_board.add_child(ring)
	ring.draw.connect(
		func() -> void:
			var middle: Vector2 = ring.size * 0.5
			ring.draw_arc(middle, middle.x, 0, TAU, 64, AMOUNT, 3.0 * _k, true)
	)


func _build_shop(line: TradeDeskRow) -> void:
	var buying: bool = _spec.buying()
	_item_card(_board, line, ITEM_CARD, true)
	_label(_board, host.label(line.name), Rect2(922, 168, 328, 64), ParchmentSkin.INK, 44, true)
	if line.category != null:
		var kind: String = host.label(line.category)
		_label(_board, kind, Rect2(922, 234, 328, 38), ParchmentSkin.MUTED, 26)
	if line.tag != null:
		_tag(_board, line, Rect2(922, 282, 94, 36))
	var caption: String = _ui("trade.price" if buying else "trade.quote")
	_label(_board, caption, Rect2(950, 320, 300, 34), ParchmentSkin.MUTED, 24, false, 2)
	var big: String = DisplayFormat.money(line.price)
	_label(_board, big, Rect2(950, 356, 300, 66), ParchmentSkin.INK, 56, true, 2)
	_rule(508)
	var top: float = 530.0
	var desc: String = _item_desc(line)
	if line.reason != null:
		var why: Label = _label(
			_board, host.label(line.reason), Rect2(622, top, 628, 44), BAD, 28, true, 0, true
		)
	elif not desc.is_empty():
		var body: Label = _label(
			_board, desc, Rect2(622, top, 628, 84), ParchmentSkin.INK, 26, false, 0, true
		)
		body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if buying:
		var bag: String = _ui("trade.bag_after", [_spec.bag_used + 1, _spec.bag_size])
		_label(_board, bag, Rect2(622, 618, 628, 40), ParchmentSkin.INK, 26)
	else:
		_shop_side_button(line, 586.0 if line.reason != null or not desc.is_empty() else top)
	_rule(676)
	_label(_board, caption, Rect2(622, 690, 300, 40), ParchmentSkin.MUTED, 26)
	var key: String = "trade.coins" if buying or not line.can_haggle else "trade.quote_half"
	var value: Rect2 = Rect2(760, 688, 490, 44)
	var ink: Color = AMOUNT if buying else ParchmentSkin.INK
	_label(_board, _ui(key, [line.price]), value, ink, 32 if buying else 26, true, 2)
	var after_key: String = "trade.after_buy" if buying else "trade.after_sell"
	_label(_board, _ui(after_key), Rect2(622, 732, 300, 40), ParchmentSkin.MUTED, 26)
	var left: int = _spec.money + (-line.price if buying else line.price)
	var after: String = host.label(DisplayFormat.purse(left)) if line.enabled else "—"
	_label(_board, after, Rect2(760, 732, 490, 40), ParchmentSkin.INK, 26, true, 2)
	if _spec.say != null:
		_label(_board, host.label(_spec.say), Rect2(622, 786, 628, 40), AMOUNT, 24)
	var back: Button = _button(Rect2(622, 840, 300, 72), "trade.back", "big", 30)
	back.pressed.connect(_give_up)
	var deal_key: String = "trade.purchase" if buying else "trade.sell"
	if not line.enabled and not buying:
		deal_key = "trade.not_for_sale"
	_deal = _button(Rect2(942, 840, 308, 72), deal_key, "primary", 30)
	_deal.name = "TradeDeal"
	_deal.disabled = not line.enabled
	_deal.pressed.connect(_answer.bind(TradeDeskSpec.DEAL))
	var hint: String = "trade.hint_shop_buy"
	if not buying:
		hint = "trade.hint_shop_equip" if line.tag_good else "trade.hint_shop_sell"
	_hint(hint)


## 定稿文案优先；原版 ITEM.MES 按定宽断行、尾部补空格、数字全角，整理成一段。
func _item_desc(line: TradeDeskRow) -> String:
	if _has(line.desc_key):
		return _ui(line.desc_key)
	if line.desc == null:
		return ""
	var text: String = ""
	for part: String in host.label(line.desc).split("\n"):
		text += part.strip_edges()
	return DisplayFormat.halfwidth_digits(text)


## 佩戴中给“去换装备”；能卖的道具给“嫌价低”（原版拒第一口价的二口价）。
func _shop_side_button(line: TradeDeskRow, top: float) -> void:
	if line.tag_good:
		var equip: Button = _button(Rect2(622, top, 300, 62), "trade.go_equip", "big", 28)
		equip.name = "TradeEquip"
		equip.pressed.connect(_answer.bind(TradeDeskSpec.EQUIP))
	elif line.enabled:
		_haggle = _button(Rect2(622, top, 300, 62), "trade.counter", "big", 28)
		_haggle.name = "TradeHaggle"
		_haggle.disabled = not line.can_haggle
		_haggle.pressed.connect(_answer.bind(TradeDeskSpec.HAGGLE))


func _hint(key: String) -> void:
	_label(_board, _ui(key), Rect2(590, 952, 694, 36), ParchmentSkin.HINT, 24, false, 1)


func _rule(y: float) -> void:
	var line: ColorRect = ColorRect.new()
	line.color = ParchmentSkin.LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(line, Rect2(INNER_LEFT, y, INNER_RIGHT - INNER_LEFT, 1))
	line.size.y = 1
	_board.add_child(line)


func _panel(rect: Rect2) -> Panel:
	var panel: Panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k * 1.5))
	_put(panel, rect)
	_board.add_child(panel)
	return panel


func _button(rect: Rect2, key: String, kind: String, size: int) -> Button:
	var button: Button = Button.new()
	button.text = _ui(key)
	button.focus_mode = Control.FOCUS_NONE
	ParchmentSkin.button(button, _art, kind, ceili(size * _k))
	_put(button, rect)
	_board.add_child(button)
	return button


func _label(
	parent: Control,
	text: String,
	rect: Rect2,
	color: Color,
	size: int,
	bold: bool = false,
	align: int = 0,
	wrap: bool = false  # RC-269：换行须在定尺寸前开，否则被整行宽度撑宽、首行越出纸面
) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	label.horizontal_alignment = align as HorizontalAlignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = false
	ParchmentSkin.text(label, color, ceili(size * _k), bold)
	label.set_meta(&"ui_logical_font", ceili(size * _k) / UiScale.factor)
	_put(label, rect)
	parent.add_child(label)
	return label


func _fixed_row(height: float) -> Control:
	var row: Control = Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0, height * _k)
	return row


func _tag(parent: Control, line: TradeDeskRow, rect: Rect2) -> void:
	var fill: Panel = Panel.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = GOOD if line.tag_good else (BAD if line.tag_warn else NEUTRAL_TAG)
	style.set_corner_radius_all(roundi(4 * _k))
	fill.add_theme_stylebox_override(&"panel", style)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(fill, rect)
	parent.add_child(fill)
	var box: Rect2 = Rect2(Vector2.ZERO, rect.size)
	_label(fill, host.label(line.tag), box, ParchmentSkin.WOOD_TEXT, 24, true, 1)


## 商品图标。
func _icon(parent: Control, line: TradeDeskRow, rect: Rect2) -> void:
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiSkinHd.goods_icon(_art, line.goods_id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(icon, rect)
	parent.add_child(icon)


## 实物小卡：卡底和实物图未入库时画纸底空卡，只显示名称。
func _item_card(parent: Control, line: TradeDeskRow, rect: Rect2, big: bool) -> void:
	var card: Panel = Panel.new()
	card.name = "ItemCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override(&"panel", _card_style(big))
	_put(card, rect)
	parent.add_child(card)
	var picture: Rect2 = Rect2(5, 5, rect.size.x - 10, rect.size.y - 10)
	if big:
		var box: Rect2 = Rect2(0, 0, rect.size.x, rect.size.y - CARD_TITLE)
		picture = box.grow(-22)
		card.draw.connect(_draw_card_lines.bind(card))
		var title: Rect2 = Rect2(0, rect.size.y - CARD_TITLE - 8, rect.size.x, CARD_TITLE)
		_label(card, host.label(line.name), title, ParchmentSkin.INK, 26, true, 1)
	var texture: Texture2D = _item_texture(line, big)
	if texture != null:
		var shown: TextureRect = TextureRect.new()
		shown.texture = texture
		shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_put(shown, picture)
		card.add_child(shown)


func _card_style(big: bool) -> StyleBox:
	var key: String = "item_card" if big else "item_card_s"
	if FacilityView.indexed(_art, StringName("ui:hd2d.parchment." + key)):
		return ParchmentSkin.box(_art, key)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = CARD_PAPER
	style.border_color = CARD_EDGE
	style.set_border_width_all(maxi(1, roundi(2 * _k)))
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = roundi(5 * _k)
	style.shadow_offset = Vector2(3, 5) * _k
	return style


## 内距 10 的细线和标题区上方的细线，都按卡的实际尺寸画。
func _draw_card_lines(card: Control) -> void:
	var inset: float = 10 * _k
	var frame: Rect2 = Rect2(Vector2.ONE * inset, card.size - Vector2.ONE * inset * 2)
	card.draw_rect(frame, CARD_LINE, false, 1.0)
	var y: float = card.size.y - (CARD_TITLE + 6) * _k
	card.draw_line(Vector2(28 * _k, y), Vector2(card.size.x - 28 * _k, y), CARD_LINE, 1.0)


## 先查道具专属图，再查 image_selector 共用图；大卡、小卡各一张。
func _item_texture(line: TradeDeskRow, big: bool) -> Texture2D:
	var size: String = "" if big else ":small"
	for key: String in ["item.id_%d" % line.key, "item.sel_%d" % line.image_selector]:
		var id: StringName = StringName("ui:hd2d." + key + size)
		if FacilityView.indexed(_art, id):
			return _art.resolve(id, &"shared") as Texture2D
	return null


func _put(control: Control, rect: Rect2) -> void:
	control.position = rect.position * _k
	control.size = rect.size * _k


func _ui(key: String, args: Array = []) -> String:
	return host.label(TextRef.ui(key, args))


func _has(key: String) -> bool:
	return host.text_service != null and host.text_service.has(StringName("ui:" + key))
