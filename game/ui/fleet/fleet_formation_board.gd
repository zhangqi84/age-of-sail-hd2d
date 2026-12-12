# A3 ⑩ 舰队人事·队形变更（定稿帧 17，用户 11-20 批准）：羊皮纸面板，标题写本题“选哪条船为 N 号舰？”，
# 左栏“待选”船卡（小线稿、船名），右栏“队形”1..n 号舰位（已排的写“N 号舰：船名”带小线稿，当前舰位金底金虚线，
# 其余棕虚线空位），焦点船卡右侧金箭头指向当前舰位；页脚“撤销上一条”木牌与“完成”金牌。
# 规则层照旧一问一答（FormationFlow，选项值为槽号）：点船卡回答该船；“撤销上一条”同取消（撤销最后一选）；
# “完成”回答 FormationFlow.DONE（剩下的船按原顺序补齐）。右键、Esc 交回 GameUi：已排时撤销上一条，
# 一艘没排时直接回上一级（RC-291）。只用鼠标能做完全部操作。
class_name FleetFormationBoard
extends UiScreen

## 1920 设计值（定稿帧 17 实测）：面板在画面里的位置，其余相对面板左上角。
const PANEL: Rect2 = Rect2(402, 105, 1152, 842)
const TITLE_RULE: float = 77.0
const FOOT_RULE: float = 704.0
const HEADER_Y: float = 92.0
const HEADER_HEIGHT: float = 52.0
const LIST: Rect2 = Rect2(56, 152, 380, 540)
const SLOTS: Rect2 = Rect2(546, 152, 552, 540)
const DIVIDER_X: float = 510.0
const ROW_HEIGHT: float = 94.0
const ROW_PITCH: float = 110.0
const ARROW: Vector2 = Vector2(60, 56)
const ARROW_X: float = 443.0
const THUMB: Vector2 = Vector2(92, 80)
const UNDO: Rect2 = Rect2(326, 729, 322, 84)
const DONE: Rect2 = Rect2(785, 729, 322, 84)
const TITLE_SIZE: int = 36
const HEADER_SIZE: int = 34
const NAME_SIZE: int = 32
const BUTTON_SIZE: int = 34
const PANEL_CUT: String = "fleet.panel.title"
## 定稿帧 17 取色：当前舰位暗金底、亮金虚线；空舰位棕虚线；已排舰位纸色底、深棕细边；
## 非焦点船卡与纸面同色、不画边（只有焦点卡是金底）。
const DASH_GOLD: Color = Color("feed9a")
const CURRENT_FILL: Color = Color("c29e55")
const PLACED_EDGE: Color = Color("9c8758")
const IDLE_HOVER: Color = Color(0.86, 0.78, 0.63, 0.45)
const DASH_BROWN: Color = Color("8a6a3e")
const DASH: float = 6.0
## 木牌上的字用奶油色（美术 11-21 建议，同定稿）。
const SECONDARY_INK: Color = Color("f0e2c4")
## 问“可以吗？”时面板压暗 33%（用户 11-21）。
const DIM: Color = Color(0.67, 0.67, 0.67)
## 确认卡离面板左沿、栏间竖线的最小空隙（主导 11-21：卡整张落在左栏内）。
const CARD_GAP: float = 16.0


## 舰位框：填色（已排、当前）加虚线边（当前金、空位棕）；已排的用实线卡面样式，不画虚线。
class SlotFrame:
	extends Panel

	var fill: Color = Color.TRANSPARENT
	var dash: Color = Color.TRANSPARENT
	var glow: bool = false
	var k: float = 1.0

	func _draw() -> void:
		if fill.a > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), fill)
		if dash.a <= 0.0:
			return
		var width: float = maxf(1.0, roundf(3.0 * k))
		var step: float = FleetFormationBoard.DASH * k
		var inset: float = width * 0.5
		if glow:
			# 定稿帧 17：当前舰位亮金虚线外一圈淡光晕（由外到内渐浓）。
			for ring: int in 3:
				var spread: float = (3 - ring) * 2.0 * k
				var halo: Color = Color(dash, 0.12 + 0.08 * ring)
				draw_rect(
					Rect2(Vector2.ONE * -spread, size + Vector2.ONE * spread * 2.0),
					halo,
					false,
					maxf(1.0, 2.0 * k)
				)
		var corners: Array[Vector2] = [
			Vector2(inset, inset),
			Vector2(size.x - inset, inset),
			Vector2(size.x - inset, size.y - inset),
			Vector2(inset, size.y - inset),
		]
		for side: int in 4:
			draw_dashed_line(corners[side], corners[(side + 1) % 4], dash, width, step)


var shell: FleetPanelShell = FleetPanelShell.new()
var _spec: FleetPanelSpec
var _art: ArtResolver
var _focus: int = 0
var _panel: PanelContainer
var _body: Control
var _cards: Array[Button] = []
var _slots: Array[Control] = []
var _arrow: TextureRect
var _undo: Button
var _done: Button
## 排完后问“可以吗？”（原版 219）：弹设施同款羊皮纸问句卡（用户 11-21 定），面板留在后面压暗、显示最终队形，
## 卡整张落在已清空的左栏内（card_area、card_place），不挡右栏、不出面板。
var _question: TextRef


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 只借外壳的顶栏标题（“港名－指令”），面板本身按帧 17 自己排。
	add_child(shell)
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
	if not menu is FleetPanelSpec or (menu as FleetPanelSpec).kind != FleetPanelSpec.FORMATION:
		return false
	_spec = menu as FleetPanelSpec
	_art = HdMenuLayout.art
	_question = null
	_focus = 0
	show()
	shell.title_bar(_spec.section)
	_rebuild()
	return true


## 选了船、撤销了一条都会马上来下一问（同一面板），先留着免得闪一下；一艘没排就取消是离开，收起。
func lingers(choice: Choice) -> bool:
	var stays: bool = not choice.cancelled or (_spec != null and not _spec.lineup.is_empty())
	if stays and host != null:
		# 作答时 GameUi 会给旧菜单面板拍子菜单快照，接着问“可以吗？”时快照留着、盖在面板右下（自查 11-21）；
		# 面板在场时用不着快照，撤掉。
		HdNumberGhost.release_port(host)
	return stays


## 排完最后一条后问“可以吗？”：面板留着，压暗垫在确认卡后面。
func keeps_for(kind: StringName) -> bool:
	return kind == &"confirm"


## 确认卡问“可以吗？”时由 ConfirmCardView 转来：面板转成最终队形（待选清空）并压暗，作答在卡上。
func ask(question: TextRef) -> bool:
	if not visible or _spec == null or question == null:
		return false
	if question.id != FormationFlow.message(219).id:
		return false
	_question = question
	_rebuild()
	return true


func asking() -> bool:
	return _question != null


## 舰位上要画的已排船：平时是已排的 1..k 号舰；问“可以吗？”时是最终队形——已排的后面接上待选各条
## （“完成”把剩下的按原顺序补齐；排完最后一条时待选只剩它），玩家确认的就是眼前这张表。
func final_lineup() -> Array[Dictionary]:
	var result: Array[Dictionary] = _spec.lineup.duplicate()
	if _question != null:
		result.append_array(_spec.rows)
	return result


func spec() -> FleetPanelSpec:
	return _spec


func cards() -> Array[Button]:
	return _cards


func slots() -> Array[Control]:
	return _slots


func undo_button() -> Button:
	return _undo


func done_button() -> Button:
	return _done


func handle_input(event: InputEvent) -> bool:
	if _spec == null or not visible or _question != null:
		return false
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_set_focus(clampi(_focus + (-1 if action == &"app_up" else 1), 0, _cards.size() - 1))
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		_pick(_focus)
		return true
	return false


func _k() -> float:
	return UiScale.factor / 1.5


func _rebuild() -> void:
	# RC-452（用户 12-05）：放不下就整屏等比缩小到放得下；先撤销上次缩放，排完（各出口）再按需缩。
	PanelFit.reset(self)
	_fit_when_ready.call_deferred()
	if not visible or _spec == null:
		return
	var k: float = _k()
	for child: Node in get_children():
		if child != shell:
			remove_child(child)
			child.queue_free()
	_cards.clear()
	_slots.clear()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	_panel = PanelContainer.new()
	_panel.name = "FormationPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override(&"panel", FleetPanelShell._paper(_art, k, PANEL_CUT))
	_panel.position = safe.position + PANEL.position * k
	_panel.size = PANEL.size * k
	_panel.custom_minimum_size = PANEL.size * k
	add_child(_panel)
	_body = Control.new()
	_body.name = "Body"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_body)
	_title(k)
	_headers(k)
	_list(k)
	_lineup(k)
	_footer(k)
	FleetPanelShell.thin_text(_body, k)
	# 定稿帧 17：标题与栏头是常规粗细（比正文粗一档），只有正文用细一档（主导 11-21 定，只改 17）。
	for bold: String in ["Heading", "WaitingHeader", "LineupHeader"]:
		var label: Label = _body.get_node_or_null(bold) as Label
		if label != null:
			label.remove_theme_font_override(&"font")
	if _question != null:
		_arrow.visible = false
		# 卡在场时页脚两钮保持原样（禁用样式字会看不见），只是不接点击、不拿焦点，随面板一起压暗。
		for button: Button in [_undo, _done]:
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.focus_mode = Control.FOCUS_NONE
		_panel.modulate = DIM
		return
	_set_focus(clampi(_focus, 0, maxi(0, _cards.size() - 1)))


func _title(k: float) -> void:
	# 问“可以吗？”时选船题（“第 N 号舰…”）已不适用，标题写指令名（队形变更）。
	var asking_title: bool = _question != null and _spec.heading != null
	var title: TextRef = _spec.heading if asking_title else _spec.title
	var heading: Label = HdWidgets.line(_body, host.label(title), TITLE_SIZE, ParchmentSkin.INK, k)
	heading.name = "Heading"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.position = Vector2(0, 14) * k
	heading.size = Vector2(PANEL.size.x, TITLE_RULE - 18) * k
	# 面板切图带标题线；缺图时代码补画。页脚线切图里没有（帧 17 按钮更高），一律代码画。
	if not HdWidgets.has_cut(_art, PANEL_CUT):
		_body.add_child(_rule(TITLE_RULE, k))
	var foot: ColorRect = _rule(FOOT_RULE, k)
	foot.name = "FootRule"
	_body.add_child(foot)
	var divider: ColorRect = ColorRect.new()
	divider.name = "Divider"
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.color = FleetPanelShell.RULE_COLOR
	var width: float = maxf(1.0, roundf(FleetPanelShell.RULE_WIDTH * k))
	divider.position = Vector2(DIVIDER_X * k - width * 0.5, TITLE_RULE * k)
	divider.size = Vector2(width, (FOOT_RULE - TITLE_RULE) * k)
	_body.add_child(divider)


func _rule(y: float, k: float) -> ColorRect:
	var line: ColorRect = ColorRect.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = FleetPanelShell.RULE_COLOR
	var width: float = maxf(1.0, roundf(FleetPanelShell.RULE_WIDTH * k))
	line.position = Vector2(FleetPanelShell.RULE_INSET * k, y * k - width * 0.5)
	line.size = Vector2((PANEL.size.x - FleetPanelShell.RULE_INSET * 2) * k, width)
	return line


func _headers(k: float) -> void:
	var pairs: Array = [
		[LIST, "fleet.formation.waiting", "WaitingHeader"],
		[SLOTS, "fleet.formation.lineup", "LineupHeader"],
	]
	for pair: Array in pairs:
		var area: Rect2 = pair[0]
		var key: String = pair[1]
		var label: Label = HdWidgets.line(
			_body, host.label(TextRef.ui(key)), HEADER_SIZE, ParchmentSkin.INK, k
		)
		label.name = pair[2]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position = Vector2(area.position.x, HEADER_Y) * k
		label.size = Vector2(area.size.x, HEADER_HEIGHT) * k


## 左栏待选船卡：小线稿、船名；焦点卡金底（同帧 18 选中样式），其余浅卡面。
func _list(k: float) -> void:
	var list: VBoxContainer = _column(LIST, "Waiting", k)
	# 问“可以吗？”时船都排进了右栏，待选清空。
	var waiting: int = 0 if _question != null else _spec.options.size()
	for index: int in waiting:
		var option: MenuOption = _spec.options[index]
		var data: Dictionary = _spec.row(index)
		var card: Button = Button.new()
		card.name = "Ship%d" % index
		card.focus_mode = Control.FOCUS_ALL
		card.custom_minimum_size = Vector2(LIST.size.x, ROW_HEIGHT) * k
		card.disabled = not option.enabled or _question != null
		_card_style(card, k, false)
		card.add_child(_ship_line(data, option.label, k, false))
		card.mouse_entered.connect(func() -> void: _set_focus(index))
		card.pressed.connect(func() -> void: _pick(index))
		list.add_child(card)
		_cards.append(card)
	_arrow = TextureRect.new()
	_arrow.name = "Arrow"
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 定稿帧 17 的金色立体箭头（fleet.arrow.pointer）；缺图时退回帧 19 的细箭头 fleet.arrow.right。
	var arrow_key: String = (
		"fleet.arrow.pointer"
		if HdWidgets.has_cut(_art, "fleet.arrow.pointer")
		else "fleet.arrow.right"
	)
	_arrow.texture = HdWidgets._texture(_art, arrow_key)
	_arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_arrow.size = ARROW * k
	_arrow.visible = _arrow.texture != null and not _cards.is_empty()
	_body.add_child(_arrow)


## 右栏 1..n 号舰位：已排写“N 号舰：船名”带小线稿；当前舰位金底金虚线；其余棕虚线空位。
func _lineup(k: float) -> void:
	var column: VBoxContainer = _column(SLOTS, "Lineup", k)
	var placed: Array[Dictionary] = final_lineup()
	var places: int = maxi(_spec.places, _spec.lineup.size() + _spec.options.size())
	for place: int in places:
		var frame: SlotFrame = SlotFrame.new()
		frame.name = "Slot%d" % place
		frame.k = k
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.custom_minimum_size = Vector2(SLOTS.size.x, ROW_HEIGHT) * k
		frame.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		if place < placed.size():
			var data: Dictionary = placed[place]
			var named: TextRef = TextRef.ui(
				"fleet.formation.slot_named",
				[place + 1, data.get("name", TextRef.ui("fleet.ship", [""]))]
			)
			var card: StyleBoxFlat = FleetPanelShell._flat(
				Color.TRANSPARENT, PLACED_EDGE, maxf(1.0, 2.0 * k), 3.0 * k
			)
			frame.add_theme_stylebox_override(&"panel", card)
			frame.add_child(_ship_line(data, named, k, true))
		else:
			var current: bool = place == _spec.lineup.size()
			frame.fill = CURRENT_FILL if current else Color.TRANSPARENT
			frame.dash = DASH_GOLD if current else DASH_BROWN
			frame.glow = current
			var label: TextRef = TextRef.ui("fleet.formation.slot", [place + 1])
			frame.add_child(_ship_line({}, label, k, true))
		column.add_child(frame)
		_slots.append(frame)


## 一栏（多于 5 行时整栏可滚、上下钉翻页铆扣，焦点行跟着滚进来）。
func _column(area: Rect2, name: String, k: float) -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	list.name = name
	var sep: int = roundi((ROW_PITCH - ROW_HEIGHT) * k)
	list.add_theme_constant_override(&"separation", sep)
	var rows: int = floori((area.size.y + ROW_PITCH - ROW_HEIGHT) / ROW_PITCH)
	var count: int = _spec.options.size() if name == "Waiting" else maxi(_spec.places, 1)
	if count <= rows:
		list.position = area.position * k
		list.size = area.size * k
		_body.add_child(list)
		return list
	# 放不下：长列表统一翻页铆扣（UI-15，用户 11-21 定），不出竖滚动条。同帧 19 积载的做法：少放一行、
	# 按整行高，上下各让出一条铆扣带，铆扣钉在带里正中，不压船卡与舰位框。
	# 高度按 VBox 实际排法算（行距取整后的像素），1280 档也正好放下整行，末行虚线框下沿不被截（主导 11-22）。
	var shown: int = maxi(1, rows - 1)
	# 行高按控件实际取整（1280 档 62.67 排成 63）。
	var row: float = ceilf(ROW_HEIGHT * k)
	var height: float = shown * row + (shown - 1) * sep
	var band: float = (area.size.y * k - height) * 0.5
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = name + "Scroll"
	scroll.follow_focus = true
	scroll.position = area.position * k + Vector2(0, band)
	scroll.size = Vector2(area.size.x * k, height)
	_body.add_child(scroll)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var rivets: RivetScroll = RivetScroll.attach(
		scroll, _art, false, shown * (ROW_HEIGHT * k + sep)
	)
	rivets.outset = band * 0.5
	return list


## 一行内容：船卡是线稿在左、船名在右；舰位是文字在左、线稿在右（定稿帧 17）。
func _ship_line(data: Dictionary, text: TextRef, k: float, slot: bool) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = (28 if slot else 14) * k
	box.offset_right = -18 * k
	box.add_theme_constant_override(&"separation", roundi(18 * k))
	var ship_type: int = data.get("ship_type", -1)
	var picture: TextureRect = null
	if ship_type >= 0:
		picture = _thumb(ship_type, k)
	if picture != null and not slot:
		box.add_child(picture)
	var label: Label = HdWidgets.line(box, host.label(text), NAME_SIZE, ParchmentSkin.INK, k)
	label.name = "Name"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	TextFit.apply(label, TextFit.Mode.SHRINK)
	if picture != null and slot:
		box.add_child(picture)
	return box


## 小线稿（同帧 18 船卡）；船头朝右，线稿原图朝左，水平翻转。
func _thumb(type_id: int, k: float) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.name = "Ship"
	rect.texture = ShipArt.thumbnail(_art, type_id)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = THUMB * k
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.flip_h = true
	ShipArt.fit(rect, THUMB * k)
	RosterBoard._ink(rect)
	return rect


## 页脚：“撤销上一条”深棕木牌（一艘没排时灰掉）、“完成”亮金牌。
func _footer(k: float) -> void:
	_undo = Button.new()
	_undo.name = "Undo"
	_undo.position = UNDO.position * k
	_undo.size = UNDO.size * k
	_undo.custom_minimum_size = UNDO.size * k
	ParchmentSkin.button(_undo, _art, "quiet", TextFit.font_size(BUTTON_SIZE, k))
	if HdWidgets.has_cut(_art, "fleet.secondary.normal"):
		FleetPanelShell._fleet_plate(_undo, _art, "secondary")
		for ink: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
			_undo.add_theme_color_override(ink, SECONDARY_INK)
		_undo.add_theme_color_override(&"font_focus_color", SECONDARY_INK)
	_undo.text = host.label(TextRef.ui("fleet.formation.undo"))
	_undo.disabled = _spec.lineup.is_empty()
	_undo.pressed.connect(_undo_last)
	_body.add_child(_undo)
	_done = Button.new()
	_done.name = "Done"
	_done.position = DONE.position * k
	_done.size = DONE.size * k
	_done.custom_minimum_size = DONE.size * k
	ParchmentSkin.button(_done, _art, "primary", TextFit.font_size(BUTTON_SIZE, k))
	FleetPanelShell._fleet_plate(_done, _art)
	_done.text = host.label(TextRef.ui("fleet.panel.done"))
	_done.pressed.connect(_finish)
	_body.add_child(_done)


func _set_focus(index: int) -> void:
	if index < 0 or index >= _cards.size():
		return
	_focus = index
	var k: float = _k()
	for at: int in _cards.size():
		_card_style(_cards[at], k, at == index)
	if is_inside_tree() and not _cards[index].has_focus():
		_cards[index].grab_focus()
	if is_instance_valid(_arrow):
		_arrow.position = Vector2(
			ARROW_X * k,
			(LIST.position.y + index * ROW_PITCH) * k + (ROW_HEIGHT - ARROW.y) * k * 0.5
		)


## 焦点卡金底（同帧 18 选中样式）；其余与纸面同色、不画边，悬停时略深一点。
static func _card_style(card: Button, k: float, focused: bool) -> void:
	if focused:
		FleetPanelShell.card_style(card, k, true)
		return
	var idle: StyleBoxFlat = FleetPanelShell._flat(
		Color.TRANSPARENT, Color.TRANSPARENT, 0.0, 3.0 * k
	)
	var hover: StyleBoxFlat = FleetPanelShell._flat(IDLE_HOVER, Color.TRANSPARENT, 0.0, 3.0 * k)
	for state: StringName in [&"normal", &"disabled"]:
		card.add_theme_stylebox_override(state, idle)
	for state: StringName in [&"hover", &"pressed", &"hover_pressed", &"focus"]:
		card.add_theme_stylebox_override(state, hover)


func _pick(index: int) -> void:
	if index < 0 or index >= _spec.options.size() or not _spec.options[index].enabled:
		return
	host.submit(Choice.answer(_spec.options[index].value))


func _undo_last() -> void:
	if _spec != null and not _spec.lineup.is_empty():
		host.cancel()


func _finish() -> void:
	host.submit(Choice.answer(FormationFlow.DONE))


## 确认卡可占的框：左栏内（左离面板左沿、右离栏间竖线各 CARD_GAP），高为左栏高。
func card_area(safe: Rect2) -> Rect2:
	var k: float = _k()
	var origin: Vector2 = safe.position + PANEL.position * k
	var left: float = origin.x + CARD_GAP * k
	var right: float = origin.x + (DIVIDER_X - CARD_GAP) * k
	return Rect2(left, origin.y + LIST.position.y * k, right - left, LIST.size.y * k)


## 确认卡左上角：在 card_area 里水平居中、竖直对着左栏中线；card 为卡大小，overhang 为火漆伸出卡顶的高度。
func card_place(card: Vector2, overhang: float, safe: Rect2) -> Vector2:
	var area: Rect2 = card_area(safe)
	var x: float = area.position.x + (area.size.x - card.x) * 0.5
	var middle: float = area.get_center().y
	var y: float = clampf(middle - card.y * 0.5, area.position.y + overhang, area.end.y - card.y)
	return Vector2(x, y)
