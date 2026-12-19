# A3 ⑩ 人事一屏（定稿帧 16 船长变更；人事变更同版式）：左边留着人事子菜单（所选项金底），中间选船
# （船图线稿、船名、“船长：××”）或选职务，右边选人（方框头像、全名、现任纸签），底下羊皮纸问句框。
# 规则层照旧两问：选船（职务）时只出前两栏；选人时前一栏照原样留着、选中行金底。缺切图时
# RosterPickSpec 退回文字菜单。操作：↑↓ 换行，确认键或点一行选定；取消交回 GameUi。
class_name RosterBoard
extends UiScreen

## 1920 设计值（定稿帧 16）：三栏的左边、宽；顶边；行高；问句框。
const TOP: float = 130.0
const SIDE: Vector2 = Vector2(24, 366)
const MIDDLE: Vector2 = Vector2(410, 616)
const RIGHT: Vector2 = Vector2(1046, 558)
const SIDE_ROW: float = 60.0
const SHIP_ROW: float = 124.0
const PERSON_ROW: float = 92.0
## 线稿小图占满行高（用户 11-19 嫌小图发虚，主导要求略放大）。
const SHIP_PICTURE: Vector2 = Vector2(206, 116)
## 小图轮廓线宽约 1.2 屏幕像素（用户 11-19 定“轻一档”）。
const SHIP_LINE: float = 1.2
const SHIP_INK: Shader = preload("res://game/ui/fleet/roster_ship_ink.gdshader")
const FACE: float = 72.0
const ICON: float = 40.0
const PAD: Vector2 = Vector2(20, 22)
const ASK: Rect2 = Rect2(410, 873, 1192, 148)
const MAX_HEIGHT: float = 700.0

var _spec: RosterPickSpec
var _art: ArtResolver
var _columns: Array[PanelContainer] = []
var _rows: Array[Button] = []
var _ask: PanelContainer
var _current: int = -1
## 三栏顶边（相对安全区）：目标条显示时让到它下面，不压一半字。
var _top: float = 0.0
## 定稿帧 16 左下的操作提示条（“↑↓ 选择 A 确定 B 返回”，键帽随输入设备换；“返回”格可点，RC-354）。
var _hints: HdKeyHints


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hints = HdKeyHints.new()
	_hints.min_width = 0.0
	_hints.follows_input = true
	_hints.steady = true
	add_child(_hints)
	UiScale.listen(_rebuild)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is RosterPickSpec or HdMenuLayout.art == null:
		return false
	_spec = menu as RosterPickSpec
	_art = HdMenuLayout.art
	_current = -1
	for i: int in menu.options.size():
		if menu.options[i].enabled and menu.options[i].value == menu.initial_focus:
			_current = i
			break
	show()
	_title_bar(true)
	_rebuild()
	return true


## 定稿帧 16：顶栏写“港名－人事”、目标条收起；一屏收起时恢复（GameHud.set_overlay）。
func _title_bar(shown: bool) -> void:
	var hud: GameHud = _hud()
	if hud == null:
		return
	if not shown or _spec == null or _spec.side == null or hud.is_sea():
		hud.set_overlay("")
		return
	var side: String = host.label(_spec.side.title) if _spec.side.title != null else ""
	if side.is_empty():
		hud.set_overlay("")
		return
	hud.set_overlay(host.label(TextRef.ui("facility.status.heading", [hud.port_scene(), side])))


func _hud() -> GameHud:
	if not is_inside_tree():
		return null
	for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if node is GameHud:
			return node as GameHud
	return null


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_title_bar(false)
	elif what == NOTIFICATION_PREDELETE:
		UiScale.unlisten(_rebuild)


func spec() -> RosterPickSpec:
	return _spec


func current() -> int:
	return _current


func rows() -> Array[Button]:
	return _rows


## 问句框里的字（无头测试用）。
func ask_text() -> String:
	if not is_instance_valid(_ask):
		return ""
	var label: Label = _ask.find_child("Ask", true, false) as Label
	return label.text if label != null else ""


func handle_input(event: InputEvent) -> bool:
	if _rows.is_empty():
		return false
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_focus(clampi(_current + (-1 if action == &"app_up" else 1), 0, _rows.size() - 1))
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		_submit(_current)
		return true
	return false


func _k() -> float:
	return UiScale.factor / 1.5


## 只在协调器按新窗口重算完倍率（UiScale.announce）后重排；先于它重排会拿旧倍率，
## 1280 档按 1920 的字号与栏宽画、出屏（主导 11-19 实拍）。
func _rebuild() -> void:
	# RC-452（用户 12-05）：放不下就整屏等比缩小到放得下；先撤销上次缩放，排完（各出口）再按需缩。
	PanelFit.reset(self)
	_fit_when_ready.call_deferred()
	if not visible or _spec == null:
		return
	for column: PanelContainer in _columns:
		remove_child(column)
		column.queue_free()
	_columns.clear()
	_rows.clear()
	if is_instance_valid(_ask):
		remove_child(_ask)
		_ask.queue_free()
	_ask = null
	var k: float = _k()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var origin: Vector2 = safe.position
	_top = maxf(TOP * k, _goal_bottom() - safe.position.y + 12 * k)
	if _spec.side != null:
		_side_column(_spec.side, _spec.side_value, origin, k)
	var live: RosterPickSpec = _spec
	var middle: RosterPickSpec = _spec.parent if _spec.parent != null else _spec
	_list_column(middle, MIDDLE, middle == live, origin, k, _spec.parent_value)
	if _spec.parent != null:
		_list_column(live, RIGHT, true, origin, k, -1)
	if _spec.ask != null:
		_ask_box(host.label(_spec.ask), origin, k, _columns_bottom())
	_focus(_current if _current >= 0 and _current < _rows.size() else _first_enabled())
	_show_hints(safe, k)


## 左下提示条（同设施左下角提示条的位置与词）：选择、确定、返回。
func _show_hints(safe: Rect2, k: float) -> void:
	var word: Callable = func(key: String) -> String: return host.label(TextRef.ui(key))
	var select: String = word.call("hud.hint.select")
	var confirm: String = word.call("hud.hint.confirm")
	var back: String = word.call("common.back")
	_hints.set_art(_art)
	(
		_hints
		. show_hints(
			{
				&"mouse":
				[
					["", "↑↓", select],
					["mouse_left", word.call("hud.hint.left_click"), confirm],
					["mouse_right", word.call("preferences.hint.right_click"), back],
				],
				&"keyboard":
				[["", "↑↓", select], ["enter", "Enter", confirm], ["esc", "Esc", back]],
				&"controller": [["", "↑↓", select], ["a", "A", confirm], ["b", "B", back]],
			}
		)
	)
	_hints.fit_left(safe, k, safe.position.x + 24.0 * k)
	move_child(_hints, -1)
	# 定稿帧 16 的提示条比问句框左缘短；实际键帽较宽时与问句框左下角相叠，问句框上让到提示条上方。
	# RC-458：上让会压进名单时（150%）改让提示条到问句框下方；整屏放不下时由 PanelFit.fit_screen 一起等比缩小。
	if is_instance_valid(_ask) and _hints.get_rect().intersects(_ask.get_rect()):
		var lifted: float = _hints.position.y - _ask.size.y - 8.0 * k
		if lifted >= _columns_bottom() + 12 * k:
			_ask.position.y = lifted
		else:
			# 换设备时提示条按摆放区重摆（HdKeyHints._refit），直接改 position 会被冲掉：摆放区下沿压到问句框下。
			var below: float = _ask.position.y + _ask.size.y + 8.0 * k + _hints.size.y + 20.0 * k
			var area: Rect2 = Rect2(safe.position, Vector2(safe.size.x, below - safe.position.y))
			_hints.fit_left(area, k, safe.position.x + 24.0 * k)


func owns_hints() -> bool:
	return is_instance_valid(_hints) and _hints.visible


func _first_enabled() -> int:
	for index: int in _spec.options.size():
		if _spec.options[index].enabled:
			return index
	return 0


func _panel(name_text: String, left: Vector2, origin: Vector2, k: float) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = name_text
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override(&"panel", HdPaper.panel(_art, k, PAD))
	add_child(panel)
	_columns.append(panel)
	var list: VBoxContainer = VBoxContainer.new()
	list.name = "Rows"
	list.add_theme_constant_override(&"separation", roundi(4 * k))
	panel.add_child(list)
	panel.position = origin + Vector2(left.x * k, _top)
	panel.custom_minimum_size.x = left.y * k
	panel.size = Vector2(left.y * k, 0)
	return list


## 人事子菜单（刚才作答的那份）照原样留在左边：行首图标、所选项金底，鼠标可改选其他可用项。
func _side_column(menu: MenuSpec, chosen: int, origin: Vector2, k: float) -> void:
	var list: VBoxContainer = _panel("Side", SIDE, origin, k)
	var icons: Array = UiSkinHd.MENU_ICONS.get(String(menu.id), [])
	for index: int in menu.options.size():
		var option: MenuOption = menu.options[index]
		var row: HdListRow = HdListRow.make(_art, "", k)
		row.name = "Side%d" % index
		row.custom_minimum_size.y = SIDE_ROW * k
		row.focus_mode = Control.FOCUS_NONE
		_bind_parent(row, menu, option, chosen)
		var box: HBoxContainer = row.get_child(0)
		_clear(box)
		box.offset_left = 40 * k
		var key: String = str(icons[index]) if index < icons.size() else ""
		if not key.is_empty():
			var icon: TextureRect = _picture(
				UiSkinHd.icon_or_blank(_art, key), Vector2.ONE * ICON * k
			)
			box.add_child(icon)
		var ink: Color = ParchmentSkin.INK if option.enabled else ParchmentSkin.OFF
		var label: Label = HdWidgets.line(box, host.label(option.label), 28, ink, k, true)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		TextFit.apply(label, TextFit.Mode.ELLIPSIS)
		row._name = label
		row.selected = option.value == chosen
		list.add_child(row)


func _bind_parent(row: HdListRow, menu: MenuSpec, option: MenuOption, chosen: int) -> void:
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if option.enabled and option.value != chosen:
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.pressed.connect(host.navigation.select_parent.bind(menu.id, option.value))


## 键盘和手柄焦点留在当前作答栏，鼠标可改选上一级。
func _list_column(
	menu: RosterPickSpec, place: Vector2, live: bool, origin: Vector2, k: float, chosen: int
) -> void:
	var list: VBoxContainer = _panel("Live" if live else "Parent", place, origin, k)
	for index: int in menu.options.size():
		var row: HdListRow = _row(menu, index, k)
		if live:
			var at: int = index
			row.mouse_entered.connect(func() -> void: _focus(at))
			row.pressed.connect(func() -> void: _submit(at))
			_rows.append(row)
		else:
			row.focus_mode = Control.FOCUS_NONE
			_bind_parent(row, menu, menu.options[index], chosen)
			row.selected = menu.options[index].value == chosen
		list.add_child(row)
	var panel: PanelContainer = list.get_parent() as PanelContainer
	var height: float = list.get_combined_minimum_size().y
	if height > MAX_HEIGHT * k:
		# 船多、伙伴多时（最多十人）一栏放不下：整栏改成可滚动，焦点行跟着滚进来。
		panel.remove_child(list)
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		var room: float = MAX_HEIGHT * k - 2 * PAD.y * k
		scroll.custom_minimum_size = Vector2(0, RivetScroll.whole_rows(list, room))
		scroll.add_child(list)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_child(scroll)
		RivetScroll.attach(scroll, _art)  # 翻页铆扣（UI-15，用户 11-21 再定）。


func _row(menu: RosterPickSpec, index: int, k: float) -> HdListRow:
	var option: MenuOption = menu.options[index]
	var data: Dictionary = menu.row(index)
	var row: HdListRow = HdListRow.make(_art, "", k)
	row.name = "Row%d" % index
	row.disabled = not option.enabled
	var box: HBoxContainer = row.get_child(0)
	_clear(box)
	box.offset_left = 36 * k
	box.add_theme_constant_override(&"separation", roundi(16 * k))
	var ink: Color = ParchmentSkin.INK if option.enabled else ParchmentSkin.OFF
	var title: String = _text(data.get("name", option.label))
	if menu.stage == RosterPickSpec.SHIP:
		row.custom_minimum_size.y = SHIP_ROW * k
		var type_id: int = data.get("ship_type", -1)
		var ship: TextureRect = _picture(ShipArt.thumbnail(_art, type_id), SHIP_PICTURE * k)
		ship.name = "Ship"
		ShipArt.fit(ship, SHIP_PICTURE * k)
		_ink(ship)
		box.add_child(ship)
	elif menu.stage == RosterPickSpec.PERSON:
		row.custom_minimum_size.y = PERSON_ROW * k
		var person: Person = data.get("person")
		var face: Texture2D = null
		if person != null:
			var portrait: StringName = PortraitIds.person(
				person, PortraitIds.nation(person, Callable())
			)
			face = DialogMedallion.face_for(_art, portrait)
		var framed: Control = HdPickCard.framed(_art, face, Vector2.ONE * FACE * k)
		framed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(framed)
	else:
		row.custom_minimum_size.y = PERSON_ROW * k
	var text: VBoxContainer = VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", roundi(6 * k))
	box.add_child(text)
	var name_label: Label = HdWidgets.line(text, title, 28, ink, k, true)
	name_label.name = "Name"
	# 全名长、又挂着职务签时缩字，不截成省略号（定稿帧 16 人名都写全）。
	TextFit.apply(name_label, TextFit.Mode.SHRINK)
	row._name = name_label
	if data.has("sub"):
		var sub: Label = HdWidgets.line(text, _text(data["sub"]), 24, ParchmentSkin.MUTED, k)
		sub.name = "Sub"
		TextFit.apply(sub, TextFit.Mode.ELLIPSIS)
	if data.has("tag"):
		var tag: PanelContainer = HdWidgets.tag(box, _art, _text(data["tag"]), &"paper", k)
		tag.name = "Tag"
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return row


## 底部问句框（定稿帧 16：与设施对白框同位同款，只一句问话）。
## 各栏下沿（本地 y）：问句框不得高于它（RC-458）。
func _columns_bottom() -> float:
	var bottom: float = 0.0
	for column: PanelContainer in _columns:
		bottom = maxf(bottom, column.position.y + column.get_combined_minimum_size().y)
	return bottom


func _ask_box(text: String, origin: Vector2, k: float, below: float = 0.0) -> void:
	_ask = PanelContainer.new()
	_ask.name = "AskBox"
	_ask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ask.add_theme_stylebox_override(&"panel", HdPaper.panel(_art, k, Vector2(48, 28)))
	add_child(_ask)
	var label: Label = HdWidgets.line(_ask, text, 30, ParchmentSkin.INK, k)
	label.name = "Ask"
	TextFit.apply(label, TextFit.Mode.WRAP)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var rect: Rect2 = Rect2(origin + ASK.position * k, ASK.size * k)
	# 窄屏时问句框不出安全区（三栏按 1920 比例缩，问句框底边贴安全区下沿）。
	rect.position.y = minf(rect.position.y, safe.end.y - rect.size.y)
	# 港内底边提示条（选择／确定／返回）在底边居中：问句框让到它上方，不叠压（11-19 实拍）。
	var hud: GameHud = _hud()
	if hud != null and hud.key_hints.visible and hud.key_hints.modulate.a > 0.0:
		var hints: Rect2 = hud.key_hints.get_global_rect()
		if hints.size.y > 0.0 and hints.intersects(rect):
			rect.position.y = hints.position.y - 12 * k - rect.size.y
	# RC-458（主导 12-05）：150% 时名单往下长，上面两步把问句框推进名单（压住第三行）。问句框不高于各栏下沿；
	# 由此出屏或压住 HUD 提示条时，整屏等比缩小（fit_screen），HUD 提示条由 HintGuard 让位或收起。
	rect.position.y = maxf(rect.position.y, below + 12 * k)
	_ask.position = rect.position
	_ask.custom_minimum_size = rect.size
	_ask.size = rect.size


## HUD 目标条的下沿（全局 y）；没有或不显示时为 0。
func _goal_bottom() -> float:
	if not is_inside_tree():
		return 0.0
	for node: Node in get_tree().root.find_children("*", "Control", true, false):
		if node is GoalStrip and (node as Control).is_visible_in_tree():
			return (node as Control).get_global_rect().end.y
	return 0.0


func _focus(index: int) -> void:
	if index < 0 or index >= _rows.size():
		return
	_current = index
	for at: int in _rows.size():
		var row: HdListRow = _rows[at] as HdListRow
		row.selected = at == index
		# 焦点行只画金底（与左栏所选项同一种），不另叠焦点细框（主导 11-18 实拍：首行只见细框不见金底）。
		if at == index:
			row.add_theme_stylebox_override(&"focus", row.get_theme_stylebox(&"normal"))
	if is_inside_tree():
		_rows[index].grab_focus()


func _submit(index: int) -> void:
	if index < 0 or index >= _spec.options.size():
		return
	var option: MenuOption = _spec.options[index]
	if not option.enabled:
		return
	host.submit(Choice.answer(option.value))


## 过渡版（用户 11-19 定“轻一档”）：大线稿缩到列表尺寸时，副文字褐、按显示尺寸取浓墨轻加粗，
## 线不发虚也不成剪影。美术的小尺寸专用线稿入库后（ShipArt.thumbnail 取到）原样线性缩放显示；彩图不动。
static func _ink(rect: TextureRect) -> void:
	var texture: Texture2D = rect.texture
	if ShipArt.is_small(texture):
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		return
	if not ShipArt.is_lineart(texture):
		return
	var shown: Vector2 = rect.custom_minimum_size
	var scale: float = minf(shown.x / texture.get_width(), shown.y / texture.get_height())
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHIP_INK
	material.set_shader_parameter(&"footprint", 1.0 / maxf(scale, 0.001))
	material.set_shader_parameter(&"thickness", SHIP_LINE)
	rect.material = material
	rect.self_modulate = Color.WHITE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _picture(texture: Texture2D, side: Vector2) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = side
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _clear(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _text(value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		return host.label(ref)
	return str(value)
