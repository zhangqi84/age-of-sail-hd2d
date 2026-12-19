# 羊皮纸档案（用户 2026-11-05 定版式 B，效果图 local/menu-audit/info/b_*）：接管人物、舰船、
# 势力状况。舰队、积载、主公与海战只读页由 HdDossierPages 排版，作答仍经 GameUi 交回规则层。
# 坐标按 1920×1080 效果图。
class_name InfoDossierView
extends UiScreen

const PERSON: StringName = &"fleet.information.person"
const SHIP: StringName = &"fleet.information.ship"
const LORD: StringName = &"fleet.information.lord"
const POWER: StringName = &"palace.power"
const PORTS: StringName = &"palace.power.ports"
const SKILL_LABEL: StringName = &"dos-zh:MESSAGE.DAT:byte:0000669F"
## 原版两行都写“经验”，靠紧跟在等级下面分辨；数值表里要写明。
const EXP_CAPTIONS: Dictionary[StringName, String] = {
	&"nav_exp": "info.nav_exp", &"battle_exp": "info.battle_exp"
}
const CARD: Rect2 = Rect2(880, 120, 1000, 800)
const BOARD: Rect2 = Rect2(16, 136, 1058, 700)
const CARD_BACK: Rect2 = Rect2(1672, 812, 136, 48)
const LEFT_COLUMN: Vector2 = Vector2(950, 1350)
const RIGHT_COLUMN: Vector2 = Vector2(1420, 1810)
const FACE: Rect2 = Rect2(950, 190, 220, 250)
const SHIP_CARD: Rect2 = Rect2(950, 190, 400, 225)
const ROW_SIZE: int = 30
const SUB_SIZE: int = 28
const TITLE_SIZE: int = 44
## 势力状况的地域列和港口表。
const REGION_ROW: Rect2 = Rect2(80, 280, 220, 50)
const REGION_PITCH: float = 56.0
const TABLE: Rect2 = Rect2(346, 288, 660, 420)
const TABLE_ROW: float = 60.0
## 表格四列的右缘（第一列靠左）。
const TABLE_RIGHTS: Array[float] = [0.0, 370.0, 505.0, 640.0]
## A3 ⑥ 王-05（定稿帧 03）：势力板挪到命令列右边的子面板区（整块右移），地域行尾写港数，表下一行写收益。
const POWER_SHIFT: float = 392.0
## 港数写在地域行里靠右（行宽 220，地域名靠左），不越过表格左缘 346。
const REGION_COUNT: Rect2 = Rect2(120, 0, 84, 50)
const REGION_PAD: float = 16.0
const INCOME: Rect2 = Rect2(346, 716, 500, 52)
const EMPTY: Color = Color8(150, 50, 36)
## RC-139：原版文字色号在羊皮纸上的换法。原版颜色 2（主公情报里关系低于 100 的国家）在深色底上是红字，
## 羊皮纸上换成看得清的红褐色，整行（标签、点线、数值）一起染；表外色号照常墨色。
const INKS: Dictionary[int, Color] = {2: EMPTY}
const ROW_KEYS: Dictionary[StringName, int] = {&"app_up": -1, &"app_down": 1}
## 港口多时键盘、手柄翻表格，一次三行。
const SCROLL_KEYS: Dictionary[StringName, int] = {
	&"app_left": -3, &"app_right": 3, &"app_page_up": -3, &"app_page_down": 3
}

## 宿主即将打开的菜单要陪着命令列快照（menu_requested 在 _begin 之前发）：势力板（定稿帧 03）、
## 子面板区信息卡（定稿帧 07 会-07：根菜单停在“国家情报”）。见 HdNumberGhost.keep_for。
var keeps_ghost: bool = false

var _menu: MenuSpec
var _art: ArtResolver
var _k: float = 1.0
var _board: Control
var _table: ScrollContainer
var _page: int = 0
var _region: int = 0
var _regions: Array[Button] = []
var _dialogue_alpha: float = -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(_rebuild)
	if host != null:
		host.menu_requested.connect(
			func(menu: MenuSpec) -> void: keeps_ghost = HdNumberGhost.beside_menu(menu)
		)
	hide()


func present(menu: MenuSpec) -> bool:
	if HdMenuLayout.art == null:
		return false
	if menu.id == PORTS and _menu is PowerBoardSpec:
		# 这一地域的港口已列在窗里，规则层的逐页只读表不用再画一遍。
		show()
		_answer_page.call_deferred()
		return true
	if not (
		menu.id in [PERSON, SHIP] and menu is InfoPanelSpec
		or menu is PowerBoardSpec
		or HdDossierPages.accepts(menu)
	):
		return false
	_page = 0
	_menu = menu
	_art = HdMenuLayout.art
	show()
	_rebuild()
	return true


## A3 ⑥ 王-05（主导 11-16）：看势力板时藏起设施对白框（同签文卡），板下不重复占屏。
func covers_dialogue() -> bool:
	return _menu is PowerBoardSpec


## 当前是势力板（提示条按定稿帧 03 写“换地域／翻页／收起”）。
func showing_power() -> bool:
	return visible and _menu is PowerBoardSpec


func _notification(what: int) -> void:
	if what != NOTIFICATION_VISIBILITY_CHANGED or host == null:
		return
	var view: FacilityView = host.facility_view
	if not is_instance_valid(view) or not is_instance_valid(view.dialogue):
		return
	if is_visible_in_tree() and covers_dialogue():
		if _dialogue_alpha < 0.0:
			_dialogue_alpha = view.dialogue.modulate.a
		view.dialogue.modulate.a = 0.0
	elif not is_visible_in_tree() and _dialogue_alpha >= 0.0:
		view.dialogue.modulate.a = _dialogue_alpha
		_dialogue_alpha = -1.0


func owns_hints() -> bool:
	return visible and (_board is HdDossierPages or _menu is InfoPanelSpec)


func turn_page(delta: int) -> void:
	var pages: HdDossierPages = _board as HdDossierPages
	if not visible or pages == null:
		return
	var target: int = clampi(_page + delta, 0, pages.page_count - 1)
	if target != _page:
		_page = target
		_rebuild()


func _turn_input(event: InputEvent) -> bool:
	if _menu is InfoPanelSpec and (_menu as InfoPanelSpec).can_switch:
		for action: StringName in ROW_KEYS:
			if GameInputActions.pressed(event, action, true):
				host.submit(
					Choice.answer(
						InfoPanelSpec.PREVIOUS if ROW_KEYS[action] < 0 else InfoPanelSpec.NEXT
					)
				)
				return true
	if _board is HdDossierPages:
		for key: StringName in SCROLL_KEYS:
			if GameInputActions.pressed(event, key, true):
				turn_page(signi(SCROLL_KEYS[key]))
				return true
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if (
			mouse != null
			and mouse.pressed
			and mouse.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
		):
			turn_page(-1 if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			return true
	return false


func handle_input(event: InputEvent) -> bool:
	if _turn_input(event):
		return true
	if not _menu is PowerBoardSpec:
		if GameInputActions.pressed(event, &"app_confirm"):
			_back()
			return true
		return false
	for action: StringName in ROW_KEYS:
		if GameInputActions.pressed(event, action, true):
			_pick(wrapi(_region + ROW_KEYS[action], 0, _regions.size()))
			return true
	for action: StringName in SCROLL_KEYS:
		if GameInputActions.pressed(event, action, true):
			_table.scroll_vertical += roundi(SCROLL_KEYS[action] * TABLE_ROW * _k)
			return true
	# A3 ⑥ 王-05 一屏：收益已在表下，确认键不再进原版逐页表与收益句；只有返回（国王说 454）退出。
	return GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton


func _answer_page() -> void:
	host.submit(Choice.cancel())
	show()


func _back() -> void:
	if visible and host.active:
		_region = 0
		_menu = null
		host.cancel()


## 点地域只换右表（一屏势力板，收益已写在表下）。
func _choose(region: int) -> void:
	if visible and host.active:
		_pick(region)


func _rebuild() -> void:
	# RC-452（用户 12-05）：放不下就整屏等比缩小到放得下；先撤销上次缩放，排完（各出口）再按需缩。
	PanelFit.reset(self)
	if not visible or _menu == null:
		return
	if is_instance_valid(_board):
		remove_child(_board)
		_board.queue_free()
	if HdDossierPages.accepts(_menu):
		var pages: HdDossierPages = HdDossierPages.new()
		_board = pages
		add_child(_board)
		pages.build(self, _menu, _page)
		return
	_fit_when_ready.call_deferred()
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	var facility: FacilityView = host.facility_view
	if is_instance_valid(facility) and facility.visible:
		_k = facility.layout_scale() / 1.5
		_board.position = facility.design_area().position
	else:
		var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
		_k = UiScale.factor / 1.5
		_board.position = Vector2(safe.end.x - 1920.0 * _k, safe.position.y)
	_regions.clear()
	_table = null
	if _menu is PowerBoardSpec:
		_build_power(_menu as PowerBoardSpec)
	else:
		_build_card(_menu as InfoPanelSpec)


func _build_card(spec: InfoPanelSpec) -> void:
	_panel(CARD)
	var fields: Dictionary[StringName, Array] = {}
	for field: Dictionary in spec.fields:
		var key: StringName = field.get("key", &"")
		if not fields.has(key):
			fields[key] = []
		fields[key].append(field)
	match spec.id:
		PERSON:
			_person(spec, fields)
		SHIP:
			_ship(spec, fields)
	_back_button(CARD_BACK)
	var switch_key: String = "goal.switch_person" if spec.id == PERSON else "goal.switch_ship"
	var hints: HdKeyHints = HdKeyHints.detail(host, _art, switch_key if spec.can_switch else "")
	_board.add_child(hints)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	safe.position -= _board.position
	hints.fit(safe, _k)


func _person(spec: InfoPanelSpec, fields: Dictionary[StringName, Array]) -> void:
	var nation: int = PortraitIds.nation(spec.person, Callable())
	_picture(_resolved(PortraitIds.person(spec.person, nation)), FACE, true)
	var facts: Array[String] = []
	for key: StringName in [&"age", &"nation", &"post"]:
		facts.append_array(_values(fields, key))
	for field: Dictionary in _of(fields, &"rank"):
		# 没有爵位时原版写“没有”，头部单写这两个字看不出是什么，不写。
		if field.get("titled", false):
			facts.append(_plain(field))
	var lines: Array[String] = [" · ".join(facts)]
	lines.append_array(_texts(fields, &"ship"))
	var skills: Array[String] = []
	for field: Dictionary in _of(fields, &"skill"):
		if field.get("active", true):
			skills.append(_plain(field))
	if not skills.is_empty():
		lines.append(host.label(TextRef.of(SKILL_LABEL)) + "  " + " · ".join(skills))
	_heading(spec, FACE, lines)
	_rule(Rect2(950, 470, 860, 1))
	var abilities: Array[Dictionary] = []
	for key: StringName in fields:
		if key in InformationProjection.ABILITIES:
			abilities.append_array(_of(fields, key))
	var career: Array[Dictionary] = []
	for key: StringName in [&"nav_level", &"nav_exp", &"battle_level", &"battle_exp", &"wage"]:
		for field: Dictionary in _of(fields, key):
			career.append(field)
	_rows(abilities, LEFT_COLUMN, 496.0, 50.0)
	_rows(career, RIGHT_COLUMN, 496.0, 50.0)


func _ship(spec: InfoPanelSpec, fields: Dictionary[StringName, Array]) -> void:
	_picture(_resolved(spec.picture), SHIP_CARD, false)
	var lines: Array[String] = _texts(fields, &"type")
	lines.append_array(_texts(fields, &"captain"))
	var motion: Array[String] = _texts(fields, &"speed")
	motion.append_array(_texts(fields, &"load_percent"))
	lines.append(" · ".join(motion))
	_heading(spec, SHIP_CARD, lines)
	_rule(Rect2(950, 442, 860, 1))
	var left: Array[Dictionary] = []
	for index: int in InformationText.SHIP_LABELS.size():
		left.append_array(_of(fields, StringName("stat_%d" % index)))
	left.append_array(_of(fields, &"minimum_crew"))
	var right: Array[Dictionary] = []
	for key: StringName in [&"supply", &"crew_roles", &"cannon_type", &"cannons"]:
		right.append_array(_of(fields, key))
	_rows(left, LEFT_COLUMN, 460.0, 46.0)
	_rows(right, RIGHT_COLUMN, 460.0, 46.0)


## 图右侧的名字和说明行；技能多时自动换行，下面的行顺延。
func _heading(spec: InfoPanelSpec, picture: Rect2, lines: Array[String]) -> void:
	var x: float = picture.end.x + 30.0
	var width: float = CARD.end.x - 70.0 - x
	_label(host.label(spec.title), Rect2(x, 196, width, 60), ParchmentSkin.INK, TITLE_SIZE, true)
	var y: float = 262.0
	for line: String in lines:
		if line.is_empty():
			continue
		var label: Label = _label(line, Rect2(x, y, width, 44), ParchmentSkin.MUTED, SUB_SIZE)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		y += 50.0 if _width(label) <= width * _k else 88.0


func _build_power(spec: PowerBoardSpec) -> void:
	_board.position.x += POWER_SHIFT * _k
	_panel(BOARD)
	var center: int = HORIZONTAL_ALIGNMENT_CENTER
	var title: String = host.label(spec.title)
	_label(
		title,
		Rect2(BOARD.position.x, 146, BOARD.size.x, 56),
		ParchmentSkin.INK,
		SUB_SIZE,
		true,
		center
	)
	var summary: String = host.label(TextRef.ui("palace.power.total", [_port_total(spec)]))
	_label(summary, Rect2(86, 204, 600, 50), ParchmentSkin.INK, SUB_SIZE, true)
	_rule(Rect2(84, 260, 924, 1))
	for index: int in spec.options.size():
		var row: Rect2 = REGION_ROW
		row.position.y += index * REGION_PITCH
		var button: Button = Button.new()
		button.text = host.label(spec.options[index].label)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		_put(button, row)
		_board.add_child(button)
		button.mouse_entered.connect(_pick.bind(index))
		button.pressed.connect(_choose.bind(index))
		_regions.append(button)
		var count: int = _region_count(spec, index)
		var tail: Label = _label(
			host.label(TextRef.ui("palace.power.count", [count])),
			Rect2(row.position + REGION_COUNT.position, REGION_COUNT.size),
			ParchmentSkin.MUTED,
			SUB_SIZE - 2,
			false,
			HORIZONTAL_ALIGNMENT_RIGHT
		)
		tail.name = "RegionCount%d" % index
	_region = clampi(_region, 0, maxi(0, _regions.size() - 1))
	_pick(_region)
	# 定稿帧 03：板内不放“返回”，靠提示条“B 收起”（右键、Esc 同样收起）。


func _pick(region: int) -> void:
	_region = region
	var spec: PowerBoardSpec = _menu as PowerBoardSpec
	for index: int in _regions.size():
		_dress_region(_regions[index], index == region)
		if _region_count(spec, index) == 0 and index != region:
			# 定稿帧 03：本国在该地域没有港，行字淡墨。
			_regions[index].add_theme_color_override(&"font_color", ParchmentSkin.OFF)
		# 港数一列右对齐；选中行在金底上用深墨，不被高亮条吃掉。
		var count: Label = _board.get_node_or_null("RegionCount%d" % index) as Label
		if count != null:
			count.add_theme_color_override(
				&"font_color", ParchmentSkin.INK if index == region else ParchmentSkin.MUTED
			)
	if is_instance_valid(_table):
		_board.remove_child(_table)
		_table.queue_free()
	_table = ScrollContainer.new()
	_table.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_put(_table, TABLE)
	_board.add_child(_table)
	RivetScroll.attach(_table, null)  # 翻页铆扣（UI-15，用户 11-21 再定）。
	var sheet: Control = Control.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_PASS
	_table.add_child(sheet)
	var header: PackedStringArray = host.label(spec.header).split(" ", false)
	for column: int in mini(header.size(), TABLE_RIGHTS.size()):
		_cell(sheet, header[column], column, 0.0, ParchmentSkin.MUTED, SUB_SIZE - 2)
	var rows: Array = spec.regions[region] if region < spec.regions.size() else []
	for index: int in rows.size():
		var cells: Array = rows[index]
		var top: float = TABLE_ROW * (index + 1)
		_cell(sheet, _port_name(cells[0]), 0, top, ParchmentSkin.INK)
		_cell(sheet, "%d%%" % cells[1], 1, top, ParchmentSkin.INK)
		_cell(sheet, str(cells[2]), 2, top, ParchmentSkin.INK)
		_cell(sheet, str(cells[3]), 3, top, ParchmentSkin.INK)
	sheet.custom_minimum_size = Vector2(0, TABLE_ROW * (rows.size() + 1) * _k)
	_income(spec, region)


## 表下说明栏：这一地域的贸易收益、航路中断，或这一带没有本国的港口（PowerBoardSpec.incomes）。
func _income(spec: PowerBoardSpec, region: int) -> void:
	var old: Node = _board.find_child("PowerIncome", false, false)
	if old != null:
		_board.remove_child(old)
		old.queue_free()
	var value: int = (
		spec.incomes[region] if region < spec.incomes.size() else PowerBoardSpec.NO_PORTS
	)
	var ref: TextRef = TextRef.ui("palace.power.income", [value])
	if value == PowerBoardSpec.NO_PORTS:
		ref = TextRef.ui("palace.power.none")
	elif value < 0:
		ref = TextRef.ui("palace.power.broken")
	var line: Label = _label(host.label(ref), INCOME, ParchmentSkin.INK, SUB_SIZE, true)
	line.name = "PowerIncome"


func _region_count(spec: PowerBoardSpec, region: int) -> int:
	return spec.regions[region].size() if region < spec.regions.size() else 0


## 本国港总数：规则层 883 句的参数（原版普通港计数），没有时按各地域港数合计。
func _port_total(spec: PowerBoardSpec) -> int:
	if spec.summary != null and not spec.summary.args.is_empty() and spec.summary.args[0] is int:
		var counted: int = spec.summary.args[0]
		return counted
	var total: int = 0
	for region: int in spec.regions.size():
		total += _region_count(spec, region)
	return total


func _cell(
	sheet: Control, text: String, column: int, top: float, color: Color, size: int = ROW_SIZE
) -> void:
	var width: float = TABLE_RIGHTS[column] if column > 0 else TABLE_RIGHTS[1] - 120.0
	var align: int = HORIZONTAL_ALIGNMENT_RIGHT if column > 0 else HORIZONTAL_ALIGNMENT_LEFT
	var label: Label = _label(text, Rect2(0, top, width, 48), color, size, false, align)
	label.reparent(sheet, false)


## 改过名的港是字符串，其他是文字引用。
func _port_name(name: Variant) -> String:
	if name is TextRef:
		var ref: TextRef = name
		return host.label(ref)
	return str(name)


func _dress_region(button: Button, selected: bool) -> void:
	ParchmentSkin.button(button, _art, "primary", ceili(ROW_SIZE * _k))
	# 切图按钮默认居中：换完皮再靠左，地域名不挤到行尾港数上。
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if selected:
		# 地域名靠左、留出行尾港数的位置：金底按钮换成小边距（切图默认边距会把字推到港数上）。
		var gold: StyleBox = button.get_theme_stylebox(&"normal").duplicate() as StyleBox
		gold.content_margin_left = REGION_PAD * _k
		gold.content_margin_right = REGION_PAD * _k
		for state: StringName in [&"normal", &"hover", &"focus", &"pressed", &"hover_pressed"]:
			button.add_theme_stylebox_override(state, gold)
		return
	var plain: StyleBoxEmpty = StyleBoxEmpty.new()
	plain.content_margin_left = REGION_PAD * _k
	for state: StringName in [&"normal", &"hover", &"focus", &"pressed", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, plain)


## 两栏里一列字段：标签靠左，数值靠右，中间点线。
func _rows(fields: Array[Dictionary], column: Vector2, top: float, pitch: float) -> void:
	for index: int in fields.size():
		var field: Dictionary = fields[index]
		var parts: PackedStringArray = _split(field)
		var y: float = top + pitch * index
		var left: Rect2 = Rect2(column.x, y, column.y - column.x, pitch)
		var ink: int = _ink_of(field)
		var inked: bool = INKS.has(ink)
		var row_color: Color = INKS[ink] if inked else ParchmentSkin.INK
		var dots: Color = INKS[ink] if inked else ParchmentSkin.LINE
		var caption: Label = _label(parts[0], left, row_color, ROW_SIZE)
		var none: bool = field.get("key") == &"supply" and parts[1] == "0"
		var color: Color = EMPTY if none else row_color
		var right: int = HORIZONTAL_ALIGNMENT_RIGHT
		var value: Label = _label(parts[1], left, color, ROW_SIZE, true, right)
		if inked:
			caption.set_meta(&"ink", ink)
			value.set_meta(&"ink", ink)
		var from: float = _width(caption) + 12.0 * _k
		var to: float = left.size.x * _k - _width(value) - 12.0 * _k
		if to > from:
			_leader(left, from, to, dots)


## 行上的原版色号；没有或不是整数时为 -1。
static func _ink_of(field: Dictionary) -> int:
	var ink: Variant = field.get("ink", -1)
	if ink is int:
		var number: int = ink
		return number
	return -1


func _leader(row: Rect2, from: float, to: float, tint: Color = ParchmentSkin.LINE) -> void:
	var line: Control = Control.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(line, row)
	_board.add_child(line)
	var y: float = line.size.y * 0.5 + ROW_SIZE * 0.3 * _k
	line.draw.connect(
		func() -> void:
			line.draw_dashed_line(Vector2(from, y), Vector2(to, y), tint, maxf(1.0, _k), 3.0 * _k)
	)


func _width(label: Label) -> float:
	var font: Font = label.get_theme_font(&"font")
	var size: int = label.get_theme_font_size(&"font_size")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## 原版一条文字写成“标签 数值”或“标签: 数值”，拆成两栏；“80/ 80”这类去掉对齐用的空格。
func _split(field: Dictionary) -> PackedStringArray:
	var key: StringName = field.get("key", &"")
	if EXP_CAPTIONS.has(key):
		var parts: PackedStringArray = split_row(_plain(field))
		parts[0] = host.label(TextRef.ui(EXP_CAPTIONS[key]))
		return parts
	var caption: TextRef = field.get("label")
	if caption != null:
		var shown: String = host.label(caption).strip_edges().trim_suffix(":").trim_suffix("：")
		return PackedStringArray([shown.strip_edges(), _tidy(_plain(field))])
	return split_row(_plain(field))


static func split_row(text: String) -> PackedStringArray:
	var pattern: RegEx = RegEx.create_from_string("^(.+?)[^\\p{L}\\p{N}/]+(\\S.*)$")
	var found: RegExMatch = pattern.search(text.strip_edges())
	if found == null:
		return PackedStringArray([text.strip_edges(), ""])
	return PackedStringArray([found.get_string(1), _tidy(found.get_string(2))])


static func _tidy(text: String) -> String:
	var parts: PackedStringArray = text.strip_edges().split("/")
	for index: int in parts.size():
		parts[index] = parts[index].strip_edges()
	return " / ".join(parts)


func _plain(field: Dictionary) -> String:
	var value: TextRef = field.get("value")
	return host.label(value).strip_edges()


func _of(fields: Dictionary[StringName, Array], key: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if fields.has(key):
		result.assign(fields[key])
	return result


func _texts(fields: Dictionary[StringName, Array], key: StringName) -> Array[String]:
	var result: Array[String] = []
	for field: Dictionary in _of(fields, key):
		var caption: TextRef = field.get("label")
		var head: String = host.label(caption).strip_edges() + " " if caption != null else ""
		result.append(head + _plain(field))
	return result


## 只要数值部分：头部写“18岁 · 葡萄牙”，不重复标签。
func _values(fields: Dictionary[StringName, Array], key: StringName) -> Array[String]:
	var result: Array[String] = []
	for field: Dictionary in _of(fields, key):
		var parts: PackedStringArray = split_row(_plain(field))
		var shown: String = parts[1] if not parts[1].is_empty() else parts[0]
		if not shown.is_empty():
			result.append(shown)
	return result


func _resolved(key: StringName) -> Texture2D:
	if key.is_empty() or not FacilityView.indexed(_art, key):
		return null
	return _art.resolve(key, &"shared") as Texture2D


func _picture(texture: Texture2D, rect: Rect2, cover: bool) -> void:
	var frame: Panel = Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line: StyleBoxFlat = StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = ParchmentSkin.MUTED
	line.set_border_width_all(maxi(1, roundi(2.0 * _k)))
	frame.add_theme_stylebox_override(&"panel", line)
	var picture: TextureRect = TextureRect.new()
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if cover:
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.clip_contents = true
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(picture, rect)
	_put(frame, rect)
	_board.add_child(picture)
	_board.add_child(frame)


func _panel(rect: Rect2) -> void:
	var panel: Panel = Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, _k))
	_put(panel, rect)
	_board.add_child(panel)


func _rule(rect: Rect2) -> void:
	var line: ColorRect = ColorRect.new()
	line.color = ParchmentSkin.LINE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(line, rect)
	line.size.y = maxf(1.0, _k)
	_board.add_child(line)


func _back_button(rect: Rect2) -> void:
	var button: Button = Button.new()
	button.text = host.label(TextRef.ui("common.back"))
	button.focus_mode = Control.FOCUS_NONE
	ParchmentSkin.button(button, _art, "step", ceili(ParchmentSkin.BODY * _k))
	_put(button, rect)
	_board.add_child(button)
	button.pressed.connect(_back)


func _label(
	text: String, rect: Rect2, color: Color, size: int, bold: bool = false, align: int = 0
) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = align as HorizontalAlignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ParchmentSkin.text(label, color, ceili(size * _k), bold)
	label.set_meta(&"ui_logical_font", ceili(size * _k) / UiScale.factor)
	_put(label, rect)
	_board.add_child(label)
	return label


func _put(control: Control, rect: Rect2) -> void:
	control.position = rect.position * _k
	control.size = rect.size * _k
