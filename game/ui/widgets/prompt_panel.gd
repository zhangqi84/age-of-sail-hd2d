# RC-155/156：确认或数量输入附带的只读面板。原版招募分配先画该船水手面板（2A8EB）再直接输数；
# 买旧船、造新船先画船型面板（30130），再由老板念介绍（show_text），最后问确认。
# 面板是独立小窗：attach_panel 时就画出来，念介绍时也留在画面上，紧接着的确认或数量输入作答后收起。
# 字段沿用 InfoPanelSpec.fields：带 label 的画成“标签……数值”一行，只有 value 的画成整行文字；行数不定。
# title 用标题字号居中画在图下（RC-155 船名）；相邻的 columns 行合进同一张表，各格居中对齐。
# picture 给了美术 id 且解析得到图就在最上方画。不可聚焦、不接鼠标，不改作答语义。
class_name PromptPanel
extends PanelContainer

## 图的显示高度（设计单位）。
const PICTURE: float = 96.0
## 小窗离安全区顶边的距离（设计单位）。
const TOP: float = 48.0
## 图位宽高比与空卡样式（同 RC-156 单件画面的船图卡：深色底、黄铜描边）。
const CARD_ASPECT: float = 1.6
const CARD_FILL: Color = Color("1c1611")
const CARD_LINE: Color = Color("b0843e")
## 贴在输入窗下方时的间距（设计单位）。
const GAP: float = 12.0
## 当前画着的面板；同一时间只有一块。
static var current: PromptPanel

var _host: GameUi
var _bound: bool = false
## 接管面板的确认/数量输入窗；有了就贴在它正下方，不压住输入框（RC-155 整屏图复核）。
var _anchor: Control


## 画出新面板（替换旧的）；spec 为 null 时只收起。
static func open(host: GameUi, spec: InfoPanelSpec) -> void:
	close()
	if spec == null or host == null or not is_instance_valid(host._root):
		return
	var panel: PromptPanel = PromptPanel.new()
	panel.name = "PromptPanel"
	panel._host = host
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.control_constant(column, &"separation", 4)
	panel.add_child(column)
	var art: ArtResolver = HdMenuLayout.art if HdMenuLayout.art != null else InfoWindow.art
	if not spec.picture.is_empty():
		# RC-155 跟进（用户 10-31）：给了图键就留出图位；图还没交付（共享索引里没有）时画空卡，
		# 交图后自动显示。先查索引再取图，免得严格模式报缺图。
		var texture: Texture2D = null
		if art != null and FacilityView.indexed(art, spec.picture):
			texture = art.resolve(spec.picture, &"shared") as Texture2D
		var picture: TextureRect = TextureRect.new()
		picture.name = "Picture"
		picture.texture = texture
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiScale.control_minimum(picture, Vector2(PICTURE * CARD_ASPECT, PICTURE))
		picture.draw.connect(_draw_card.bind(picture))
		column.add_child(picture)
	if spec.title != null:
		var heading: String = host.label(spec.title)
		column.add_child(_title(heading))
	var grid: GridContainer = null
	for field: Dictionary in spec.fields:
		if field.get("columns") is Array:
			var cells: Array = field["columns"]
			if grid == null or grid.columns != cells.size():
				grid = GridContainer.new()
				grid.name = "Columns"
				grid.columns = cells.size()
				grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
				UiScale.control_constant(grid, &"h_separation", 16)
				column.add_child(grid)
			for cell: Variant in cells:
				var label: Label = _label(cell, host.label)
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				grid.add_child(label)
			continue
		grid = null
		column.add_child(_row(field, host.label))
	host._root.add_child(panel)
	panel.resized.connect(panel._place)
	panel._place()
	current = panel


## 收起当前面板。
static func close() -> void:
	if is_instance_valid(current):
		current.queue_free()
	current = null


## GameUi 开新界面时调用：确认、数量输入接管面板，作答后收起；数量输入带面板时不画问句
## （原版画完面板直接输数）。面板还没被接管时开了别的菜单就作废，免得留到不相干的提问上。
static func bind(host: GameUi, title: Label, kind: StringName) -> void:
	if not is_instance_valid(current):
		return
	if current._bound:
		close()
		return
	if kind not in [&"confirm", &"number"]:
		close()
		return
	current._bound = true
	current._anchor = host._panel
	if is_instance_valid(host._panel):
		host._panel.item_rect_changed.connect(current._place)
	current._place()
	if kind == &"number":
		title.text = ""
	host.answered.connect(func(_choice: Choice) -> void: close(), CONNECT_ONE_SHOT)


## 本小窗的行（测试与布局用）。
func rows() -> VBoxContainer:
	return get_child(0) as VBoxContainer


func _place() -> void:
	if not is_instance_valid(_host) or not is_inside_tree():
		return
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	size = get_combined_minimum_size()
	position = Vector2(safe.get_center().x - size.x * 0.5, safe.position.y + UiScale.px(TOP))
	if is_instance_valid(_anchor) and _anchor.is_visible_in_tree():
		# 先贴输入窗下方，放不下就贴上方；都放不下才退回顶边（会有重叠）。
		var box: Rect2 = _anchor.get_global_rect()
		var gap: float = UiScale.px(GAP)
		var y: float = box.end.y + gap
		if y + size.y > safe.end.y:
			y = box.position.y - gap - size.y
		if y >= safe.position.y:
			position = Vector2(box.get_center().x - size.x * 0.5, y)


## 没有图时画深色空卡；有图时只描边。
static func _draw_card(card: TextureRect) -> void:
	var line: float = maxf(1.0, UiScale.px(2.0))
	if card.texture == null:
		card.draw_rect(Rect2(Vector2.ZERO, card.size), CARD_FILL)
	card.draw_rect(
		Rect2(Vector2.ONE * line * 0.5, card.size - Vector2.ONE * line), CARD_LINE, false, line
	)


static func _title(text: String) -> Label:
	var result: Label = Label.new()
	result.name = "Title"
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.focus_mode = Control.FOCUS_NONE
	result.text = text
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_theme_font_override(&"font", UiSkinHd.font(true))
	result.add_theme_font_size_override(&"font_size", ceili(UiSkinHd.TITLE_SIZE * UiScale.factor))
	result.add_theme_color_override(&"font_color", UiSkinHd.TITLE)
	return result


static func _row(field: Dictionary, labeler: Callable) -> Control:
	var value: Label = _label(field.get("value"), labeler)
	var caption: Variant = field.get("label")
	if not caption is TextRef:
		return value
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label: Label = _label(caption, labeler)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(name_label)
	row.add_child(value)
	return row


static func _label(text: Variant, labeler: Callable) -> Label:
	var result: Label = Label.new()
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.focus_mode = Control.FOCUS_NONE
	result.text = labeler.call(text) if text is TextRef else ""
	return result
