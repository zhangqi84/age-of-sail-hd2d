# 普通菜单与设施子菜单：面板按内容收窄，行内容居中（用户 2026-11-05 定）。
# 宽度 = max(最窄限度, 最宽一行 + 左右留白)，上限是原来的锚定宽度；图标和文字成组居中，选中条仍是整行。
# 靠行左内边距实现，Button 自身的居中会把图标留在最左边。
# 不动的：标题菜单（有自己的 center_rows）、设施根菜单（确认稿是图标列）、表格、带金额或附注的行。
class_name HdMenuCenter
extends RefCounted

const STATES: Array[StringName] = [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]

## 最窄限度和左右留白（1920 像素）。
static var min_width: float = 360.0
static var side_gap: float = 64.0


static func applies(ui: GameUi) -> bool:
	if (
		ui._kind != &"menu"
		or ui.menu_id == &"app.title"
		or is_instance_valid(ui._table_panel)
		or is_instance_valid(ui._slot_list)
	):
		return false
	if _is_root(ui):
		return false
	# A2 城市 06：港内羊皮纸子菜单照定稿帧左对齐（图标在前），不居中。
	if HdMenuLayout.bottom_align and not ui.facility_view.visible:
		return false
	for button: Button in ui._buttons:
		if (
			button.has_meta(&"note_text")
			or button.has_meta(&"cell_texts")
			or button.get_node_or_null(^"Amount") != null
		):
			return false
	return true


static func apply(ui: GameUi) -> void:
	if not applies(ui) or ui._buttons.is_empty() or ui._buttons[0].size.x <= 0.0:
		return
	drop_blank_icons(ui._buttons)
	var widest: float = 0.0
	for button: Button in ui._buttons:
		widest = maxf(widest, _group(button))
	# 面板框体、滚动边栏这些不随内容变的部分。取最小尺寸之差：重排途中各层实际宽度不同步，
	# 用实际宽度算出的值每次不同，面板宽度会一直改、列表一直重排，停不下来。
	var chrome: float = (
		ui._panel.get_combined_minimum_size().x - ui._list.get_combined_minimum_size().x
	)
	var width: float = _width(ui, widest, chrome)
	for button: Button in ui._buttons:
		_pad(button, floorf((width - chrome - _group(button)) * 0.5))
	# 只改尺寸：滚动区尺寸一变 GameUi 自会刷新整行状态。
	ui._panel.size.x = width


## 整列都是透明占位时撤掉图标位，文字才真正居中，长名字也少占一格（盘点 #14）。
## RC-415：HdMenuLayout.fit 每次排版都按 even_icons 把透明占位装回去，要在那里同步撤掉；否则
## 装回时行的最小宽多出图标位、把面板撑宽，这里撤掉后再按新宽补边，宽度跟面板的菜单逐帧变宽
## （海战情报 336→353 像素，约 11 帧）。
static func drop_blank_icons(buttons: Array[Button]) -> void:
	var blank: Texture2D = UiSkinHd.blank_icon()
	if buttons.all(
		func(button: Button) -> bool: return button.icon == null or button.icon == blank
	):
		for button: Button in buttons:
			button.icon = null


## 只看菜单 ID：进设施后第一次排版时设施画面还没显示，按画面判断会把根菜单当成子菜单。
static func _is_root(ui: GameUi) -> bool:
	var id: String = ui.menu_id
	return (
		(id.begins_with("facility.") and id.count(".") == 1)
		or FacilityChrome.ROOT_LIKE.has(ui.menu_id)
	)


## 收窄后的面板宽度；放不下时取上限，再多由内容把面板撑开。
static func _width(ui: GameUi, widest: float, chrome: float) -> float:
	var view: FacilityView = ui.facility_view
	var in_facility: bool = is_instance_valid(view) and view.visible
	var k: float = (view.layout_scale() if in_facility else UiScale.factor) / 1.5
	# 没有锚定位置的和海战里的菜单由各自版式定宽（海战归线 5），这里只居中。
	if (
		not in_facility
		and (not HdMenuLayout.anchor.has_area() or String(ui.menu_id).begins_with("combat."))
	):
		return ui._panel.size.x
	var cap: float = HdMenuLayout.anchor.size.x * k
	if in_facility:
		cap = view.menu_area(true).size.x
	var content: float = widest + 2.0 * side_gap * k + chrome
	for part: Control in [ui._facility_back, ui._title]:
		if is_instance_valid(part) and part.visible:
			content = maxf(content, part.get_combined_minimum_size().x + chrome)
	return clampf(ceilf(content), minf(min_width * k, cap), cap)


## 这一行图标加文字的宽度。
static func _group(button: Button) -> float:
	var font: Font = button.get_theme_font(&"font")
	var size: int = button.get_theme_font_size(&"font_size")
	var group: float = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if button.icon != null:
		group += button.icon.get_width() + button.get_theme_constant(&"h_separation")
	return group


static func _pad(button: Button, wanted: float) -> void:
	var pad: float = maxf(UiScale.px(UiSkinHd.ROW_PADDING.x), wanted)
	# 改样式会触发列表重排，值不变时不再写，免得每帧重排。
	if is_equal_approx(button.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT), pad):
		return
	for state: StringName in STATES:
		var style: StyleBox = button.get_theme_stylebox(state).duplicate()
		style.content_margin_left = pad
		button.add_theme_stylebox_override(state, style)
