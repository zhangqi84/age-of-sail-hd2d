# 存读档图 13：非港内居中纸面，整行点选，固定返回。港内仍用城市 16 的窄版。
# 选槽、作答、取消语义仍由 SaveSlotList 与 GameUi 负责。
class_name HdSaveLayout
extends RefCounted

const SystemPage = preload("res://game/ui/system_page.gd")
const PANEL: Rect2 = Rect2(312, 133, 1296, 810)
const LIST: Vector2 = Vector2(864, 376)
const ROWS: int = 4
const DIM: float = 0.5
## 港内纸面列表上下留给翻页箭头的边距（1920 像素）。
const ARROW_GAP: float = 24.0
## 港内纸面列表一屏整行数（两行字加缩略图，行高 104）。
const PAPER_ROWS: int = 4
## 标题画面只能读档（U2），模式由宿主给定。
static var load_only: bool = false


## A2 城市 16：港内（系统 → 储存档案 / 取出存档）存档列表换羊皮纸，摆在子菜单左侧，不压暗、不画页签。
static func paper() -> bool:
	return (
		HdMenuLayout.bottom_align
		and HdMenuLayout.anchor.has_area()
		and HdMenuLayout.art != null
		and HdWidgets.has_cut(HdMenuLayout.art, "parchment.panel")
	)


static func fit(ui: GameUi) -> bool:
	if not is_instance_valid(ui._slot_list):
		return false
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	if paper():
		_fit_paper(ui, k, safe)
		return true
	_dim(ui, safe)
	var list: SaveSlotList = ui._slot_list
	var art: ArtResolver = list.art
	ui._panel.theme = null
	var style: StyleBoxTexture = HdWidgets.panel_style(art, &"l", k)
	style.content_margin_left = 54 * k
	style.content_margin_right = 54 * k
	style.content_margin_top = 0.0
	style.content_margin_bottom = 36 * k
	ui._panel.add_theme_stylebox_override(&"panel", style)
	if not list.tree_exiting.is_connected(_clear_style.bind(ui._panel)):
		list.tree_exiting.connect(_clear_style.bind(ui._panel))
	ui._list.add_theme_constant_override(&"separation", 0)
	ui._menu_column.add_theme_constant_override(&"separation", roundi(8 * k))
	HdMenuLayout.hide_hint(ui)
	UiSkinHd.lift_title(ui._title, ui._menu_column)
	ui._title.show()
	SystemPage.title(ui._title, art, k)
	_buttons(ui, k)
	_ending_note(ui, k)
	var bare: StyleBoxEmpty = StyleBoxEmpty.new()
	# 翻页热区至少 44 点，中心必须落在外层滚动容器内。
	var gap: float = ceilf(maxf(ARROW_GAP * k, 24 * UiScale.device_factor))
	bare.content_margin_top = gap
	bare.content_margin_bottom = gap
	list._frame.add_theme_stylebox_override(&"panel", bare)
	list._row_scroll.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var rows: int = ROWS if list._spec.note == null else ROWS - 1
	var height: float = rows * roundi(HdSaveRow.height() * k) + bare.get_minimum_size().y
	ui._scroll.custom_minimum_size.y = height
	list.fit_area(Vector2((PANEL.size.x - 108) * k, height))
	var hints: HdKeyHints = list.get_node_or_null(^"HintBar") as HdKeyHints
	if hints == null:
		var action: String = ""
		for slot: Button in list._all_buttons:
			if not slot.disabled:
				var key: String = (
					"save.tab_load" if load_only or not list._spec.saving else "save.tab_save"
				)
				action = ui.label(TextRef.ui(key))
				break
		hints = SystemPage.hints(list, art, ui.text_service, action)
	var hint_scale: float = minf(k, safe.size.y / 960.0)
	hints.fit(safe, hint_scale)
	ui._panel.size = PANEL.size * k
	ui._panel.position = safe.get_center() - ui._panel.size * 0.5
	# RC-452：高倍率整块收进底条以上，避免按钮被盖住。
	var bounds: Rect2 = PanelFit.bounds(ui.get_viewport().get_visible_rect().size)
	bounds.end.y = minf(bounds.end.y, hints.position.y - 8 * hint_scale)
	PanelFit.fit(ui._panel, Rect2(Vector2.ZERO, ui._panel.size), bounds)
	return true


static func _clear_style(panel: PanelContainer) -> void:
	if is_instance_valid(panel):
		panel.remove_theme_stylebox_override(&"panel")


## 压暗层放在界面根的最底层，随面板显隐。
static func _dim(ui: GameUi, safe: Rect2) -> void:
	var dim: ColorRect = ui._root.get_node_or_null(^"HdDim") as ColorRect
	if dim == null:
		dim = ColorRect.new()
		dim.name = "HdDim"
		dim.color = Color(0, 0, 0, DIM)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui._root.add_child(dim)
		ui._root.move_child(dim, 0)
		var panel: PanelContainer = ui._panel
		panel.visibility_changed.connect(
			func() -> void:
				dim.visible = panel.visible and is_instance_valid(ui._slot_list) and not paper()
		)
	dim.visible = true
	dim.position = Vector2.ZERO
	dim.size = safe.end + safe.position


## 单击或确认键直接选槽，只有返回钮留在滚动区域外。
static func _buttons(ui: GameUi, k: float) -> void:
	var row: HBoxContainer = ui._menu_column.get_node_or_null(^"HdSaveButtons") as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = "HdSaveButtons"
		row.alignment = BoxContainer.ALIGNMENT_END
		ui._menu_column.add_child(row)
	ui._menu_column.move_child(row, ui._menu_column.get_child_count() - 1)
	row.show()
	var back: Button = ui._facility_back
	if not is_instance_valid(back):
		return
	if back.get_parent() != row:
		var focused: bool = back.has_focus()
		back.reparent(row)
		if focused:
			back.grab_focus()
	back.name = "Back"
	back.show()
	HdWidgets.style_button(back, ui._slot_list.art, &"secondary", k)
	back.theme_type_variation = &"HdFramedButton"
	back.custom_minimum_size = Vector2(176 * k, UiScale.target(64.0 / 1.5))
	if ui._slot_list._spec.note != null:
		back.text = ui.label(TextRef.ui("ending.save.skip"))
		back.custom_minimum_size.x = 300 * k


static func _fit_paper(ui: GameUi, k: float, safe: Rect2) -> void:
	var dim: Control = ui._root.get_node_or_null(^"HdDim") as Control
	if dim != null:
		dim.hide()
	ui._panel.theme = null
	ui._list.add_theme_constant_override(&"separation", 0)
	ui._menu_column.add_theme_constant_override(&"separation", roundi(12 * k))
	if is_instance_valid(ui._hint):
		ui._hint.hide()
	# 卷轴标题与“系统”子菜单里所选项同名（“储存档案”“取出存档”），规则层标题是“保存进度”。
	if not HdSubPanel.leaf_title.is_empty():
		ui._title.text = HdSubPanel.leaf_title
	HdSubPanel.dress_paper(ui, HdMenuLayout.art, k)
	# 港内纸面列表不放深色“确认／返回”钮：点选或确认键存读，右键或取消键返回，写在面板底边说明行。
	var footer: Control = ui._menu_column.get_node_or_null(^"HdSaveButtons") as Control
	if footer != null:
		footer.hide()
	if is_instance_valid(ui._facility_back):
		ui._facility_back.hide()
	HdSaveRowPaper.footer(ui, k)
	_ending_note(ui, k)
	# 列表框不画边，只留上下边距给翻页箭头（箭头钉在边距中线，不压首末行）。
	var bare: StyleBoxEmpty = StyleBoxEmpty.new()
	bare.content_margin_top = ARROW_GAP * k
	bare.content_margin_bottom = ARROW_GAP * k
	ui._slot_list._frame.add_theme_stylebox_override(&"panel", bare)
	# 行距与列表同一取整（SaveSlotList._resize），否则 1280 档向上取整后只放得下三行。
	var pitch: int = roundi(HdSaveRow.height() * k)
	var rows: float = PAPER_ROWS * pitch + bare.get_minimum_size().y
	ui._scroll.custom_minimum_size.y = rows
	ui._slot_list.fit_area(Vector2(LIST.x * k, rows))
	var size: Vector2 = Vector2(LIST.x + 2.0 * HdSubPanel.PAD.x, 0.0) * k
	size.y = ui._panel.get_combined_minimum_size().y
	var rect: Rect2 = HdSubPanel.beside_sub(ui, Rect2(Vector2.ZERO, size), safe)
	ui._panel.position = rect.position
	ui._panel.size = rect.size


## A4 结-02 结局前保存的独立说明，返回键仍是“不保存，继续”。
static func _ending_note(ui: GameUi, k: float) -> void:
	var spec: SaveMenuSpec = ui._slot_list._spec
	var note: TextRef = spec.note if spec != null else null
	var line: Label = ui._menu_column.get_node_or_null(^"HdSaveNote") as Label
	if note == null:
		if line != null:
			line.hide()
		return
	if line == null:
		line = Label.new()
		line.name = "HdSaveNote"
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# 一句短说明，不自动换行：自动换行的 Label 在量最小高度时按零宽排，会把面板撑得过高。
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui._menu_column.add_child(line)
	var footer: Node = ui._menu_column.get_node_or_null(^"HdSaveButtons")
	if footer == null or not (footer as Control).visible:
		footer = ui._menu_column.get_node_or_null(^"HdSaveFooter")
	var at: int = footer.get_index() if footer != null else ui._menu_column.get_child_count()
	ui._menu_column.move_child(line, maxi(0, at - (1 if line.get_index() < at else 0)))
	line.text = ui.label(note)
	line.show()
	var rule: StyleBoxFlat = StyleBoxFlat.new()
	rule.bg_color = Color.TRANSPARENT
	rule.border_width_top = maxi(1, roundi(2 * k))
	rule.content_margin_top = 16 * k
	rule.content_margin_bottom = 8 * k
	line.add_theme_stylebox_override(&"normal", rule)
	ParchmentSkin.text(line, ParchmentSkin.MUTED, TextFit.font_size(24, k))
	rule.border_color = Color(ParchmentSkin.MUTED, 0.5)
