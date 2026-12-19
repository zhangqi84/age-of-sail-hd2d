# 情报查询（05、06）、海上随身物（11）、交易所行情（23）、登陆分货（24）。
# 左右两栏只有当前流程所问的一栏能提交。返回不跳过会计发言、货物选择、数量或丢弃确认。
class_name HdLedgerView
extends UiScreen

const BAG: StringName = &"item.pick"
## 两个设施名单只预览当前已开放的发现物，确认后仍回原流程讲述或报告。
const DISCOVERY_ACTIONS: Dictionary[StringName, String] = {
	&"pub.waitress.story": "ledger.tell", &"world.discovery.report": "world.report"
}
const TITLES: Dictionary[StringName, String] = {
	LedgerSpec.DISCOVERIES: "ledger.discovery",
	LedgerSpec.GOODS: "ledger.goods",
	BAG: "item.inventory",
	LedgerSpec.MARKET: "ledger.market",
	LedgerSpec.SHIPS: "ledger.cargo",
	LedgerSpec.ITEMS: "ledger.cargo",
}
const CELL_FONT: int = 30

var _discovery_action: String
var _art: ArtResolver
var _sheet: LedgerSpec
var _detail: MenuSpec
var _bag: ItemMenuSpec
var _slot: int = -1
var _action: int = -1
var _current: int
var _rows: Array[Button] = []
var _back: Button
var _list: ScrollContainer
var _right: Control
var _reading: ScrollContainer
var _note: Label
var _k: float
var _picked: StyleBox
var _plain: StyleBox
var _hover: StyleBox
var _list_top: int = 0
var _pinned_bottom: bool = false
var _last_sheet_id: StringName = &""
var _kept_top: bool = false
var _ensure_visible: bool = true
var _ensure_after_restore: bool = false


func _ready() -> void:
	name = "Ledger"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiScale.listen(_rescale)
	hide()


func _exit_tree() -> void:
	UiScale.unlisten(_rescale)


func _rescale() -> void:
	if not visible or _sheet == null:
		return
	var old_k: float = _k if _k > 0.0 else 1.0
	var new_k: float = UiScale.factor / 1.5
	var active_scroll: ScrollContainer = (
		_list if is_instance_valid(_list) else find_child("Choices", true, false) as ScrollContainer
	)
	_capture_scroll(active_scroll)
	if not _pinned_bottom and not is_equal_approx(old_k, new_k):
		_list_top = roundi(float(_list_top) * new_k / old_k)
	_ensure_visible = false
	_ensure_after_restore = true
	_rebuild()


func _capture_scroll(scroll: ScrollContainer) -> void:
	if not is_instance_valid(scroll):
		_pinned_bottom = false
		return
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	_list_top = scroll.scroll_vertical
	_pinned_bottom = (
		bar.max_value > bar.page + 0.5 and bar.value + bar.page >= bar.max_value - 1.0
	)


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func owns_hints() -> bool:
	return true


func rows() -> Array[Button]:
	return _rows


func back_button() -> Button:
	return _back


func current() -> int:
	return _action if _detail is ItemMenuSpec else _current


func present(menu: MenuSpec) -> bool:
	if _sea_menu(menu):
		return true
	_bag = null
	_slot = -1
	var sheet: LedgerSpec = menu as LedgerSpec
	_discovery_action = DISCOVERY_ACTIONS.get(menu.id, "ledger.read")
	if menu.id in DISCOVERY_ACTIONS:
		sheet = LedgerSpec.new(LedgerSpec.DISCOVERIES, menu.options)
		sheet.initial_focus = menu.initial_focus
	if sheet == null:
		sheet = menu.context.get("ledger")
	if HdMenuLayout.art == null or sheet == null or not TITLES.has(sheet.id):
		return false
	var keep: bool = (_kept_top or visible) and sheet.id == _last_sheet_id
	_kept_top = false
	if visible and is_instance_valid(_list) and sheet.id == _last_sheet_id:
		_capture_scroll(_list)
	if not keep:
		_list_top = 0
		_pinned_bottom = false
		_ensure_visible = true
		_ensure_after_restore = false
	_last_sheet_id = sheet.id
	_sheet = sheet
	_detail = menu if menu.context.has("ledger") else null
	_art = HdMenuLayout.art
	_current = 0
	var value: int = menu.context.get("ledger_value", sheet.initial_focus)
	for i: int in sheet.options.size():
		if sheet.options[i].value == value:
			_current = i
			break
	show()
	_rebuild()
	return true


## 港内由 ItemBagView 先接管；海战有单独的宿主。这里只记住本次流程交出的槽，不按物品编号合并。
func _sea_menu(menu: MenuSpec) -> bool:
	if (
		not menu is ItemMenuSpec
		or not HdMenuLayout.hide_back
		or HdMenuLayout.bottom_align
		or HdMenuLayout.art == null
		or host.facility_view.visible
	):
		return false
	if menu.id == BAG:
		_bag = menu as ItemMenuSpec
		_sheet = LedgerSpec.new(BAG, menu.options)
		_detail = null
		_current = 0
		for i: int in menu.options.size():
			if menu.options[i].value == _slot:
				_current = i
	elif (
		menu.id == &"item.action"
		and _bag != null
		and _slot >= 0
		and _current < _bag.options.size()
		and _bag.options[_current].value == _slot
	):
		_detail = menu
		_action = -1
		for i: int in menu.options.size():
			if menu.options[i].enabled:
				_action = i
				break
	else:
		return false
	var keep_bag: bool = (_kept_top or visible) and _last_sheet_id == BAG
	_kept_top = false
	if visible and is_instance_valid(_list) and _last_sheet_id == BAG:
		_capture_scroll(_list)
	if not keep_bag:
		_list_top = 0
		_pinned_bottom = false
		_ensure_visible = true
		_ensure_after_restore = false
	_last_sheet_id = BAG
	_art = HdMenuLayout.art
	show()
	_rebuild()
	return true


func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouse:
		return false
	if GameInputActions.pressed(event, &"app_confirm"):
		if _detail is ItemMenuSpec:
			if _action >= 0:
				host.submit(Choice.answer(_detail.options[_action].value))
			else:
				host.cancel()
		elif _detail != null:
			host.submit(Choice.answer(0))
		elif not _rows.is_empty():
			_pick(_current)
		elif _bag != null:
			host.cancel()
		return true
	for action: StringName in [
		&"app_up", &"app_down", &"app_page_up", &"app_page_down", &"app_left", &"app_right"
	]:
		if not GameInputActions.pressed(event, action, true):
			continue
		var step: int = -1 if action in [&"app_up", &"app_page_up", &"app_left"] else 1
		var arrow: bool = action in [&"app_up", &"app_down"]
		if _detail is ItemMenuSpec and (arrow or action in [&"app_left", &"app_right"]):
			_move_action(step)
		elif arrow and _detail == null and not _rows.is_empty():
			_focus(clampi(_current + step, 0, _rows.size() - 1))
		elif is_instance_valid(_reading):
			_reading.scroll_vertical += step * roundi(_reading.size.y * (0.25 if arrow else 0.9))
		return true
	return false


func select_value(value: int) -> void:
	for i: int in _sheet.options.size():
		if _sheet.options[i].value == value:
			_pick(i)
			return


func _pick(i: int) -> void:
	if not visible or _detail != null:
		return
	var option: MenuOption = _sheet.options[i]
	if option.enabled:
		_capture_scroll(_list)
		_kept_top = true
		_ensure_visible = false
		_ensure_after_restore = false
		_current = i
		if _bag != null:
			_slot = option.value
		host.submit(Choice.answer(option.value))


func lingers(choice: Choice) -> bool:
	if choice.cancelled:
		if _bag != null and _detail == null:
			_bag = null
			_slot = -1
		if choice.return_menu != _last_sheet_id:
			_kept_top = false
			_list_top = 0
			_pinned_bottom = false
			_ensure_after_restore = false
	return false


func _word(key: String) -> String:
	return host.label(TextRef.ui(key))


func _rebuild() -> void:
	if not visible or _sheet == null:
		return
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_rows.clear()
	_note = null
	_reading = null
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	_k = UiScale.factor / 1.5
	var split: bool = _sheet.id in [LedgerSpec.DISCOVERIES, LedgerSpec.GOODS, BAG]
	# 150% 下保持字号，先缩短行距、插图和留白，名单与正文分别滚动。
	var w: float = minf(1490 if split else 1432, safe.size.x / _k - 56)
	var h: float = minf(792, safe.size.y / _k - 164)
	var left: float = minf(474 if split else 565, w * (0.35 if split else 0.4))
	var origin: Vector2 = (safe.get_center() - Vector2(w, h) * _k / 2).round()
	origin.y = minf(origin.y, safe.end.y - (h + 108) * _k)
	var body: Control = Control.new()
	body.name = "LedgerPaper"
	body.position = origin
	body.size = Vector2(w, h) * _k
	add_child(body)
	_plain = StyleBoxEmpty.new()
	_picked = HdPaper.row(_art, "list.row.selected", _k, 0)
	_hover = HdPaper.row(_art, "list.row.hover", _k, 0)
	var width: float = left if split else w
	_panel(body, Rect2(0, 0, width, h))
	var bar: PanelContainer = HdWidgets.title(body, _art, _word(TITLES[_sheet.id]), _k, 38)
	bar.add_theme_stylebox_override(&"panel", HdPaper.scroll(_art, _k, 58))
	var roll: float = minf(width - 20, 440)
	_place(bar, Rect2((width - roll) / 2, -27, roll, 82))
	var rule: Control = HdWidgets.rule(body, _art, _k)
	_place(rule, Rect2(42, h - 130, width - 84, 4))
	_back = HdWidgets.button(body, _art, _word("common.back"), &"secondary", _k, Vector2(174, 64))
	_back.name = "LedgerBack"
	_back.focus_mode = Control.FOCUS_NONE
	_place(_back, Rect2((width - 174) / 2 if split else width - 238, h - 102, 174, 64))
	if _detail is InfoCardSpec:
		_back.text = _word("hero_intro.continue")
		_back.pressed.connect(host.submit.bind(Choice.answer(0)))
	else:
		_back.pressed.connect(host.cancel)
	_right = Control.new()
	_right.name = "Details"
	body.add_child(_right)
	if split:
		_panel(body, Rect2(left + 28, 0, w - left - 28, h))
		body.move_child(_right, -1)
		_place(_right, Rect2(left + 86, 55, w - left - 144, h - 104))
	else:
		var edge: ColorRect = ColorRect.new()
		edge.color = ParchmentSkin.LINE
		body.add_child(edge)
		_place(edge, Rect2(left + 18, 92, 2, h - 254))
		_place(_right, Rect2(left + 60, 88, w - left - 124, h - 248))
		_note = HdLedgerDetail.line(
			body, "", Rect2(64, h - 102, w - 344, 64), 28, _k, false, ParchmentSkin.MUTED
		)
		_note.name = "Statement"
	_choices(body, Rect2(30 if split else 54, 92, left - (60 if split else 84), h - 252), split)
	_render()
	_hints(safe)


func _place(node: Control, box: Rect2) -> void:
	node.position = (box.position * _k).round()
	node.size = (box.size * _k).round()


func _panel(parent: Control, box: Rect2) -> void:
	var paper: Panel = Panel.new()
	paper.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k))
	parent.add_child(paper)
	_place(paper, box)


func _choices(parent: Control, area: Rect2, split: bool) -> void:
	var choosing_goods: bool = _sheet.id == LedgerSpec.ITEMS
	var options: Array[MenuOption] = _sheet.ships if choosing_goods else _sheet.options
	var locked: bool = choosing_goods or _detail != null
	var height: float = 90 if split else 106
	var gap: float = 18 if split else 24
	if area.size.y < 465:
		height = 80
		gap = 8
	var scroll: ScrollContainer = _scroll(parent, area, "Choices")
	var column: VBoxContainer = _column(scroll, gap)
	var chosen: Button
	for i: int in options.size():
		var option: MenuOption = options[i]
		var row: Button = _row(column, height, -1 if locked else i)
		var active: bool = option.value == _sheet.selected_ship if choosing_goods else i == _current
		if locked and not active and option.enabled:
			# 副栏点击只申请换选，选择权仍在原父流程。
			var parent_id: StringName = LedgerSpec.SHIPS if choosing_goods else _sheet.id
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			row.pressed.connect(
				func() -> void:
					_capture_scroll(scroll)
					_kept_top = true
					_ensure_visible = false
					_ensure_after_restore = false
					host.navigation.select_parent(parent_id, option.value)
			)
		_style(row, active, locked and active)
		if active:
			chosen = row
		_option(row, i, option, area.size.x, height, active and locked)
	scroll.size.y = RivetScroll.whole_rows(column, scroll.size.y)
	var restore_check: bool = _ensure_after_restore
	_ensure_after_restore = false
	if not locked:
		_list = scroll
		if _ensure_visible and chosen != null:
			scroll.ensure_control_visible.call_deferred(chosen)
		elif _pinned_bottom or _list_top > 0 or restore_check:
			scroll.scroll_vertical = _list_top
			_restore_list_scroll.call_deferred(
				scroll, chosen, _list_top, _pinned_bottom, restore_check
			)
		_ensure_visible = false
	elif _pinned_bottom or _list_top > 0 or restore_check:
		scroll.scroll_vertical = _list_top
		_restore_list_scroll.call_deferred(scroll, chosen, _list_top, _pinned_bottom, restore_check)
	elif chosen != null:
		scroll.ensure_control_visible.call_deferred(chosen)


func _restore_list_scroll(
	scroll: ScrollContainer,
	chosen: Control,
	target_top: int,
	pin_bottom: bool,
	ensure_in_view: bool
) -> void:
	if not is_instance_valid(scroll):
		return
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var max_scroll: int = maxi(0, roundi(bar.max_value - bar.page))
	scroll.scroll_vertical = max_scroll if pin_bottom else clampi(target_top, 0, max_scroll)
	if ensure_in_view and is_instance_valid(chosen):
		var top: float = float(scroll.scroll_vertical)
		var bottom: float = top + scroll.size.y
		var row_top: float = chosen.position.y
		var row_bottom: float = row_top + chosen.size.y
		if row_top < top - 0.5 or row_bottom > bottom + 0.5:
			scroll.ensure_control_visible(chosen)
	var rivets: RivetScroll = scroll.get_node_or_null(^"Rivets") as RivetScroll
	if rivets != null:
		rivets.refresh()


func _option(
	row: Button, index: int, option: MenuOption, width: float, height: float, bold: bool
) -> void:
	var id: int = option.value
	var texture: Texture2D
	var label: TextRef = option.label
	var icon_width: float = minf(70, height - 18)
	var reserve: float = 16
	match _sheet.id:
		BAG:
			var meta: Dictionary = (
				_bag.row_metadata[index] if index < _bag.row_metadata.size() else {}
			)
			texture = ItemBagView.picture_for(_art, meta, false)
			if texture == null:
				texture = ItemBagView.picture_for(_art, meta, true)
			if meta.get("equipped", false) == true:
				reserve = 112
				var pos: Rect2 = Rect2(width - reserve, 0, reserve - 20, height)
				var eq: Label = HdLedgerDetail.line(
					row,
					host.label(TextRef.ui("trade.equipped")),
					pos,
					CELL_FONT - 4,
					_k,
					true,
					TradeDeskView.GOOD
				)
				eq.name = "Equipped"
				eq.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		LedgerSpec.GOODS:
			texture = UiSkinHd.goods_icon(_art, id)
			label = _sheet.goods_names[id]
			reserve = 110
			var count: String = str(_sheet.quantities[id])
			var pos: Rect2 = Rect2(width - reserve, 0, reserve - 24, height)
			var qty: Label = HdLedgerDetail.line(row, count, pos, CELL_FONT, _k, true)
			qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		LedgerSpec.DISCOVERIES:
			texture = HdLedgerDetail.square(_art, id)
		LedgerSpec.MARKET:
			texture = UiSkinHd.icon(_art, "goods_category.%d" % id)
		_:
			var type: int = _sheet.ship_types.get(id, -1)
			var key: StringName = StringName("original:ship_type:%d:card" % type)
			texture = (
				_art.resolve(key, &"shared") as Texture2D
				if FacilityView.indexed(_art, key)
				else ShipArt.thumbnail(_art, type)
			)
			icon_width = minf(138, width * 0.29)
	var box: Rect2 = Rect2(32, 10, icon_width, height - 20)
	HdLedgerDetail.icon(row, texture, box, _k)
	var x: float = box.end.x + 16
	var words: String = host.label(label)
	var name_label: Label = HdLedgerDetail.line(
		row, words, Rect2(x, 0, width - x - reserve, height), CELL_FONT, _k, bold
	)
	name_label.name = "Name"
	row.tooltip_text = words


func _scroll(parent: Control, area: Rect2, node_name: String) -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = node_name
	parent.add_child(scroll)
	_place(scroll, area)
	var rivets: RivetScroll = RivetScroll.attach(scroll, _art)
	rivets.outset = 14 * _k
	return scroll


func _column(scroll: ScrollContainer, gap: float) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", roundi(gap * _k))
	scroll.add_child(box)
	return box


func _row(parent: Control, height: float, i: int) -> Button:
	var row: Button = Button.new()
	row.custom_minimum_size.y = roundf(height * _k)
	row.focus_mode = Control.FOCUS_NONE
	parent.add_child(row)
	if i >= 0:
		row.name = "Option%d" % i
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.set_meta(&"option", _sheet.options[i])
		row.disabled = not _sheet.options[i].enabled
		row.pressed.connect(_pick.bind(i))
		_rows.append(row)
	else:
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row


func _style(row: Button, selected: bool, locked: bool = false) -> void:
	var normal: StyleBox = _picked if selected else _plain
	row.add_theme_stylebox_override(&"normal", normal)
	row.add_theme_stylebox_override(&"hover", normal if selected or locked else _hover)
	row.add_theme_stylebox_override(&"pressed", _picked)


func _can_hover() -> bool:
	return visible and host.active


func _focus(index: int) -> void:
	if _current != index:
		_style(_rows[_current], false)
		_current = index
		_style(_rows[index], true)
		host.ui_sound.emit(&"move")
		if _sheet.id != LedgerSpec.ITEMS:
			_render()
		else:
			_note.text = host.label(_sheet.options[index].label)
			TextFit.refresh(_note)
	_ensure_visible = true
	_list.ensure_control_visible(_rows[index])


func _render() -> void:
	for child: Node in _right.get_children():
		_right.remove_child(child)
		child.queue_free()
	_reading = null
	if _bag != null:
		_render_bag()
		return
	if _sheet.options.is_empty():
		return
	var option: MenuOption = _sheet.options[_current]
	var panel: InfoPanelSpec = _detail as InfoPanelSpec
	if _sheet.id in [LedgerSpec.DISCOVERIES, LedgerSpec.GOODS]:
		var card: HdLedgerDetail = HdLedgerDetail.new(host, _right, _k)
		if _sheet.id == LedgerSpec.GOODS:
			card.advice(_sheet.goods_names[option.value], option.value, panel)
		else:
			card.discovery(option, panel, _discovery_action)
		_reading = card.scroll
		return
	var market: bool = _sheet.id == LedgerSpec.MARKET
	var lines: Array[LedgerSpec.Line] = []
	_note.text = ""
	if market:
		if _sheet.statement != null and option.value == _sheet.initial_focus:
			lines = _sheet.quotes
			_note.text = host.label(_sheet.statement).strip_edges()
	else:
		var uid: int = _sheet.selected_ship if _sheet.id == LedgerSpec.ITEMS else option.value
		var manifest: Array = _sheet.manifests.get(uid, [])
		lines.assign(manifest)
		_note.text = host.label(option.label)
	TextFit.refresh(_note)
	_table(lines, market)


func _render_bag() -> void:
	var card: HdLedgerDetail = HdLedgerDetail.new(host, _right, _k)
	var actions: ItemMenuSpec = _detail as ItemMenuSpec
	card.item(_bag, _current, actions)
	_reading = card.scroll
	if actions == null:
		return
	for i: int in actions.options.size():
		var option: MenuOption = actions.options[i]
		# 图 11 中“使用”在左，保留原菜单的回答值与默认焦点。
		var position_index: int = actions.options.size() - 1 - i
		var button: Button = card.action_button(option, position_index, actions.options.size())
		MenuFocus.follow_pointer(button, _can_hover, _focus_action.bind(i))
		button.pressed.connect(host.submit.bind(Choice.answer(option.value)))
		button.set_meta(&"option", option)
		_rows.append(button)
	_style_actions()


func _move_action(step: int) -> void:
	if _action < 0:
		return
	for i: int in range(1, _rows.size()):
		var index: int = posmod(_action + step * i, _rows.size())
		if not _rows[index].disabled:
			_focus_action(index)
			return


func _focus_action(index: int) -> void:
	if _action != index:
		_action = index
		_style_actions()
		host.ui_sound.emit(&"move")


func _style_actions() -> void:
	for i: int in _rows.size():
		HdWidgets.style_button(_rows[i], _art, &"primary" if i == _action else &"secondary", _k)


func _table(lines: Array[LedgerSpec.Line], market: bool) -> void:
	var extent: Vector2 = _right.size / _k
	var first: String = _word("ledger.asking" if market else "ledger.aboard")
	var second: String = _word("ledger.paying" if market else "ledger.pending")
	var title: String = _word("market.header.goods" if market else "fleet.cargo.goods")
	_cells(_right, extent.x, 76, title, first, second, true)
	_place(HdWidgets.rule(_right, _art, _k), Rect2(0, 80, extent.x, 4))
	if lines.is_empty():
		var key: String = "ledger.quote" if _note.text.is_empty() else "ledger.empty"
		var area: Rect2 = Rect2(0, 114, extent.x, 64)
		HdLedgerDetail.line(_right, _word(key), area, 30, _k, false, ParchmentSkin.MUTED)
		return
	var region: Rect2 = Rect2(0, 92, extent.x, extent.y - 92)
	_reading = _scroll(_right, region, "Table")
	var column: VBoxContainer = _column(_reading, 0)
	var height: float = clampf(floorf(region.size.y / lines.size()), 62, 86)
	var choose: bool = _sheet.id == LedgerSpec.ITEMS
	for index: int in lines.size():
		var item: LedgerSpec.Line = lines[index]
		var row: Button = _row(column, height, index if choose else -1)
		_style(row, choose and _current == index, not choose)
		var texture: Texture2D = (
			UiSkinHd.goods_icon(_art, item.goods_id)
			if item.icon_kind == &"goods"
			else UiSkinHd.texture(_art, LootDeskView.SUPPLY_ICONS[item.icon_kind])
		)
		var edge: float = minf(58, height - 10)
		HdLedgerDetail.icon(row, texture, Rect2(30, (height - edge) / 2, edge, edge), _k)
		var a: String = "—" if market and item.first < 0 else str(item.first)
		var b: String = (
			host.label(TextRef.ui("ledger.price", [item.second])) if market else str(item.second)
		)
		_cells(row, extent.x, height, host.label(item.label), a, b, false)
	_reading.size.y = RivetScroll.whole_rows(column, _reading.size.y)
	if choose:
		_list = _reading
		_list.ensure_control_visible.call_deferred(_rows[_current])


func _cells(
	parent: Control,
	width: float,
	height: float,
	title: String,
	first: String,
	second: String,
	header: bool
) -> void:
	var x: float = 28 if header else 104
	var label: Label = HdLedgerDetail.line(
		parent, title, Rect2(x, 0, width * 0.52 - x, height), CELL_FONT, _k, header
	)
	label.name = "Item"
	parent.tooltip_text = title
	var ink: Color = ParchmentSkin.MUTED if header else ParchmentSkin.INK
	var a: Rect2 = Rect2(width * 0.52, 0, width * 0.16, height)
	var b: Rect2 = Rect2(width * 0.70, 0, width * 0.30 - 18, height)
	var left: Label = HdLedgerDetail.line(parent, first, a, CELL_FONT, _k, header, ink)
	left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var right: Label = HdLedgerDetail.line(parent, second, b, CELL_FONT, _k, true, ink)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _hints(safe: Rect2) -> void:
	var hints: HdKeyHints = HdKeyHints.new()
	hints.follows_input = true
	hints.steady = true
	hints.min_width = 0
	add_child(hints)
	hints.set_art(_art)
	var cargo: bool = _sheet.id in [LedgerSpec.SHIPS, LedgerSpec.ITEMS]
	var action: String = _word("ledger.assign" if cargo else "ledger.read")
	if _sheet.id == LedgerSpec.DISCOVERIES:
		action = _word(_discovery_action)
	var keyboard: Array = []
	var pad: Array = []
	if _bag != null and _rows.is_empty():
		action = _word("hud.hint.close")
	elif _detail is ItemMenuSpec:
		action = _word("hud.hint.confirm" if _action >= 0 else "hud.hint.close")
		if _action >= 0:
			keyboard.append(["", "←→", _word("hud.hint.select")])
			pad.append(["", "←→", _word("hud.hint.select")])
	elif _detail == null:
		keyboard.append(["", "↑↓", _word("hud.hint.select")])
		pad.append(["", "↑↓", _word("hud.hint.select")])
	else:
		action = _word("hero_intro.continue" if _detail is InfoCardSpec else "hud.hint.close")
	var back: String = _word("common.back")
	(
		hints
		. show_hints(
			{
				&"mouse": [["mouse_right", _word("preferences.hint.right_click"), back]],
				&"keyboard": keyboard + [["enter", "Enter", action], ["esc", "Esc", back]],
				&"controller": pad + [["a", "A", action], ["b", "B", back]],
			}
		)
	)
	hints.fit(safe, _k)
