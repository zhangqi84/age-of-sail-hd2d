# HD-2D 设施信息面板（docs/art/ui-hd2d.md §6.6，以造船厂为例）：标题为船名，耐久带进度条，下面是数值行。
# 只显示宿主给的只读摘要，不计算规则；版式按 1920×1080 矩形 (432, 216, 408, 384) 换算，
# 高度按内容收（#424 评审：约 4 行高，下面不留空）。各行行首放 §4.2 图标（耐久 status.durability 等）。
class_name HdShipInfo
extends PanelContainer

const RECT: Rect2 = Rect2(432, 216, 408, 384)
const TITLE_SIZE: int = 36
## 和左侧选船菜单的间距（1920 像素）。
const MENU_GAP: float = 16.0

var title: Label
var durability_label: Label
var durability_value: Label
var durability: HdProgressBar
var durability_icon: TextureRect
var _rows: VBoxContainer
var _art: ArtResolver
## 左侧菜单的右缘；负数表示没有菜单，按 RECT 摆。
var _menu_right: float = -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	title = Label.new()
	column.add_child(title)
	var head: HBoxContainer = HBoxContainer.new()
	column.add_child(head)
	durability_icon = _icon(head)
	durability_label = _cell(head, true)
	durability_value = _cell(head, false)
	durability = HdProgressBar.new()
	durability.warn_low = false
	# 数值写在“耐久”同一行右端（§6.6 效果图），条上不再重复。
	durability.value_label.hide()
	column.add_child(durability)
	_rows = VBoxContainer.new()
	column.add_child(_rows)
	hide()


## 选船菜单收窄后，面板贴着它的右缘。
func follow(menu_right: float, k: float) -> void:
	_menu_right = menu_right
	position.x = menu_right + MENU_GAP * k


func set_art(art: ArtResolver) -> void:
	_art = art
	durability.set_art(art, "gold")


## summary：name、durability_label、durability、max_durability、
## rows（[[标签, 数值, 图标键], ...]，图标键可省）。
## 空字典收起面板。
func show_summary(summary: Dictionary, origin: Vector2, k: float) -> void:
	visible = not summary.is_empty() and _art != null
	if not visible:
		return
	position = origin + RECT.position * k
	if _menu_right >= 0.0:
		position.x = _menu_right + MENU_GAP * k
	custom_minimum_size = Vector2(RECT.size.x * k, 0)
	title.text = summary.get("name", "")
	# 用户 2026-11-04 定：修理旁的信息面板随列表换羊皮纸，船名写在纸上，不要木条。
	add_theme_stylebox_override(&"panel", ParchmentSkin.panel(_art, k))
	title.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	ParchmentSkin.text(title, ParchmentSkin.INK, ceili(TITLE_SIZE * k), true)
	durability_label.text = summary.get("durability_label", "")
	durability_icon.texture = UiSkinHd.icon_or_blank(_art, "status.durability")
	var current: int = summary.get("durability", 0)
	var maximum: int = summary.get("max_durability", 0)
	durability.fit(k)
	durability.set_value(current, maximum)
	durability_value.text = "%d/%d" % [current, maximum]
	# 旧行先移出再释放，收高时不把待释放的行算进最小高度。
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var rows: Array = summary.get("rows", [])
	for row: Variant in rows:
		var pair: Array = row
		var line: HBoxContainer = HBoxContainer.new()
		_rows.add_child(line)
		var icon: TextureRect = _icon(line)
		icon.texture = UiSkinHd.icon_or_blank(_art, str(pair[2]) if pair.size() > 2 else "")
		var name_cell: Label = _cell(line, true)
		name_cell.text = str(pair[0])
		var value_cell: Label = _cell(line, false)
		value_cell.text = str(pair[1])
	for label: Label in _labels():
		label.add_theme_font_override(&"font", UiSkinHd.font())
		label.add_theme_font_size_override(&"font_size", ceili(UiSkinHd.MENU_SIZE * 1.5 * k))
		label.custom_minimum_size.y = 50.0 * k
	(get_child(0) as VBoxContainer).add_theme_constant_override(&"separation", roundi(8 * k))
	for line: Node in [durability_icon.get_parent()] + _rows.get_children():
		(line as HBoxContainer).add_theme_constant_override(
			&"separation", roundi(UiScale.px(UiSkinHd.ICON_GAP))
		)
	# 高度取内容最小高度（标题 + 耐久行 + 条 + 数值行）。
	size = Vector2(RECT.size.x * k, 0)
	reset_size.call_deferred()


## 行首图标位：24 设计单位见方，缺图留透明占位。
func _icon(parent: Node) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


func _cell(parent: Node, name_side: bool) -> Label:
	var label: Label = Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT if name_side else HORIZONTAL_ALIGNMENT_RIGHT
	)
	label.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	parent.add_child(label)
	return label


func _labels() -> Array[Label]:
	var result: Array[Label] = [durability_label, durability_value]
	for line: Node in _rows.get_children():
		if line.is_queued_for_deletion():
			continue
		for cell: Node in line.get_children():
			if cell is Label:
				result.append(cell as Label)
	return result
