# 验收：无（A2 城市 06、09、12、16 定稿帧；用户 2026-11-11 批准还原计划）
# 港内子菜单（根层命令列左侧）换羊皮纸：纸面板、顶部卷轴标题（写根层命令名）、A0 列表行
# （普通不画底、悬停浅纸金边、焦点与按下金底），字一律深墨，灰行淡墨。只换外观，行与回答不变。
# 取代 10-26 Q3“港内子菜单不带标题条”：定稿帧 06 带卷轴标题。
class_name HdSubPanel
extends RefCounted

## 1920 设计值：面板内边距（左右、上下）、标题卷轴高、标题字号、行字号、行内左让（图标前）。
const PAD: Vector2 = Vector2(20, 20)
const TITLE_HEIGHT: float = 64.0
const TITLE_SIZE: int = 30
const ROW_SIZE: int = 28
const LEAD: float = 20.0
const ROW_STATES: Array[StringName] = [
	&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"
]
## 港内根层命令直接打开的子菜单（情报、人事、指令、系统；“行动”是旧根层第四项）。
## 其余港内一般菜单是叶子（选船、选人等）：卷轴写自己的标题，摆在子菜单左侧。
const ROOTS: Array[StringName] = [
	&"fleet.information",
	&"city.sidebar.menu27",
	&"city.sidebar.fleet",
	&"city.sidebar.menu28",
	&"city.sidebar.functions",
	&"city.sidebar.options",
]
## 带预览卡的选船表。
const SHIP_LIST: StringName = &"city.sidebar.scrap.ship"
## 叶子与子菜单之间的空隙（1920 像素）。
const GAP: float = 16.0
## 已按纸面配好深墨字的港内叶子面板；其他表格仍是深底（行字奶油色，换纸会看不清）。
const LEAVES: Array[StringName] = [&"city.sidebar.rations"]
const INKS: Array[StringName] = [
	&"font_color",
	&"font_hover_color",
	&"font_pressed_color",
	&"font_focus_color",
	&"font_hover_pressed_color",
]

## 选船表表头条高（1920 像素）与底色加深（确认稿表头比行深一档）。
const TABLE_HEAD: float = 52.0
const TABLE_HEAD_TINT: Color = Color(0.86, 0.8, 0.68)
## 港内根层子菜单最近一次所选项的文字（HdNumberGhost 作答时记）；存档列表的卷轴用它，和子菜单项同名。
static var leaf_title: String = ""
## 选船预览卡的数据（uid, menu_id）→ ShipSummary 字典；协调器注入。
static var ship_summary: Callable


## 港内子菜单换装；切图不全时什么都不做（沿用现行深底）。title 为空时不显示标题。
static func dress(ui: GameUi, art: ArtResolver, k: float, title: String) -> bool:
	if art == null or not HdWidgets.has_cut(art, "parchment.panel"):
		return false
	ui._panel.add_theme_stylebox_override(&"panel", HdPaper.panel(art, k, PAD))
	var table: bool = ui.menu_id == SHIP_LIST
	# 确认稿 09 的选船表不放卷轴标题，表头条在最上面。
	_title(ui, art, k, "" if table else title)
	var plain: StyleBoxEmpty = StyleBoxEmpty.new()
	plain.content_margin_left = LEAD * k
	var hover: StyleBox = _row(art, "list.row.hover", plain, k)
	# 表格选中行同确认稿：浅纸面加金线框（list.row.hover），不用菜单的实心金底。
	var chosen: StyleBox = hover if table else _row(art, "list.row.selected", hover, k)
	for button: Button in ui._buttons:
		# RC-411：行已在树里，逐项覆盖每次都会通知主题变更、重排整行文字（22 行几十毫秒）；
		# 一行的十多项合成一次通知，值不变、画面不变。
		button.begin_bulk_theme_override()
		for state: StringName in ROW_STATES:
			var style: StyleBox = plain
			if state in [&"pressed", &"hover_pressed", &"focus"]:
				style = chosen
			elif state == &"hover":
				style = hover
			button.add_theme_stylebox_override(state, style)
		for ink: StringName in INKS:
			button.add_theme_color_override(ink, ParchmentSkin.INK)
		button.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
		button.add_theme_font_size_override(&"font_size", TextFit.font_size(ROW_SIZE, k))
		button.end_bulk_theme_override()
		# 带分列数据的叶子（选船表）：名字后排等宽列，表头写在列表上方（HdRowCells）。
		HdRowCells.dress(button, ParchmentSkin.INK, ParchmentSkin.INK, ParchmentSkin.OFF)
	_note_tags(ui._buttons, art, k)
	_ink_steppers(ui)
	_ship_card(ui, art)
	if table:
		_table_frame(ui, art, k)
	return true


## RC-311（RC13）：纸面上的加减行（水手比例“航海 50%（10 人）”等）行名与数值改深墨。信息窗只在配给这类
## 登记的叶子上自己换深墨，港内／海上子菜单换成纸面后其余加减行仍是深底用的浅字，看着像灰项。
## RC-311（RC14 RCW-0206）：GameUi.choose 先排版（这时换纸、调本函数）、后建信息窗，加减行那时还不在；
## 建完信息窗由 GameUi 再调 ink_steppers，面板已是纸面就补上深墨。
static func ink_steppers(ui: GameUi) -> void:
	if ui._panel.get_theme_stylebox(&"panel") is StyleBoxTexture:
		_ink_steppers(ui)


static func _ink_steppers(ui: GameUi) -> void:
	var column: Node = ui._list.find_child("Steppers", true, false)
	if column == null:
		return
	for label: Node in column.find_children("*", "Label", true, false):
		(label as Label).add_theme_color_override(&"font_color", ParchmentSkin.INK)


## 选船表的表头条（金线框纸条，比行底深一档）与底边说明（确认稿 09）。
static func _table_frame(ui: GameUi, art: ArtResolver, k: float) -> void:
	var column: VBoxContainer = ui._menu_column
	var head: Control = column.get_node_or_null(NodePath(HdRowCells.HEADER_NODE)) as Control
	if head != null:
		head.custom_minimum_size.y = TABLE_HEAD * k
		var bar: Panel = head.get_node_or_null(^"Bar") as Panel
		if bar == null:
			bar = Panel.new()
			bar.name = "Bar"
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.show_behind_parent = true
			bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			head.add_child(bar)
		bar.add_theme_stylebox_override(
			&"panel", _row(art, "list.row.hover", StyleBoxEmpty.new(), k)
		)
		bar.self_modulate = TABLE_HEAD_TINT
		for label: Node in head.get_children():
			if label is Label:
				ParchmentSkin.text(
					label as Label, ParchmentSkin.INK, TextFit.font_size(ROW_SIZE, k), true
				)
	var line: Label = column.get_node_or_null(^"HdSubFooter") as Label
	if line == null:
		line = Label.new()
		line.name = "HdSubFooter"
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(line)
	column.move_child(line, column.get_child_count() - 1)
	line.text = ui.label(TextRef.ui("fleet.scrap_footer"))
	ParchmentSkin.text(line, ParchmentSkin.MUTED, TextFit.font_size(20, k))
	line.show()


## 这个菜单此刻是港内羊皮纸叶子面板（名单内、港内、有切图）。
static func leaf(menu_id: StringName, art: ArtResolver) -> bool:
	return (
		HdMenuLayout.bottom_align
		and HdMenuLayout.anchor.has_area()
		and menu_id in LEAVES
		and art != null
		and HdWidgets.has_cut(art, "parchment.panel")
	)


## 港内叶子面板（配给、表格等，A2 城市 12）：纸面板与卷轴标题（写菜单自己的标题），行与表格样式不动。
static func dress_leaf(ui: GameUi, art: ArtResolver, k: float) -> bool:
	if ui.menu_id not in LEAVES:
		return false
	return dress_paper(ui, art, k)


## 纸面板加卷轴标题（写菜单自己的标题），名单不限；存档列表等自带版式的叶子用。
static func dress_paper(ui: GameUi, art: ArtResolver, k: float) -> bool:
	if art == null or not HdWidgets.has_cut(art, "parchment.panel"):
		return false
	ui._panel.add_theme_stylebox_override(&"panel", HdPaper.panel(art, k, PAD))
	ui._panel.custom_minimum_size.y = ParchmentSkin.MENU_MIN * k
	_title(ui, art, k, ui._title.text)
	# 定稿帧的叶子面板不放“返回”：右键、Esc 返回（同港内子菜单）。
	if is_instance_valid(ui._facility_back) and ui.menu_id in LEAVES:
		ui._facility_back.hide()
	return true


## 港内一般菜单是不是叶子（根层子菜单以外）。
static func is_leaf(ui: GameUi) -> bool:
	return ui.menu_id not in ROOTS


## 港内叶子面板的位置：有上一层子菜单快照时贴它左侧、底边对齐；没有时右缘、底边对齐港内锚点。
static func place_leaf(ui: GameUi, rect: Rect2, safe: Rect2) -> Rect2:
	var k: float = UiScale.factor / 1.5
	var anchor: Rect2 = HdMenuLayout.anchor
	rect.size.x = maxf(rect.size.x, ui._panel.get_combined_minimum_size().x)
	rect.size.y = minf(HdMenuLayout.fit_height(ui), anchor.size.y * k)
	rect.position.y = safe.end.y - (1080.0 - anchor.end.y) * k - rect.size.y
	return beside_sub(ui, rect, safe)


## 叶子贴在子菜单左侧：有快照时贴快照；没有（无头运行拍不到）时贴港内锚点左缘，底边对齐。
static func beside_sub(ui: GameUi, rect: Rect2, safe: Rect2) -> Rect2:
	var k: float = UiScale.factor / 1.5
	var anchor: Rect2 = HdMenuLayout.anchor
	rect.position.x = maxf(
		safe.position.x, safe.end.x - (1920.0 - anchor.position.x + GAP) * k - rect.size.x
	)
	rect.position.y = safe.end.y - (1080.0 - anchor.end.y) * k - rect.size.y
	return HdNumberGhost.port_beside(ui, rect, safe)


static func _title(ui: GameUi, art: ArtResolver, k: float, text: String) -> void:
	var label: Label = ui._title
	label.text = text
	label.visible = not text.is_empty()
	if text.is_empty():
		return
	UiSkinHd.lift_title(label, ui._menu_column)
	# 卷轴标题一行写完：GameUi 建标题时默认按词折行，面板窄时会折成一字一行。
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.y = TITLE_HEIGHT * k
	if HdWidgets.has_cut(art, "panel.title_scroll"):
		label.add_theme_stylebox_override(&"normal", HdPaper.scroll(art, k))
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ParchmentSkin.text(label, ParchmentSkin.INK, TextFit.font_size(TITLE_SIZE, k), true)
	var mark: Node = label.get_node_or_null(^"HdTitleIcon")
	if mark != null:
		(mark as CanvasItem).hide()


static func _row(art: ArtResolver, key: String, fallback: StyleBox, k: float) -> StyleBox:
	if not HdWidgets.has_cut(art, key):
		return fallback
	return HdPaper.row(art, key, k, LEAD)


## 名字后的附注（如旗舰行“旗舰不能销毁”）画成靠右的纸签（A2 城市 09）；HD 下附注不并进名字。
## 有一行带签时，所有行的分列一起左让同样宽度，各行列位仍对齐。
static func _note_tags(buttons: Array[Button], art: ArtResolver, k: float) -> void:
	var reserve: float = 0.0
	for button: Button in buttons:
		var note: String = button.get_meta(&"note_text", "")
		if note.is_empty():
			continue
		var holder: HBoxContainer = button.get_node_or_null(^"NoteTag") as HBoxContainer
		if holder == null:
			holder = HBoxContainer.new()
			holder.name = "NoteTag"
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.alignment = BoxContainer.ALIGNMENT_END
			holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			holder.offset_right = -LEAD * k
			button.add_child(holder)
			var tag: PanelContainer = HdWidgets.tag(holder, art, note, &"paper", k)
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for node: Node in tag.find_children("*", "Label", true, false):
				(node as Label).add_theme_color_override(&"font_color", ParchmentSkin.OFF)
		reserve = maxf(reserve, holder.get_combined_minimum_size().x + LEAD * k)
	if reserve <= 0.0:
		return
	for button: Button in buttons:
		var cells: Control = button.get_node_or_null(^"Cells") as Control
		if cells != null:
			# HdRowCells 每次重排都把右边距设回 ROW_PADDING，这里按绝对值再让出签宽。
			cells.offset_right = -UiScale.px(UiSkinHd.ROW_PADDING.z) - reserve
		button.custom_minimum_size.x = maxf(
			button.custom_minimum_size.x, button.get_combined_minimum_size().x + reserve
		)


## 港内舰船销毁选船表上方的预览卡（A2 城市 09）：随焦点行切换；其他菜单收起。
static func _ship_card(ui: GameUi, art: ArtResolver) -> void:
	var card: HdShipCard = HdShipCard.of(ui)
	if ui.menu_id != SHIP_LIST or not ship_summary.is_valid():
		card.hide()
		return
	for button: Button in ui._buttons:
		if button.has_meta(&"ship_card") or not button.has_meta(&"option"):
			continue
		button.set_meta(&"ship_card", true)
		var option: MenuOption = button.get_meta(&"option")
		var update: Callable = func() -> void:
			if ui.menu_id != SHIP_LIST:
				return
			var summary: Dictionary = ship_summary.call(option.value, ui.menu_id)
			card.show_ship(summary, ui.label, art, ui._panel.get_global_rect())
		button.focus_entered.connect(update.call_deferred)
		button.mouse_entered.connect(update.call_deferred)
		if button == ui._buttons[0] or button.has_focus():
			update.call_deferred()
