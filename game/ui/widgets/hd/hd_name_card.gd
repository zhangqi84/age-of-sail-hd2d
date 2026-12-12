# 验收：无（A3 T7 名称输入卡，定稿帧 11_T7_名称输入卡小样，用户 2026-11-12）
# 名称输入（船名、援助船、改造改名、补给港命名）：居中羊皮纸卡，宽 720；
# 标题一句（问句），细框输入行，右下“N／上限 字”；确定（金钮）、恢复默认、返回（细框钮，同金额卡“否”）居中。
# 定稿帧没有说明行：常设的输入说明不显示，只有缺字等提示时才露出来。
# 只改表现，作答语义（GameUi._accept_edit、_restore_name、_cancel_name）不变。
class_name HdNameCard
extends RefCounted

## 1920 设计值：卡宽、内边距、字号、输入行高、按钮尺寸。
const WIDTH: float = 720.0
const PAD: Vector2 = Vector2(56, 40)
const TITLE_SIZE: int = 30
const FIELD_SIZE: int = 30
const NOTE_SIZE: int = 22
const FIELD_HEIGHT: float = 64.0
const BUTTON: Vector2 = Vector2(165, 62)
const BUTTON_SIZE: int = 26


## 名称输入时接管排版；返回是否接管（不是名称输入或缺切图时不动）。
static func fit(ui: GameUi) -> bool:
	if ui._kind != &"name" or ui._edit == null:
		return false
	var art: ArtResolver = HdMenuLayout.art
	if art == null or not HdWidgets.has_cut(art, "parchment.panel"):
		return false
	var k: float = UiScale.factor / 1.5
	var style: StyleBoxTexture = ParchmentSkin.panel(art, k)
	style.content_margin_left = PAD.x * k
	style.content_margin_right = PAD.x * k
	style.content_margin_top = PAD.y * k
	style.content_margin_bottom = PAD.y * k
	ui._panel.add_theme_stylebox_override(&"panel", style)
	ui._list.add_theme_constant_override(&"separation", roundi(12 * k))
	ui._menu_column.add_theme_constant_override(&"separation", roundi(16 * k))
	_title(ui, k)
	_field(ui, art, k)
	_count(ui, k)
	if is_instance_valid(ui._name_status):
		ui._name_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		ParchmentSkin.text(ui._name_status, ParchmentSkin.MUTED, ceili(NOTE_SIZE * k))
		_status_shown(ui)
	if is_instance_valid(ui._hint):
		ui._hint.hide()
	_footer(ui, art, k)
	ui._scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ui._scroll.custom_minimum_size.y = ui._list.get_combined_minimum_size().y
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	ui._panel.size = Vector2(minf(WIDTH * k, safe.size.x), 0)
	ui._panel.position = safe.get_center() - ui._panel.size * 0.5
	return true


static func _title(ui: GameUi, k: float) -> void:
	var title: Label = ui._title
	if not is_instance_valid(title):
		return
	title.visible = not title.text.is_empty()
	title.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ParchmentSkin.text(title, ParchmentSkin.INK, ceili(TITLE_SIZE * k), true)


static func _field(ui: GameUi, art: ArtResolver, k: float) -> void:
	var edit: LineEdit = ui._edit
	var box: StyleBoxTexture = HdPaper.nine(art, "parchment.field", HdPaper.PANEL, k)
	box.content_margin_left = 20 * k
	box.content_margin_right = 20 * k
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		edit.add_theme_stylebox_override(state, box)
	edit.custom_minimum_size.y = FIELD_HEIGHT * k
	edit.add_theme_font_override(&"font", UiSkinHd.font(true))
	edit.add_theme_font_size_override(&"font_size", ceili(FIELD_SIZE * k))
	for key: StringName in [&"font_color", &"caret_color", &"font_uneditable_color"]:
		edit.add_theme_color_override(key, ParchmentSkin.INK)
	edit.add_theme_color_override(&"font_placeholder_color", ParchmentSkin.MUTED)
	edit.add_theme_color_override(&"selection_color", Color(ParchmentSkin.MUTED, 0.35))


## 输入行右下的字数“N／上限 字”，随输入更新。
static func _count(ui: GameUi, k: float) -> void:
	var count: Label = ui._list.get_node_or_null(^"NameCount") as Label
	if count == null:
		count = Label.new()
		count.name = "NameCount"
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui._list.add_child(count)
		ui._list.move_child(count, ui._edit.get_index() + 1)
		var edit: LineEdit = ui._edit
		var update: Callable = func(_text: String = "") -> void:
			if is_instance_valid(count) and is_instance_valid(edit):
				count.text = ui.label(
					TextRef.ui("name.count", [edit.text.length(), edit.max_length])
				)
				_status_shown(ui)
		edit.text_changed.connect(update)
		update.call()
	ParchmentSkin.text(count, ParchmentSkin.MUTED, ceili(NOTE_SIZE * k))


## 三个按钮横排居中：确定金钮，恢复默认、返回细框钮。
static func _footer(ui: GameUi, art: ArtResolver, k: float) -> void:
	var row: HBoxContainer = ui._list.get_node_or_null(^"NameButtons") as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = "NameButtons"
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		ui._list.add_child(row)
		for button: Button in ui._buttons.duplicate():
			button.reparent(row)
	row.add_theme_constant_override(&"separation", roundi(24 * k))
	ui._list.move_child(row, ui._list.get_child_count() - 1)
	for index: int in row.get_child_count():
		var button: Button = row.get_child(index) as Button
		if button == null:
			continue
		ParchmentSkin.button(
			button, art, "primary" if index == 0 else "quiet", ceili(BUTTON_SIZE * k)
		)
		if index > 0:
			# 细框钮在纸上用墨色字（同金额卡“否”），浅色木钮字在纸上看不清。
			for key: StringName in [
				&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"
			]:
				button.add_theme_color_override(key, ParchmentSkin.INK)
		# 留着带框类型：整行滚动控制器按它跳过，不改成靠左的列表行。
		button.theme_type_variation = &"HdFramedButton"
		button.custom_minimum_size = BUTTON * k
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


## 说明行只在有提示（缺字等）时显示；常设的输入说明不显示（定稿帧 11）。
static func _status_shown(ui: GameUi) -> void:
	var status: Label = ui._name_status
	if not is_instance_valid(status):
		return
	var usual: String = ui.label(TextRef.ui("name.direct_hint", [ui._max_chars]))
	status.visible = not status.text.is_empty() and status.text != usual
