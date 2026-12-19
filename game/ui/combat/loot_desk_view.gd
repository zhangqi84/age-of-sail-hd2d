# RC-262 战利品清单（用户 2026-11-10 选 A2，原型 local/loot-ui-mockups/A2；帧 1 稿1、2 稿2、4 稿1、5 稿1、7 稿2）。
# 一张羊皮纸：左战利品货池，中数量，右我方船队，底栏未分配与完成；俘获时右侧加侧栏；总览、结果另成小卡。
# 版式用容器排（不用绝对坐标），按 1080 高等比缩放；回答经 GameUi.submit 交回 LootDeskFlow。
class_name LootDeskView
extends UiScreen

const DESIGN: Vector2 = Vector2(1920, 1080)
## 只用位置与宽；高按内容收紧，不低于 MIN_HEIGHT（主导 11-10：货少时不留大片空白）。
const SHEET: Rect2 = Rect2(150, 110, 1560, 0)
## 俘获时：侧栏贴右边距 16，与主面板隔 12（1920 设计尺寸）。
const SIDEBAR: Rect2 = Rect2(1544, 130, 360, 0)
const CAPTURE_SHEET: Rect2 = Rect2(132, 130, 1400, 0)
const MIN_HEIGHT: float = 600.0
const POOL_VISIBLE: int = 8
const SHIPS_VISIBLE: int = 4
## 木框加雕花黄铜角（panel.frame 只画边、loot.corner_*）叠在羊皮纸上；CORNER 为角件在 1920 下的边长。
const CORNER: float = 64.0
const CARD_WIDTH: float = 1150.0
const POOL_WIDTH: float = 470.0
const MIDDLE_WIDTH: float = 210.0
const ROW_HEIGHT: float = 72.0
const SHIP_HEIGHT: float = 128.0
const SELECTED_EDGE: Color = Color8(214, 160, 40)
const SUPPLY_ICONS: Dictionary[StringName, String] = {
	&"food": "parchment.loss.food",
	&"water": "parchment.loss.water",
	&"materials": "parchment.loss.materials",
	&"ammunition": "parchment.loss.ammunition",
}
const ROW_KEYS: Dictionary[StringName, int] = {&"app_up": -1, &"app_down": 1}
const AMOUNT_KEYS: Dictionary[StringName, int] = {
	&"app_left": -1, &"app_right": 1, &"app_page_up": -10, &"app_page_down": 10
}

var _spec: LootDeskSpec
var _art: ArtResolver
var _k: float = 1.0
var _board: Control
var _amount: SpinBox
var _slider: HSlider
var _load: Button
var _pool_rows: Array[Button] = []
var _columns: HBoxContainer


func covers_dialogue() -> bool:
	return true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(_rebuild)
	hide()


func present(menu: MenuSpec) -> bool:
	if menu.id != LootDeskSpec.MENU or not menu is LootDeskSpec or HdMenuLayout.art == null:
		return false
	_spec = menu as LootDeskSpec
	_art = HdMenuLayout.art
	if _spec.stage == &"cargo":
		_spec.quantity = _default_quantity()
	show()
	_rebuild()
	return true


func spec() -> LootDeskSpec:
	return _spec


## ↑↓ 换货；←→ 调数量；确认键装上（总览、结果为下一步）；Y 换船。
func handle_input(event: InputEvent) -> bool:
	if _spec == null or not visible:
		return false
	if _spec.ask == null and _spec.stage == &"cargo":
		if (
			HdEditableNumber.handle_digit(event, _amount)
			or HdEditableNumber.digit_char(event) == "0"
		):
			return true
	return _navigation_input(event)


func _navigation_input(event: InputEvent) -> bool:
	if _spec.ask != null:
		if event is InputEventMouseButton or not GameInputActions.pressed(event, &"app_confirm"):
			return false
		_answer(LootDeskSpec.YES)
		return true
	if _spec.stage == &"cargo" and _cargo_input(event):
		return true
	if event is InputEventMouseButton or not GameInputActions.pressed(event, &"app_confirm"):
		return false
	match _spec.stage:
		&"cargo":
			_answer(LootDeskSpec.LOAD)
		&"summary", &"result":
			_answer(LootDeskSpec.NEXT)
	return true


func _cargo_input(event: InputEvent) -> bool:
	for action: StringName in ROW_KEYS:
		if GameInputActions.pressed(event, action, true):
			_pick(wrapi(_spec.selected + ROW_KEYS[action], 0, maxi(1, _spec.rows.size())))
			return true
	for action: StringName in AMOUNT_KEYS:
		if GameInputActions.pressed(event, action, true):
			_set_quantity(_spec.quantity + AMOUNT_KEYS[action])
			return true
	if GameInputActions.pressed(event, &"app_stop"):
		_next_ship()
		return true
	return false


func _answer(value: int) -> void:
	if not visible or host == null:
		return
	if (
		value == LootDeskSpec.LOAD
		and HdEditableNumber.consume_or_commit(_amount, _slider, _preview_quantity)
	):
		return
	if value == LootDeskSpec.LOAD and (_spec.quantity == 0 or _spec.row() == null):
		return
	hide()
	host.submit(Choice.answer(value))


func _give_up() -> void:
	if visible and host != null:
		host.submit(Choice.cancel())


func _capture(target: int) -> void:
	_spec.target = target
	_answer(LootDeskSpec.CAPTURE)


func _pick(index: int) -> void:
	if index < 0 or index >= _spec.rows.size() or index == _spec.selected:
		return
	# 保留指针下的货物行和滚动位置。换行只更新金底、数量区和右侧装载预览。
	var previous: int = _spec.selected
	_spec.selected = index
	_spec.quantity = _default_quantity()
	for at: int in [previous, index]:
		if at < 0 or at >= _pool_rows.size():
			continue
		var row: Button = _pool_rows[at]
		_style_row(row, at == index)
		for node: Node in row.find_children("*", "Label", true, false):
			ParchmentSkin.text(node as Label, ParchmentSkin.INK, ceili(28 * _k), at == index)
	for child: Node in _columns.get_children():
		if child.name in [&"LootAmount", &"LootFleet"]:
			_columns.remove_child(child)
			child.queue_free()
	_build_middle(_columns, false)
	_build_fleet(_columns, false)
	_refresh_amount()


func _pick_ship(uid: int) -> void:
	_spec.ship = uid
	_spec.quantity = _default_quantity()
	_rebuild()


func _next_ship() -> void:
	if _spec.ships.size() < 2:
		return
	var index: int = 0
	for at: int in _spec.ships.size():
		if _spec.ships[at].uid == _spec.ship:
			index = at
	_pick_ship(_spec.ships[wrapi(index + 1, 0, _spec.ships.size())].uid)


## 还能装多少（正）与能卸多少（负）。
func _bounds() -> Vector2i:
	var line: LootDeskRow = _spec.row()
	var ship: LootDeskShip = _spec.find_ship(_spec.ship)
	if line == null or ship == null:
		return Vector2i.ZERO
	return Vector2i(-ship.held(line), mini(line.amount, ship.space()))


func _default_quantity() -> int:
	var span: Vector2i = _bounds()
	return span.y if span.y > 0 else span.x


func _set_quantity(value: int) -> void:
	HdEditableNumber.adjust(_amount, value, _preview_quantity)


func _preview_quantity(value: int) -> void:
	var span: Vector2i = _bounds()
	_spec.quantity = clampi(value, span.x, span.y)
	_refresh_amount()


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	if is_instance_valid(_board):
		remove_child(_board)
		_board.queue_free()
	_pool_rows.clear()
	_amount = null
	_slider = null
	_load = null
	var area: Vector2 = get_viewport_rect().size
	_k = minf(area.x / DESIGN.x, area.y / DESIGN.y)
	_board = Control.new()
	_board.name = "LootBoard"
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.position = (area - DESIGN * _k) * 0.5
	_board.size = DESIGN * _k
	add_child(_board)
	match _spec.stage:
		&"summary":
			_build_summary()
		&"result":
			_build_result()
		_:
			_build_sheet()


# ---- 帧 1：战果总览 ----


func _build_summary() -> void:
	var body: VBoxContainer = _card("combat.loot.summary")
	var reward: String = (
		_ui("combat.loot.gold", [_spec.money])
		if _spec.prize == null
		else _ui("combat.loot.reward", [_spec.money, _spec.prize])
	)
	_line(body, reward, 34, ParchmentSkin.INK, true, 1).name = "LootReward"
	_line(
		body, _ui("combat.loot.capturable", [_spec.targets.size()]), 32, ParchmentSkin.INK, false, 1
	)
	var fleet: HBoxContainer = HBoxContainer.new()
	fleet.alignment = BoxContainer.ALIGNMENT_CENTER
	fleet.add_theme_constant_override(&"separation", roundi(36 * _k))
	for target: LootDeskTarget in _spec.targets:
		fleet.add_child(_icon(_ship_icon(), 80))
	body.add_child(fleet)
	_rule(body)
	_line(body, _ui("combat.loot.goods"), 30, ParchmentSkin.MUTED, true, 1)
	# 卡宽到屏宽六成（主导 11-10），货物排两栏，竖向放得下放大后的字。
	var goods: GridContainer = GridContainer.new()
	goods.name = "SummaryGoods"
	goods.columns = 2
	goods.add_theme_constant_override(&"h_separation", roundi(48 * _k))
	goods.add_theme_constant_override(&"v_separation", 0)
	body.add_child(goods)
	for line: LootDeskRow in _spec.rows:
		var item: Button = _goods_line(line, -1, false, 32)
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		goods.add_child(item)
	_rule(body)
	var free: String = _ui("combat.loot.free", [_spec.free_slots, _spec.free_captains])
	_line(body, free, 28, ParchmentSkin.MUTED, false, 1)
	var start: Button = _button(body, "combat.loot.start", "primary", 34, Vector2(360, 72))
	start.name = "LootStart"
	start.pressed.connect(_answer.bind(LootDeskSpec.NEXT))


# ---- 帧 7：分配结果 ----


func _build_result() -> void:
	var card: VBoxContainer = _card("combat.loot.result")
	# 多艘俘船和长姓名需要换行；固定继续按钮，明细可滚动。
	var body: VBoxContainer = card if _spec.capture_notes.is_empty() else _scrolled(card, 720)
	for note: TextRef in _spec.capture_notes:
		var label: Label = _line(body, host.label(note), 28, ParchmentSkin.INK, true)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var none: String = _ui("combat.loot.none")
	_section(body, "combat.loot.captured")
	var captured: VBoxContainer = _boxed(body, "ResultCaptured")
	if _spec.captured.is_empty():
		_line(captured, none, 30, ParchmentSkin.MUTED)
	for ship_name: TextRef in _spec.captured:
		_icon_line(captured, _ship_icon(), host.label(ship_name), ParchmentSkin.INK)
	_section(body, "combat.loot.loaded")
	var loaded: VBoxContainer = _boxed(body, "ResultLoaded")
	var by_ship: Dictionary[int, Array] = {}
	var order: Array[int] = []
	for entry: Array in _spec.loaded:
		var uid: int = entry[0]
		var goods: TextRef = entry[1]
		var count: int = entry[2]
		if not by_ship.has(uid):
			by_ship[uid] = []
			order.append(uid)
		by_ship[uid].append(_ui("combat.loot.amount", [host.label(goods), count]))
	if order.is_empty():
		_line(loaded, none, 30, ParchmentSkin.MUTED)
	for uid: int in order:
		var ship: String = host.label(TextRef.ui("combat.ship", [uid]))
		var goods_text: String = "、".join(PackedStringArray(by_ship[uid]))
		var text: String = _ui("combat.loot.ship_goods", [ship, goods_text])
		_icon_line(loaded, _ship_icon(), text, ParchmentSkin.INK)
	_section(body, "combat.loot.discarded")
	# 主导 11-10：丢弃栏与上两栏同样的线框（不用整行灰底），文字淡一档。
	var dropped: VBoxContainer = _boxed(body, "Discarded")
	if _spec.discarded.is_empty():
		_line(dropped, none, 30, ParchmentSkin.MUTED)
	for line: LootDeskRow in _spec.discarded:
		var text: String = _ui("combat.loot.amount", [host.label(line.name), line.amount])
		_icon_line(dropped, _goods_icon(line), text, ParchmentSkin.MUTED)
	var go: Button = _button(card, "combat.loot.continue", "primary", 34, Vector2(360, 72))
	go.name = "LootContinue"
	go.pressed.connect(_answer.bind(LootDeskSpec.NEXT))


## 结果卡的细线框（原型帧 7 稿 2：每栏一格）。
func _boxed(body: VBoxContainer, box_name: String) -> VBoxContainer:
	var box: PanelContainer = PanelContainer.new()
	box.name = box_name
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(ParchmentSkin.LINE, 0.08)
	style.border_color = Color(ParchmentSkin.LINE, 0.7)
	style.set_border_width_all(maxi(1, roundi(1.5 * _k)))
	style.set_corner_radius_all(roundi(4 * _k))
	style.set_content_margin_all(10 * _k)
	box.add_theme_stylebox_override(&"panel", style)
	body.add_child(box)
	return _vbox(box, 6)


func _icon_line(parent: Control, texture: Texture2D, text: String, color: Color) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", roundi(14 * _k))
	parent.add_child(row)
	row.add_child(_icon(texture, 56))
	_line(row, text, 30, color)


# ---- 帧 2、4、5：清单 ----


func _build_sheet() -> void:
	var capturing: bool = _spec.stage == &"capture"
	var rect: Rect2 = CAPTURE_SHEET if capturing else SHEET
	var sheet: PanelContainer = _panel(rect)
	sheet.name = "LootSheet"
	sheet.custom_minimum_size.y = MIN_HEIGHT * _k
	var body: VBoxContainer = _vbox(sheet, 12)
	_title(body, "combat.loot.title")
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", roundi(24 * _k))
	body.add_child(columns)
	_columns = columns
	_build_pool(columns, capturing)
	_build_middle(columns, capturing)
	_build_fleet(columns, capturing)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(spacer)
	var foot: HBoxContainer = HBoxContainer.new()
	body.add_child(foot)
	var left: Label = _line(
		foot, _ui("combat.loot.unassigned", [_spec.unassigned()]), 40, ParchmentSkin.INK, true
	)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var finish: Button = _button(foot, "combat.loot.finish", "primary", 34, Vector2(420, 76))
	finish.name = "LootFinish"
	finish.disabled = capturing
	finish.pressed.connect(_answer.bind(LootDeskSpec.FINISH))
	if capturing:
		_build_sidebar()
		_banner()
	_refresh_amount()
	if _spec.ask != null:
		_build_ask()


## 帧 3、6：结束俘获、结束分货的问句叠在压暗的清单上，列出将放弃的敌船或将丢弃的货。
func _build_ask() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.name = "LootDim"
	dim.color = Color(0, 0, 0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.add_child(center)
	var card: PanelContainer = PanelContainer.new()
	card.name = "LootAsk"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k))
	card.custom_minimum_size.x = 600 * _k
	center.add_child(card)
	_framed(card)
	var body: VBoxContainer = _vbox(card, 14)
	var seal: CenterContainer = CenterContainer.new()
	body.add_child(seal)
	seal.add_child(_icon(UiSkinHd.texture(_art, "notice.seal.loot"), 72))
	var question: Label = _line(body, host.label(_spec.ask), 30, ParchmentSkin.INK, true, 1)
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var items: VBoxContainer = _boxed(body, "AskItems")
	if _spec.stage == &"capture":
		for target: LootDeskTarget in _spec.targets:
			_icon_line(items, _ship_icon(), host.label(target.name), ParchmentSkin.INK)
	else:
		for line: LootDeskRow in _spec.rows:
			if line.amount != 0:
				var text: String = _ui("combat.loot.amount", [host.label(line.name), line.amount])
				_icon_line(items, _goods_icon(line), text, ParchmentSkin.INK)
	if items.get_child_count() == 0:
		(items.get_parent() as Control).hide()
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", roundi(28 * _k))
	body.add_child(buttons)
	var yes: Button = _button(buttons, "common.yes", "primary", 30, Vector2(170, 62))
	yes.name = "LootYes"
	yes.pressed.connect(_answer.bind(LootDeskSpec.YES))
	var no: Button = _button(buttons, "common.no", "step", 30, Vector2(170, 62))
	no.name = "LootNo"
	no.pressed.connect(_answer.bind(LootDeskSpec.NO))


func _build_pool(columns: HBoxContainer, capturing: bool) -> void:
	var pool: VBoxContainer = _column(columns, "combat.loot.pool", POOL_WIDTH)
	pool.name = "LootPool"
	var shown: int = clampi(_spec.rows.size(), 1, POOL_VISIBLE)
	var rows: VBoxContainer = _scrolled(pool, shown * ROW_HEIGHT)
	for index: int in _spec.rows.size():
		var line: LootDeskRow = _spec.rows[index]
		var row: Button = _goods_line(line, index, not capturing and index == _spec.selected)
		row.disabled = capturing
		_pool_rows.append(row)
		row.pressed.connect(_pick.bind(index))
		rows.add_child(row)


func _build_middle(columns: HBoxContainer, capturing: bool) -> void:
	var middle: VBoxContainer = VBoxContainer.new()
	middle.name = "LootAmount"
	middle.custom_minimum_size.x = MIDDLE_WIDTH * _k
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_theme_constant_override(&"separation", roundi(14 * _k))
	columns.add_child(middle)
	var steps: HBoxContainer = HBoxContainer.new()
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_child(steps)
	# 主导 11-10：加减号用木色小方钮（购买数字键那套 big），数量放在浅色数量框里（原型帧 5）。
	var minus: Button = _button(steps, "", "big", 30, Vector2(56, 56))
	minus.text = "−"
	minus.pressed.connect(func() -> void: _set_quantity(_spec.quantity - 1))
	var field: PanelContainer = PanelContainer.new()
	field.name = "LootAmountField"
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_theme_stylebox_override(&"panel", ParchmentSkin.box(_art, "field"))
	field.custom_minimum_size = Vector2(80, 56) * _k
	steps.add_child(field)
	var limits_now: Vector2i = _bounds()
	_amount = HdEditableNumber.field(
		limits_now.x, limits_now.y, _spec.quantity, TextFit.font_size(30, _k), _preview_quantity
	)
	_amount.editable = not capturing and limits_now.x < limits_now.y
	field.add_child(_amount)
	var plus: Button = _button(steps, "", "big", 30, Vector2(56, 56))
	plus.text = "+"
	plus.pressed.connect(func() -> void: _set_quantity(_spec.quantity + 1))
	_slider = HSlider.new()
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.step = 1
	_slider.custom_minimum_size = Vector2(MIDDLE_WIDTH, 40) * _k
	var track: StyleBoxTexture = ParchmentSkin.box(_art, "slider.track")
	var fill: StyleBoxTexture = ParchmentSkin.box(_art, "slider.fill")
	for style: StyleBoxTexture in [track, fill]:
		style.content_margin_top = 8 * _k
		style.content_margin_bottom = 8 * _k
	_slider.add_theme_stylebox_override(&"slider", track)
	_slider.add_theme_stylebox_override(&"grabber_area", fill)
	_slider.add_theme_stylebox_override(&"grabber_area_highlight", fill)
	_slider.add_theme_icon_override(&"grabber", ParchmentSkin.icon(_art, "slider.knob", 36 * _k))
	_slider.add_theme_icon_override(
		&"grabber_highlight", ParchmentSkin.icon(_art, "slider.knob.hover", 36 * _k)
	)
	middle.add_child(_slider)
	var span: Vector2i = _bounds()
	_slider.min_value = span.x
	_slider.max_value = maxi(span.y, span.x + 1)
	_slider.value_changed.connect(func(value: float) -> void: _set_quantity(roundi(value)))
	var limits: HBoxContainer = HBoxContainer.new()
	middle.add_child(limits)
	# 左端：船上有这种货时写“可卸 N”，没有就写 0。
	var low_text: String = _ui("combat.loot.min_unload", [-span.x]) if span.x < 0 else "0"
	var low: Label = _line(limits, low_text, 22, ParchmentSkin.MUTED)
	low.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line(limits, _ui("combat.loot.max", [span.y]), 22, ParchmentSkin.MUTED, false, 2)
	_load = _button(middle, "combat.loot.load", "step", 28, Vector2(170, 60))
	_load.name = "LootLoad"
	HdEditableNumber.bind_submit(_amount, _slider, _preview_quantity, [_load])
	_load.pressed.connect(_answer.bind(LootDeskSpec.LOAD))
	for control: Control in [minus, plus, _load]:
		(control as Button).disabled = capturing
	_slider.editable = not capturing


func _build_fleet(columns: HBoxContainer, capturing: bool) -> void:
	var fleet: VBoxContainer = _column(columns, "combat.loot.fleet", 0)
	fleet.name = "LootFleet"
	fleet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shown: int = clampi(_spec.ships.size(), 1, SHIPS_VISIBLE)
	# 选中卡四周有约 8 像素光晕，列表留出边距免得被裁。
	var cards: VBoxContainer = _scrolled(fleet, shown * (SHIP_HEIGHT + 12) + 16, 8)
	cards.add_theme_constant_override(&"separation", roundi(12 * _k))
	for ship: LootDeskShip in _spec.ships:
		var card: Button = _ship_card(ship, not capturing and ship.uid == _spec.ship)
		card.disabled = capturing
		card.pressed.connect(_pick_ship.bind(ship.uid))
		cards.add_child(card)


## 竖向列表：可视高 height（1920 设计尺寸），内容超出才出滚动；pad 为四周留白。
func _scrolled(parent: Control, height: float, pad: float = 0.0) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_NONE
	scroll.custom_minimum_size.y = height * _k
	parent.add_child(scroll)
	RivetScroll.attach(scroll, _art)  # 翻页铆扣（UI-15，用户 11-21 再定）。
	var margin: MarginContainer = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override(StringName("margin_" + side), roundi(pad * _k))
	scroll.add_child(margin)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 0)
	margin.add_child(list)
	return list


func _ship_card(ship: LootDeskShip, selected: bool) -> Button:
	var card: Button = Button.new()
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size.y = SHIP_HEIGHT * _k
	var cut: bool = _has_cut("ship_row_selected" if selected else "ship_row_normal")
	var style: StyleBoxTexture = ParchmentSkin.box(_art, "item_card_s")
	if cut:
		style = UiSkin.box(
			_art, StringName("hd2d.loot.ship_row_" + ("selected" if selected else "normal"))
		)
		if selected:
			# 选中图四周多约 8 像素光晕，叠放时与普通态对齐。
			for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				style.set_expand_margin(side, 8 * _k)
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		card.add_theme_stylebox_override(state, style)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override(&"separation", roundi(16 * _k))
	_inset(row, 14)
	card.add_child(row)
	row.add_child(_icon(_ship_icon(), 78 if cut else 96))
	var info: VBoxContainer = VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	var names: HBoxContainer = HBoxContainer.new()
	names.add_theme_constant_override(&"separation", roundi(28 * _k))
	info.add_child(names)
	_line(names, host.label(ship.name), 28, ParchmentSkin.INK, true)
	if ship.type_name != null:
		_line(names, host.label(ship.type_name), 24, ParchmentSkin.MUTED)
	var adding: int = _spec.quantity if selected else 0
	info.add_child(_cargo_bar(ship, adding))
	var space: String = _ui("combat.loot.space", [ship.space()])
	if adding != 0:
		space = _ui("combat.loot.after", [maxi(0, ship.space() - adding)])
	# 主导 11-10：船卡写三项（耐久／水手／空舱），同侧栏敌船行的口径。
	if ship.durability >= 0:
		var stats: Array = [ship.durability, ship.max_durability, ship.crew]
		space = "%s　%s" % [_ui("combat.loot.target", stats), space]
	_line(info, space, 22, ParchmentSkin.MUTED)
	if selected and not cut:
		var edge: StyleBoxFlat = StyleBoxFlat.new()
		edge.draw_center = false
		edge.border_color = SELECTED_EDGE
		edge.set_border_width_all(maxi(2, roundi(4 * _k)))
		edge.set_corner_radius_all(roundi(6 * _k))
		var frame: Panel = Panel.new()
		frame.name = "Selected"
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_theme_stylebox_override(&"panel", edge)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card.add_child(frame)
	return card


## 舱位条（progress.track 底槽）：已装用 fill.gold，本次要装或卸的量用 fill.green 叠在已装末端。
func _cargo_bar(ship: LootDeskShip, adding: int) -> Control:
	var bar: Control = Control.new()
	bar.name = "CargoBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(0, 22 * _k)
	var track: StyleBoxTexture = UiSkin.box(_art, &"hd2d.progress.track")
	var used_fill: StyleBoxTexture = UiSkin.box(_art, &"hd2d.progress.fill.gold")
	var add_fill: StyleBoxTexture = UiSkin.box(_art, &"hd2d.progress.fill.green")
	bar.draw.connect(
		func() -> void:
			var area: Rect2 = Rect2(Vector2.ZERO, bar.size)
			track.draw(bar.get_canvas_item(), area)
			var inner: Rect2 = area.grow(-maxf(1.0, 1.5 * _k))
			var total: float = maxf(1.0, float(ship.capacity))
			var used: float = inner.size.x * clampf(ship.used / total, 0.0, 1.0)
			var change: float = inner.size.x * clampf(absf(adding) / total, 0.0, 1.0)
			var kept: float = used - change if adding < 0 else used
			_segment(bar, used_fill, inner, 0.0, kept)
			if adding != 0:
				_segment(bar, add_fill, inner, kept, minf(change, inner.size.x - kept))
	)
	return bar


func _segment(
	bar: Control, fill: StyleBoxTexture, inner: Rect2, start: float, width: float
) -> void:
	var ends: float = fill.get_margin(SIDE_LEFT) + fill.get_margin(SIDE_RIGHT)
	if width < maxf(1.0, ends):
		return
	var rect: Rect2 = Rect2(inner.position + Vector2(start, 0), Vector2(width, inner.size.y))
	fill.draw(bar.get_canvas_item(), rect)


func _build_sidebar() -> void:
	var side: PanelContainer = _panel(SIDEBAR, 0.75)
	side.name = "LootCapture"
	side.custom_minimum_size.y = MIN_HEIGHT * _k
	var body: VBoxContainer = _vbox(side, 10)
	_line(body, _ui("combat.loot.capture_title"), 36, ParchmentSkin.INK, true, 1)
	_line(
		body,
		_ui("combat.loot.capture_left", [_spec.capture_left]),
		26,
		ParchmentSkin.MUTED,
		false,
		1
	)
	var shown: int = clampi(_spec.targets.size() + _spec.captured.size(), 1, 5)
	var list: VBoxContainer = _scrolled(body, shown * ROW_HEIGHT * 1.6)
	for target: LootDeskTarget in _spec.targets:
		var row: Button = _target_row(target)
		row.disabled = _spec.capture_left <= 0
		row.pressed.connect(_capture.bind(target.id))
		list.add_child(row)
	for ship_name: TextRef in _spec.captured:
		var done: HBoxContainer = HBoxContainer.new()
		done.name = "Captured"
		list.add_child(done)
		var tick: Texture2D = _cut("check_mark")
		if tick != null:
			done.add_child(_icon(tick, 32))
		var mark: String = "" if tick != null else "✓ "
		_line(done, mark + host.label(ship_name), 24, ParchmentSkin.MUTED)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(spacer)
	var finish: Button = _button(
		body, "combat.loot.capture_finish", "primary", 30, Vector2(290, 64)
	)
	finish.name = "LootCaptureFinish"
	finish.pressed.connect(_answer.bind(LootDeskSpec.FINISH))
	# 原型帧 2 的“取消”：同取消键，流程按“完成俘获”问一句。
	var cancel: Button = _button(body, "common.cancel", "step", 28, Vector2(290, 56))
	cancel.name = "LootCaptureCancel"
	cancel.pressed.connect(_give_up)


func _target_row(target: LootDeskTarget) -> Button:
	var row: Button = _row_button(ROW_HEIGHT * 1.6, false)
	var line: HBoxContainer = _row_box(row)
	line.add_child(_icon(_ship_icon(), 52))
	var info: VBoxContainer = VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(info)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override(&"separation", 0)
	# 侧栏窄：船名、船型、耐久与水手各占一行（主导 11-10：要看得清船名、耐久和水手）。
	_line(info, host.label(target.name), 26, ParchmentSkin.INK, true)
	if target.type_name != null:
		_line(info, host.label(target.type_name), 20, ParchmentSkin.MUTED)
	var stats: Array = [target.durability, target.max_durability, target.crew]
	# 侧栏 360 宽：图标 52、属性行 18 号字，“水手 N”不出框（11-10 实拍）。
	_line(info, _ui("combat.loot.target", stats), 18, ParchmentSkin.MUTED)
	return row


func _banner() -> void:
	var ribbon: PanelContainer = PanelContainer.new()
	ribbon.name = "LootBanner"
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxTexture = ParchmentSkin.box(_art, "panel")
	style.content_margin_left = 56 * _k
	style.content_margin_right = 56 * _k
	style.content_margin_top = 14 * _k
	style.content_margin_bottom = 14 * _k
	ribbon.add_theme_stylebox_override(&"panel", style)
	_line(ribbon, _ui("combat.loot.capture_hint"), 30, ParchmentSkin.INK, true, 1)
	_board.add_child(ribbon)
	ribbon.reset_size()
	var center: float = (CAPTURE_SHEET.position.x + CAPTURE_SHEET.size.x * 0.5) * _k
	ribbon.position = Vector2(center - ribbon.size.x * 0.5, (CAPTURE_SHEET.position.y - 44) * _k)


func _refresh_amount() -> void:
	if not is_instance_valid(_amount):
		return
	_amount.set_value_no_signal(_spec.quantity)
	if is_instance_valid(_slider):
		_slider.set_value_no_signal(_spec.quantity)
	if is_instance_valid(_load):
		_load.text = _ui("combat.loot.unload" if _spec.quantity < 0 else "combat.loot.load")
		_load.disabled = _spec.stage != &"cargo" or _spec.quantity == 0
	var fleet: Node = _board.find_child("LootFleet", true, false)
	if fleet != null:
		for bar: Node in fleet.find_children("CargoBar", "Control", true, false):
			(bar as Control).queue_redraw()


# ---- 共用小件 ----


func _goods_line(line: LootDeskRow, index: int, selected: bool, size: int = 28) -> Button:
	var row: Button = _row_button(ROW_HEIGHT * size / 28.0, selected)
	row.name = "Pool%d" % index if index >= 0 else "Goods"
	var box: HBoxContainer = _row_box(row)
	box.add_child(_icon(_goods_icon(line), roundi(44 * size / 28.0)))
	var title: Label = _line(box, host.label(line.name), size, ParchmentSkin.INK, selected)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line(box, str(line.amount), size, ParchmentSkin.INK, selected, 2)
	return row


## 美术 11-10 的 RC-262 切图（清单 loot.*）；没入库时返回 null，各处退回现有切图。
func _cut(key: String) -> Texture2D:
	return UiSkinHd.icon(_art, key, "loot")


func _has_cut(key: String) -> bool:
	return _cut(key) != null


func _ship_icon() -> Texture2D:
	var thumb: Texture2D = _cut("ship_thumb")
	return thumb if thumb != null else UiSkinHd.texture(_art, "icon.info.ships")


func _goods_icon(line: LootDeskRow) -> Texture2D:
	if line.kind == &"goods":
		return UiSkinHd.goods_icon(_art, line.goods_id)
	var key: String = SUPPLY_ICONS.get(line.kind, "parchment.loss.cargo")
	return UiSkinHd.texture(_art, key)


func _row_button(height: float, selected: bool) -> Button:
	var row: Button = Button.new()
	row.focus_mode = Control.FOCUS_NONE
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.custom_minimum_size.y = height * _k
	_style_row(row, selected)
	row.draw.connect(
		func() -> void:
			var y: float = row.size.y - 1
			row.draw_line(Vector2(0, y), Vector2(row.size.x, y), Color(ParchmentSkin.LINE, 0.6))
	)
	return row


func _style_row(row: Button, selected: bool) -> void:
	var empty: StyleBoxEmpty = StyleBoxEmpty.new()
	var chosen: StyleBox = UiSkin.box(_art, &"hd2d.select.bar") if selected else empty
	for state: StringName in [&"normal", &"pressed", &"disabled", &"focus"]:
		row.add_theme_stylebox_override(state, chosen)
	var hover: StyleBoxFlat = StyleBoxFlat.new()
	hover.bg_color = Color(ParchmentSkin.LINE, 0.18)
	row.add_theme_stylebox_override(&"hover", chosen if selected else hover)


func _row_box(row: Button) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override(&"separation", roundi(16 * _k))
	_inset(box, 12)
	row.add_child(box)
	return box


func _inset(control: Control, margin: float) -> void:
	control.offset_left = margin * _k
	control.offset_right = -margin * _k
	control.offset_top = margin * 0.5 * _k
	control.offset_bottom = -margin * 0.5 * _k


func _column(parent: HBoxContainer, key: String, width: float) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = width * _k
	column.add_theme_constant_override(&"separation", 0)
	parent.add_child(column)
	_line(column, _ui(key), 32, ParchmentSkin.INK, true, 1)
	_rule(column)
	return column


## 总览、结果的小卡：居中，宽 CARD_WIDTH，高随内容。
func _card(title: String) -> VBoxContainer:
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.add_child(center)
	var card: PanelContainer = PanelContainer.new()
	card.name = "LootCard"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k * 1.5))
	card.custom_minimum_size.x = CARD_WIDTH * _k
	center.add_child(card)
	_framed(card)
	var body: VBoxContainer = _vbox(card, 10)
	_title(body, title)
	return body


func _title(body: VBoxContainer, key: String) -> void:
	var head: HBoxContainer = HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override(&"separation", roundi(16 * _k))
	body.add_child(head)
	_line(head, _ui(key), 44, ParchmentSkin.INK, true, 1)
	head.add_child(_icon(UiSkinHd.texture(_art, "notice.seal.loot"), 72))


func _section(body: VBoxContainer, key: String) -> void:
	_rule(body)
	_line(body, _ui(key), 26, ParchmentSkin.MUTED, true)


## pad：羊皮纸内边距倍数（整张清单 1.5，窄侧栏 0.6 免得内容区被边距挤掉）。
func _panel(rect: Rect2, pad: float = 1.5) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k * pad))
	panel.position = rect.position * _k
	panel.size = rect.size * _k
	_board.add_child(panel)
	_framed(panel)
	return panel


## 主导 11-10：羊皮纸外加深棕木框与黄铜角件（原型的面板边）。木框只画边（不盖纸面），角件压在框角。
func _framed(panel: Control) -> void:
	var frame: StyleBoxTexture = UiSkin.box(_art, &"hd2d.panel.frame")
	frame.draw_center = false
	var corners: Array[Texture2D] = []
	for key: String in ["tl", "tr", "bl", "br"]:
		# 主导 11-10：角件要原型的雕花黄铜角（loot.corner_*，待美术补）；没入库就只画木框，不用圆铆钉顶替。
		corners.append(_cut("corner_" + key))
	panel.draw.connect(
		func() -> void:
			var area: Rect2 = Rect2(Vector2.ZERO, panel.size)
			frame.draw(panel.get_canvas_item(), area)
			# 美术 11-10：雕花角 85×85（2560 尺度），1920 下 64；外角对齐面板外角，压在木框上。
			var side: float = CORNER * _k
			var spots: Array[Vector2] = [
				Vector2.ZERO,
				Vector2(area.size.x - side, 0),
				Vector2(0, area.size.y - side),
				Vector2(area.size.x - side, area.size.y - side),
			]
			for index: int in corners.size():
				if corners[index] != null:
					panel.draw_texture_rect(
						corners[index], Rect2(spots[index], Vector2(side, side)), false
					)
	)


func _vbox(parent: Control, gap: float) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", roundi(gap * _k))
	parent.add_child(box)
	return box


func _rule(parent: Control) -> void:
	var line: ColorRect = ColorRect.new()
	line.color = ParchmentSkin.LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size.y = maxf(1.0, 2 * _k)
	parent.add_child(line)


func _icon(texture: Texture2D, side: float) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.texture = texture
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(side, side) * _k
	return icon


func _button(parent: Control, key: String, kind: String, size: int, minimum: Vector2) -> Button:
	var button: Button = Button.new()
	button.text = _ui(key) if not key.is_empty() else ""
	button.focus_mode = Control.FOCUS_NONE
	ParchmentSkin.button(button, _art, kind, ceili(size * _k))
	if kind in ["step", "big"]:
		# 主导 11-10：不出现纯黑块。木色按钮的禁用图是黑底，禁用改用木纹压暗。
		var dull: StyleBoxTexture = ParchmentSkin.box(_art, kind + ".normal")
		dull.set_content_margin_all(0)
		dull.modulate_color = Color(0.62, 0.58, 0.54)
		button.add_theme_stylebox_override(&"disabled", dull)
	button.custom_minimum_size = minimum * _k
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(button)
	return button


func _line(
	parent: Control, text: String, size: int, color: Color, bold: bool = false, align: int = 0
) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = align as HorizontalAlignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ParchmentSkin.text(label, color, ceili(size * _k), bold)
	parent.add_child(label)
	return label


func _ui(key: String, args: Array = []) -> String:
	return host.label(TextRef.ui(key, args)) if host != null else key
