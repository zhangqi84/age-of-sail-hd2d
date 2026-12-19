# 验收：无（A2 城市 14 定稿帧；用户 2026-11-11 批准还原计划，DEC-MODERNIZE）
# 港内随身物：命令列左侧一块羊皮纸面板，左边实物小卡三列（名字写在卡下），右边大卡、名称、类别；
# 选中一件后（规则层的 item.action）右边加说明和“装备”“使用”“返回”。只接管港内 HD 的这两步，
# 回答原样交回：选卡回答槽位，装备 0、使用 1，返回是取消。海上由 HdLedgerView 逐槽显示，复用这里的道具图和说明。
# RC-427：卡格放不下时按长列表统一规则（UI-15）接翻页铆扣，整行停靠、不切半行；
# 滚轮一行、PageUp/PageDown 一页、Home/End（手柄 LT/RT）到首末，焦点移到看不见的行时跟着翻。
# 用户 11-30 看图：翻页铆扣与首末行贴在一起，上下要留空（不加滚动条，与长列表统一）：要翻页时卡片在格里
# 上下居中，格下原有的留白分到上下两边，铆扣、整行卡格仍在纸框里居中。
class_name ItemBagView
extends UiScreen

## 1920×1080 设计值：面板（右缘贴港内子菜单位，底边对齐命令列）、内边距、卡格、小卡、大卡、右栏宽。
const PANEL: Rect2 = Rect2(560, 370, 1000, 558)
const PAD: Vector2 = Vector2(40, 40)
const CELL: Vector2 = Vector2(176, 196)
const CARD: Vector2 = Vector2(132, 132)
const BIG: Vector2 = Vector2(200, 200)
## A2 城市 14：悬停卡片抬起的高度（1920 设计值，定稿没写幅度，主导 12-07 定 2～3 像素）与投影色。
const LIFT: float = 3.0
const SHADOW: Color = Color(0.16, 0.1, 0.04, 0.28)
const SIDE: float = 400.0
const COLUMNS: int = 3
const BUTTON: Vector2 = Vector2(150, 52)
## 底边说明行高（1920 像素）。
const FOOTER: float = 32.0
## 翻页时可视区下沿与下一行之间留的像素（见 _show_rows）。
const SEAM: float = 2.0

var _art: ArtResolver
var _pick: ItemMenuSpec
var _action: ItemMenuSpec
var _slot: int = -1
var _panel: Panel
var _cards: Array[Button] = []
## 同种道具合并成一张卡（主导 11-12）：每组是同一 item_id 的选项下标，按首次出现排序；只是显示，
## 点卡回答该组第一个槽。
var _groups: Array[Array] = []
var _big: TextureRect
var _name: Label
var _kind: Label
var _body: Label
var _buttons: HBoxContainer
## 卡格可视区（裁掉放不下的行）、卡格本身与翻页铆扣。
var _clip: Control
var _grid: GridContainer
var _pager: RivetPager
## 卡格要翻页：卡片在格里上下居中，让铆扣与首末行之间留空。
var _roomy: bool = false
## 上次排版用的界面倍率（RC-461）。
var _built_k: float = 0.0


func _init() -> void:
	name = "ItemBag"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


func _ready() -> void:
	UiScale.listen(_rescale)
	visibility_changed.connect(_rescale)


## RC-461（RCW-0256）：道具动作栏开着时改界面缩放，纸框留旧尺寸、内容按新倍率撑大被裁。显示中（或设置画面
## 盖过、回来重新显示时）倍率与上次排版不同，就按新倍率整块重排（选中的卡与动作栏照旧）。
func _rescale() -> void:
	if visible and _pick != null and is_instance_valid(_panel) and _built_k != UiScale.factor:
		_build()


## 只在港内 HD 且有道具卡切图时接管。
static func applies(art: ArtResolver) -> bool:
	return (
		HdMenuLayout.bottom_align
		and HdMenuLayout.anchor.has_area()
		and art != null
		and HdWidgets.has_cut(art, "parchment.item_card_s")
	)


func owns_hints() -> bool:
	return visible


func present(menu: MenuSpec) -> bool:
	_art = HdMenuLayout.art
	if not applies(_art) or not menu is ItemMenuSpec:
		return false
	if menu.id in [&"item.pick", PubWaitressFlow.GIFT_MENU]:
		_pick = menu as ItemMenuSpec
		if menu.initial_focus >= 0:
			_slot = menu.initial_focus
		_action = null
	elif menu.id == &"item.action" and _pick != null:
		_action = menu as ItemMenuSpec
	else:
		return false
	_build()
	show()
	return true


func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed(&"ui_cancel") or _right_click(event):
		host.cancel()
		return true
	if not _paged():
		return false
	if (
		GameInputActions.pressed(event, &"app_page_up")
		or GameInputActions.pressed(event, &"app_page_down")
	):
		_pager.page(-1 if GameInputActions.pressed(event, &"app_page_up") else 1)
		_focus_shown()
		return true
	if _pager.jump(event):
		_focus_shown()
		return true
	return false


## 滚轮在卡上时按钮会吞掉事件、到不了 handle_input，在这里先接：指针在纸框里就按行滚。
func _input(event: InputEvent) -> void:
	var wheel: InputEventMouseButton = event as InputEventMouseButton
	if wheel == null or not wheel.pressed or not visible or not _paged():
		return
	if wheel.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	if not _panel.get_global_rect().has_point(wheel.position):
		return
	_pager.step(-1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	get_viewport().set_input_as_handled()


func _paged() -> bool:
	return is_instance_valid(_pager) and _pager.overflowing()


func _right_click(event: InputEvent) -> bool:
	var click: InputEventMouseButton = event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT


func _build() -> void:
	# RC-452（用户 12-05）：放不下就整屏等比缩小到放得下；先撤销上次缩放，排完（各出口）再按需缩。
	PanelFit.reset(self)
	_fit.call_deferred()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_cards.clear()
	_roomy = false
	_built_k = UiScale.factor
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	_panel = Panel.new()
	_panel.name = "Paper"
	_panel.add_theme_stylebox_override(&"panel", HdPaper.panel(_art, k, Vector2.ZERO))
	_panel.size = PANEL.size * k
	_panel.position = Vector2(
		safe.end.x - (1920.0 - PANEL.end.x) * k, safe.end.y - (1080.0 - PANEL.end.y) * k
	)
	_panel.position -= _panel.size
	add_child(_panel)
	_title(k)
	_group_items()
	_cards_area(k)
	if _pick.options.is_empty():
		var empty: Label = HdWidgets.line(
			_panel, host.label(_pick.empty_text), 28, ParchmentSkin.MUTED, k
		)
		empty.position = PAD * k
	var rule: ColorRect = ColorRect.new()
	rule.color = Color(ParchmentSkin.MUTED, 0.5)
	rule.position = Vector2(PANEL.size.x - SIDE - 20.0, PAD.y) * k
	rule.size = Vector2(2.0 * k, (PANEL.size.y - PAD.y * 2.0) * k)
	_panel.add_child(rule)
	_side(k)
	var start: int = maxi(0, _group_of(_slot))
	if not _cards.is_empty():
		_pager.reveal(_row_of(mini(start, _cards.size() - 1)))
		if _action == null:
			_cards[mini(start, _cards.size() - 1)].grab_focus.call_deferred()
	if not _groups.is_empty():
		var first: int = _groups[mini(start, _groups.size() - 1)][0]
		_show_detail(first)


## RC-452：纸框贴右下、向上长，150% 时连卷轴标题顶进顶栏。可用区从顶栏下沿（留一道边距、再让出半个卷轴）算起，
## 放不下就整块等比缩小（以原中心缩、再收进可用区）。
func _fit() -> void:
	if not is_instance_valid(_panel) or not is_inside_tree():
		return
	var k: float = UiScale.factor / 1.5
	var viewport: Vector2 = get_viewport_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var area: Rect2 = PanelFit.bounds(viewport)
	var title: float = HdSubPanel.TITLE_HEIGHT * 0.5 * k
	var top: float = safe.position.y + (GameHud.TOP_BAR.end.y + PanelFit.MARGIN) * k + title
	area = Rect2(area.position.x, top, area.size.x, maxf(1.0, area.end.y - top))
	# RC-452（RC25 实拍 150%）：港内命令列（HUD 命令列、子菜单快照）按倍率向左长，纸框右缘压住它的图标；
	# 可用区右缘收到它们左缘。
	var columns: Array[Node] = get_tree().get_nodes_in_group(GameHud.COMMAND_GROUP)
	if host != null:
		columns.append(HdNumberGhost.port_ghost(host))
	for node: Node in columns:
		var column: Control = node as Control
		if column != null and column.is_visible_in_tree():
			var right: float = column.get_global_rect().position.x - PanelFit.MARGIN * k
			area.size.x = maxf(1.0, minf(area.end.x, right) - area.position.x)
	PanelFit.fit(self, Rect2(_panel.position, _panel.size), area)


## 卡格：放进裁切区，按整行分单元交给翻页铆扣（放得下时铆扣不显示，版面同原来）。
func _cards_area(k: float) -> void:
	var rows: int = ceili(float(_groups.size()) / COLUMNS)
	var room: float = (PANEL.size.y - PAD.y * 2.0 - FOOTER) * k
	# 放不下时上下各让出铆扣的位置（铆扣贴图高 × 1.5 档），卡格只在中间露整行。
	var rivet: float = FacilityScrollHint.SLOT_SIZE.y * 1.5 * k
	# 行高取整：GridContainer 按整像素排行，单元表也按整像素算，翻到后面的页才不会切掉卡片上沿。
	var pitch: float = _cell(k).y
	var overflow: bool = rows * pitch > room + 0.5
	# 裁切区落在整像素上：纸框在 1280 档是小数坐标，裁切下沿落在半个像素时下一行卡片上沿会漏出一条线。
	var top: float = roundf(_panel.position.y + PAD.y * k + (rivet if overflow else 0.0))
	top -= _panel.position.y
	var view: float = room - (rivet * 2.0 if overflow else 0.0)
	_roomy = overflow
	# 按设计行高放得下几行，可视区就至少给到几个整像素行（取整后 1280 档会差不到 1 像素少放一行）。
	var fit: int = floori((view + 0.5) / (CELL.y * k))
	view = maxf(view, fit * pitch)
	_clip = Control.new()
	_clip.name = "CardsClip"
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.position = Vector2(roundf(_panel.position.x + PAD.x * k) - _panel.position.x, top)
	_clip.size = Vector2(COLUMNS * _cell(k).x, view)
	_panel.add_child(_clip)
	_grid = GridContainer.new()
	_grid.name = "Cards"
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override(&"h_separation", 0)
	_grid.add_theme_constant_override(&"v_separation", 0)
	_clip.add_child(_grid)
	for group: Array in _groups:
		_grid.add_child(_card(group, k))
	for at: int in _cards.size():
		_cards[at].focus_entered.connect(_reveal_card.bind(at))
	_pager = RivetPager.make(_art, k)
	_panel.add_child(_pager)
	var middle: float = _clip.position.x + _clip.size.x * 0.5
	_pager.place(Vector2(middle, top - rivet * 0.5), Vector2(middle, top + view + rivet * 0.5))
	_pager.moved.connect(_show_rows)
	_pager.turned.connect(_focus_shown)
	var units: Array[Vector2] = []
	for row: int in rows:
		units.append(Vector2(row, row + 1) * pitch)
	_pager.set_units(units, view)


## 卡格停在整行上：上移到首个露出的行、可视区裁到最后一条整行。
func _show_rows() -> void:
	_grid.position.y = -roundf(_pager.offset())
	# 核图（1280 档）：下面还有一行时，可视区最后一行像素仍会透出下一行卡片的上沿；
	# 露出的行在卡名之下有留白，可视区下沿收进 SEAM 像素，与下一行隔开。
	var seam: float = (
		SEAM if _pager.last_shown() + 1 < ceili(float(_groups.size()) / COLUMNS) else 0.0
	)
	_clip.size.y = ceilf(_pager.shown_height()) - seam


func _cell(k: float) -> Vector2:
	return (CELL * k).ceil()


func _row_of(card: int) -> int:
	return floori(float(card) / COLUMNS)


func _reveal_card(card: int) -> void:
	if is_instance_valid(_pager):
		_pager.reveal(_row_of(card))


## 翻页后焦点落到露出的第一张（焦点已在露出的卡上就不动）。
func _focus_shown() -> void:
	var focus: Control = get_viewport().gui_get_focus_owner()
	var at: int = _cards.find(focus)
	if at >= 0 and _row_of(at) >= _pager.first and _row_of(at) <= _pager.last_shown():
		return
	var first: int = _pager.first * COLUMNS
	if _action == null and first < _cards.size() and not _cards[first].disabled:
		_cards[first].grab_focus()


func _title(k: float) -> void:
	var title: Label = Label.new()
	title.name = "Title"
	title.text = host.label(_pick.title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if HdWidgets.has_cut(_art, "panel.title_scroll"):
		title.add_theme_stylebox_override(&"normal", HdPaper.scroll(_art, k))
	ParchmentSkin.text(title, ParchmentSkin.INK, TextFit.font_size(HdSubPanel.TITLE_SIZE, k), true)
	# 主导 11-19（酒-12）：卷轴签宽度在进树、套上字体后才定，锚在面板中线、两侧同长，免得偏右。
	_panel.add_child(title)
	title.anchor_left = 0.5
	title.anchor_right = 0.5
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.offset_top = -HdSubPanel.TITLE_HEIGHT * 0.5 * k
	title.offset_bottom = HdSubPanel.TITLE_HEIGHT * 0.5 * k
	title.offset_left = 0.0
	title.offset_right = 0.0


func _card(group: Array, k: float) -> Control:
	var index: int = group[0]
	var option: MenuOption = _pick.options[index]
	var meta: Dictionary = _pick.row_metadata[index] if index < _pick.row_metadata.size() else {}
	var cell: VBoxContainer = VBoxContainer.new()
	cell.custom_minimum_size = _cell(k)
	cell.alignment = BoxContainer.ALIGNMENT_CENTER if _roomy else BoxContainer.ALIGNMENT_BEGIN
	cell.add_theme_constant_override(&"separation", roundi(6 * k))
	var card: Button = Button.new()
	card.name = "Card_%d" % option.value
	card.focus_mode = Control.FOCUS_ALL
	card.custom_minimum_size = CARD * k
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.expand_icon = true
	card.icon = _picture(meta, false)
	card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var paper: StyleBoxTexture = ParchmentSkin.box(_art, "item_card_s")
	paper.set_content_margin_all(14 * k)
	var chosen: StyleBox = paper
	if HdWidgets.has_cut(_art, "list.row.selected"):
		chosen = HdPaper.row(_art, "list.row.selected", k, 14.0)
		chosen.set_content_margin_all(14 * k)
	for state: StringName in [&"normal", &"disabled"]:
		card.add_theme_stylebox_override(state, paper)
	for state: StringName in [&"focus", &"pressed"]:
		card.add_theme_stylebox_override(state, chosen)
	for state: StringName in [&"hover", &"hover_pressed"]:
		card.add_theme_stylebox_override(state, _lifted(chosen, k))
	card.disabled = not option.enabled
	if _group_equipped(group):
		_attach_equipped_badge(card, k)
	_shadow(cell, card, k)
	if _action == null:
		card.focus_entered.connect(_show_detail.bind(index))
		MenuFocus.follow_pointer(card)
		card.pressed.connect(_pressed.bind(option.value))
	else:
		card.focus_mode = Control.FOCUS_NONE
		if _group_of(_slot) != _cards.size():
			card.pressed.connect(host.navigation.select_parent.bind(_pick.id, option.value))
	cell.add_child(card)
	_cards.append(card)
	var label: Label = HdWidgets.line(cell, _caption(index), 22, ParchmentSkin.INK, k)
	label.name = "Caption"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fit_caption(label, index, _cell(k).x - 8.0 * k)
	return cell


## A2 城市 14 悬停抬起：底框与图标一起上移 LIFT（只改绘制，不动布局）。
static func _lifted(chosen: StyleBox, k: float) -> StyleBox:
	var lifted: StyleBox = chosen.duplicate() as StyleBox
	var up: float = LIFT * k
	lifted.content_margin_top = chosen.content_margin_top - up
	lifted.content_margin_bottom = chosen.content_margin_bottom + up
	var framed: StyleBoxTexture = lifted as StyleBoxTexture
	if framed != null:
		framed.expand_margin_top = up
		framed.expand_margin_bottom = -up
	return lifted


## 悬停时卡下垫一层浅投影（画在格子里、卡之下），离开即撤。
static func _shadow(cell: Control, card: Button, k: float) -> void:
	cell.draw.connect(
		func() -> void:
			if card.is_hovered() and not card.disabled:
				var spot: Rect2 = Rect2(card.position + Vector2(2.0, 3.0) * k, card.size)
				cell.draw_rect(spot, SHADOW)
	)
	card.mouse_entered.connect(cell.queue_redraw)
	card.mouse_exited.connect(cell.queue_redraw)


## RC-460（RCW-0255）：长名“私掠许可书(E) ×1”比卡格宽，第三列被卡格裁切区截掉数量。标签宽固定为卡格宽：
## 先缩字号（不低于 TextFit 下限），仍放不下就截名字加省略号，数量“×N”始终完整；悬停给全名。
func _fit_caption(label: Label, index: int, width: float) -> void:
	var font: Font = label.get_theme_font(&"font")
	if font == null:
		return
	var base: int = label.get_theme_font_size(&"font_size")
	var name: String = host.label(_pick.options[index].label)
	var tail: String = _caption(index).substr(name.length())
	var lowest: int = maxi(1, floori(base * TextFit.shrink_floor(base)))
	var size: int = base
	while size > lowest and _text_width(font, label.text, size) > width:
		size -= 1
	label.add_theme_font_size_override(&"font_size", size)
	if _text_width(font, label.text, size) > width:
		label.tooltip_text = label.text
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		var cut: int = name.length()
		while cut > 1 and _text_width(font, name.left(cut) + "…" + tail, size) > width:
			cut -= 1
		label.text = name.left(cut) + "…" + tail
	label.clip_text = true
	label.custom_minimum_size.x = width
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


static func _text_width(font: Font, text: String, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _side(k: float) -> void:
	var side: VBoxContainer = VBoxContainer.new()
	side.name = "Detail"
	side.position = Vector2(PANEL.size.x - SIDE, PAD.y) * k
	side.custom_minimum_size = Vector2(SIDE - PAD.x, PANEL.size.y - PAD.y * 2.0 - FOOTER) * k
	side.size = side.custom_minimum_size
	side.add_theme_constant_override(&"separation", roundi(10 * k))
	_panel.add_child(side)
	_big = TextureRect.new()
	_big.name = "BigCard"
	_big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_big.custom_minimum_size = BIG * k
	_big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	side.add_child(_big)
	_name = HdWidgets.line(side, "", 30, ParchmentSkin.INK, k, true)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kind = HdWidgets.line(side, "", 22, ParchmentSkin.MUTED, k)
	_kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body = HdWidgets.line(side, "", 22, ParchmentSkin.INK, k)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_buttons = HBoxContainer.new()
	_buttons.name = "Actions"
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override(&"separation", roundi(16 * k))
	side.add_child(_buttons)
	_footer(k)
	if _action == null:
		return
	# 主导 11-12：不放深色钮——“装备／使用”写成纸面行（浅底金线框为选中），返回靠右键／取消键，写在底边。
	for option: MenuOption in _action.options:
		var button: Button = _row_button(
			option.label, option.enabled, _pressed.bind(option.value), k
		)
		button.name = "Action_%d" % option.value
		_buttons.add_child(button)
	for button: Node in _buttons.get_children():
		if not (button as Button).disabled:
			(button as Button).grab_focus.call_deferred()
			break
	_reasons(k)


## A2 城市 14：灰掉的动作在钮下写明原因（MenuOption.hint，规则层给的同一条拒绝文本）。
func _reasons(k: float) -> void:
	var lines: PackedStringArray = []
	for option: MenuOption in _action.options:
		if not option.enabled and not option.hint.is_empty():
			lines.append(host.label(option.hint[0]))
	if lines.is_empty():
		return
	var side: Control = _buttons.get_parent() as Control
	var why: Label = HdWidgets.line(side, "\n".join(lines), 20, ParchmentSkin.INK, k)
	why.name = "DisabledReason"
	why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 紧跟在动作钮下；与底边操作说明之间至少空一行。
	var gap: Control = Control.new()
	gap.name = "DisabledReasonGap"
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size.y = why.get_line_height()
	side.add_child(gap)
	# 右栏高度是定的：大卡让出原因与空行的高度，说明长到三行时原因也不出纸面。
	var spacing: float = side.get_theme_constant(&"separation")
	var room: float = why.get_line_height() * (lines.size() + 1) + spacing * 2.0
	_big.custom_minimum_size = BIG * k - Vector2.ONE * room


func _row_button(label: TextRef, enabled: bool, action: Callable, k: float) -> Button:
	var hover: StyleBox = HdPaper.row(_art, "list.row.hover", k, 0.0)
	var button: Button = Button.new()
	button.text = host.label(label)
	button.disabled = not enabled
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = BUTTON * k
	for state: StringName in [&"normal", &"disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	for state: StringName in [&"hover", &"focus", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, hover)
	for ink: StringName in [
		&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"
	]:
		button.add_theme_color_override(ink, ParchmentSkin.INK)
	button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
	button.add_theme_font_override(&"font", UiSkinHd.font(true))
	button.add_theme_font_size_override(&"font_size", TextFit.font_size(26, k))
	MenuFocus.follow_pointer(button)
	button.pressed.connect(action)
	return button


## 送礼模式（A3 酒-12）：只挑卡、不进动作步骤；点卡即送（之后是确认卡），返回靠右键／取消键，
## 都写在面板底边说明里（主导 11-19：不放裸字钮）。
func _gift() -> bool:
	return _pick != null and _pick.id == PubWaitressFlow.GIFT_MENU


## 纸面操作说明随输入设备、卡片分页与动作栏切换。
func _footer(k: float) -> void:
	var line: Label = Label.new()
	line.name = "Footer"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HdKeyHints.paper_footer(
		host,
		line,
		host.label(_verb()),
		_paged() and _action == null,
		"↑↓←→" if _action == null else "←→"
	)
	ParchmentSkin.text(line, ParchmentSkin.MUTED, TextFit.font_size(20, k))
	line.size = Vector2(PANEL.size.x, FOOTER) * k
	line.position = Vector2(0.0, PANEL.size.y - FOOTER - 12.0) * k
	if _gift():
		# 主导 11-19：送礼面板的说明收进面板内留白，不压下边框。
		line.position.y = (PANEL.size.y - FOOTER - PAD.y) * k
	_panel.add_child(line)


func _verb() -> TextRef:
	if _gift():
		return TextRef.ui("pub.waitress.gift_give")
	return TextRef.ui("hud.hint.confirm" if _action != null else "hud.hint.select")


func _show_detail(index: int) -> void:
	if index < 0 or index >= _pick.options.size() or not is_instance_valid(_name):
		return
	var meta: Dictionary = _pick.row_metadata[index] if index < _pick.row_metadata.size() else {}
	_big.texture = _picture(meta, true)
	_name.text = _caption(index)
	var cells: Array = _pick.cells[index] if index < _pick.cells.size() else []
	var kind: Object = cells[1] if cells.size() > 1 and cells[1] is TextRef else null
	var kind_parts: Array[String] = []
	if kind != null:
		kind_parts.append(host.label(kind as TextRef).strip_edges())
	var group_at: int = _group_of(_pick.options[index].value)
	var equipped: bool = (
		meta.get("equipped", false) == true
		if _action != null and _pick.options[index].value == _slot
		else (group_at >= 0 and _group_equipped(_groups[group_at]))
	)
	if equipped:
		kind_parts.append(host.label(TextRef.ui("trade.equipped")).strip_edges())
	var grade_raw: Variant = meta.get("grade")
	if grade_raw is TextRef:
		var grade_ref: TextRef = grade_raw
		var grade_text: String = host.label(grade_ref).strip_edges()
		if not grade_text.is_empty():
			kind_parts.append(grade_text)
	_kind.text = " · ".join(kind_parts)
	_body.text = _description(meta)
	if _action != null and _pick.options[index].value == _slot:
		for field: Dictionary in _action.fields:
			var label: TextRef = field.get("label")
			if label != null and label.id == &"ui:item.description":
				var value: TextRef = field.get("value")
				_body.text = host.label(value).strip_edges()


func _group_equipped(group: Array) -> bool:
	for idx: int in group:
		if idx >= 0 and idx < _pick.row_metadata.size():
			if _pick.row_metadata[idx].get("equipped", false) == true:
				return true
	return false


## UX-012：已佩戴武器/防具在卡片右上挂与道具店同款“佩戴中”绿签，避免误认国别后缀“(E)”。
func _attach_equipped_badge(card: Button, k: float) -> void:
	var badge: PanelContainer = PanelContainer.new()
	badge.name = "EquippedBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = TradeDeskView.GOOD
	style.set_corner_radius_all(roundi(4 * k))
	style.content_margin_left = 6 * k
	style.content_margin_right = 6 * k
	style.content_margin_top = 2 * k
	style.content_margin_bottom = 2 * k
	badge.add_theme_stylebox_override(&"panel", style)
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge.offset_top = 6 * k
	badge.offset_right = -6 * k
	var text: Label = Label.new()
	text.name = "EquippedLabel"
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.text = host.label(TextRef.ui("trade.equipped"))
	text.add_theme_font_override(&"font", UiSkinHd.font(true))
	text.add_theme_font_size_override(&"font_size", TextFit.font_size(16, k))
	text.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	badge.add_child(text)
	card.add_child(badge)


## 挑卡时右栏也写说明（主导 11-12：缺说明是信息缺失）：现代改写键优先，否则原版 ITEM.MES 描述。
func _description(meta: Dictionary) -> String:
	var key: String = meta.get("desc_key", "")
	if (
		not key.is_empty()
		and host.text_service != null
		and host.text_service.has(StringName("ui:" + key))
	):
		return host.label(TextRef.ui(key)).strip_edges()
	var original: Variant = meta.get("desc")
	if original is TextRef:
		var ref: TextRef = original
		return host.label(ref).strip_edges()
	return ""


func _pressed(value: int) -> void:
	if _action == null:
		_slot = value
	host.submit(Choice.answer(value))


## 按 item_id 分组（没有 item_id 的行各自成组），保持首次出现的顺序。
func _group_items() -> void:
	_groups.clear()
	var seen: Dictionary = {}
	for index: int in _pick.options.size():
		var meta: Dictionary = (
			_pick.row_metadata[index] if index < _pick.row_metadata.size() else {}
		)
		var key: String = (
			"id:%s" % str(meta["item_id"]) if meta.has("item_id") else "row:%d" % index
		)
		if seen.has(key):
			var at: int = seen[key]
			_groups[at].append(index)
		else:
			seen[key] = _groups.size()
			_groups.append([index])


## 槽位所在的组（卡片下标）；找不到时 -1。
func _group_of(slot: int) -> int:
	for at: int in _groups.size():
		for index: int in _groups[at]:
			if _pick.options[index].value == slot:
				return at
	return -1


## 名称加数量“×N”（同种合并后的件数）。
func _caption(index: int) -> String:
	var count: int = 1
	for group: Array in _groups:
		if group.has(index):
			count = group.size()
	return "%s ×%d" % [host.label(_pick.options[index].label), count]


## 先查道具专属图，再查 image_selector 共用图（同交易柜台）；大卡、小卡各一张。
func _picture(meta: Dictionary, big: bool) -> Texture2D:
	return picture_for(_art, meta, big)


static func picture_for(art: ArtResolver, meta: Dictionary, big: bool) -> Texture2D:
	var size: String = "" if big else ":small"
	var keys: Array[String] = []
	if meta.has("item_id"):
		var id: int = meta["item_id"]
		keys.append("item.id_%d" % id)
	if meta.has("image_selector"):
		var selector: int = meta["image_selector"]
		keys.append("item.sel_%d" % selector)
	for key: String in keys:
		var resource: StringName = StringName("ui:hd2d." + key + size)
		if FacilityView.indexed(art, resource):
			return art.resolve(resource, &"shared") as Texture2D
	return null
