# RC-271：设施列表行名字后的分列数据（MenuOption.cells，例如换炮的射程、威力与增减）。
# 用户 11-10 要“对齐、工整”：每列取同一菜单所有行与表头里最宽的文字定列宽，数字右对齐，各行与表头同一套列宽；
# 增多绿、减少红褐。表头文字按菜单 id 在这里登记（只是表现）。只管显示，不碰作答。
class_name HdRowCells
extends RefCounted

## 表头：第一项是名字列，其后与 cells 一一对应；空串表示这一列不写表头（如增减列）。
const HEADERS: Dictionary[String, Array] = {
	# A2 城市 09：港内舰船销毁选船表。
	"city.sidebar.scrap.ship":
	[
		"fleet.scrap_head_name",
		"fleet.scrap_head_type",
		"fleet.bar.durability",
		"fleet.bar.crew",
	],
	"fleet.cannon":
	[
		"fleet.cannon_head_type",
		"fleet.cannon_head_range",
		"",
		"",
		"fleet.cannon_head_power",
		"",
		"",
		"fleet.cannon_installed",
	],
}
## 定列位的表（1920 像素，从名字左缘量起的各列左缘）：照确认稿排，列内左对齐；没登记的表按最宽文字右排。
const COLUMNS: Dictionary[String, Array] = {
	# A2 城市 09（主导 11-12 评审“船型、耐久挤在一起”）：确认稿船名 0、船型 185、耐久 365、水手 475。
	"city.sidebar.scrap.ship": [185.0, 365.0, 475.0],
}
## 定列位表末列之后的留白（1920 像素）：放附注签（“旗舰不能销毁”）与右内边距。
const FIXED_TAIL: float = 220.0
## 增减着色（纸上看得清的深绿、红褐）：标记列与差值列同色。
const TINTS: Dictionary[StringName, Color] = {
	&"ui:fleet.cannon_mark_up": Color8(38, 104, 46),
	&"ui:fleet.cannon_up": Color8(38, 104, 46),
	&"ui:fleet.cannon_mark_down": Color8(150, 50, 36),
	&"ui:fleet.cannon_down": Color8(150, 50, 36),
}
## 列与列之间、名字与第一列之间的空（设计单位）。
const GAP: float = 14.0
const NAME_GAP: float = 28.0
const NODE: String = "Cells"
const HEADER_NODE: String = "HdCellHeader"

## RC-411：同一帧里同一列表的列宽只量一次（逐行 dress 时原来每行都把全表量一遍）。键见 column_widths。
static var _widths_key: Array = []
static var _widths_memo: Array[float] = []


## 建行时（DisabledHint.watch）把单元格文字记在按钮上；非 HD 皮肤直接接在名字后。
static func remember(button: Button, option: MenuOption, labeler: Callable) -> void:
	if option.cells.is_empty():
		return
	var texts: PackedStringArray = []
	var ids: Array[StringName] = []
	for cell: TextRef in option.cells:
		var text: String = labeler.call(cell)
		texts.append(text)
		ids.append(cell.id)
	button.set_meta(&"cell_texts", texts)
	button.set_meta(&"cell_ids", ids)


## HD 设施行：在按钮右侧排出等宽列，并把按钮最小宽度撑到“名字＋各列”。
static func dress(button: Button, idle: Color, selected: Color, disabled: Color) -> void:
	if not button.has_meta(&"cell_texts"):
		return
	var texts: PackedStringArray = button.get_meta(&"cell_texts")
	var ids: Array[StringName] = button.get_meta(&"cell_ids")
	var size: int = button.get_theme_font_size(&"font_size")
	var font: Font = button.get_theme_font(&"font")
	var ui: GameUi = _host(button)
	var widths: Array[float] = column_widths(button.get_parent(), font, size, _headers(ui))
	var row: HBoxContainer = button.get_node_or_null(NodePath(NODE)) as HBoxContainer
	if row == null:
		row = HBoxContainer.new()
		row.name = NODE
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.alignment = BoxContainer.ALIGNMENT_END
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.add_child(row)
	row.add_theme_constant_override(&"separation", roundi(UiScale.px(GAP)))
	row.offset_right = -UiScale.px(UiSkinHd.ROW_PADDING.z)
	var fixed: Array = COLUMNS.get(String(ui.menu_id) if ui != null else "", [])
	if fixed.size() == texts.size():
		_place_fixed(row, texts, fixed, font, size)
	else:
		row.alignment = BoxContainer.ALIGNMENT_END
		row.offset_left = 0.0
		for index: int in texts.size():
			_put_cell(row, index, texts[index], widths[index], font, size)
	_trim(row, texts.size())
	# 重排会换掉单元格：着色时按名字现取，不抓旧标签；焦点信号只接一次。
	button.set_meta(&"cell_colors", [idle, selected, disabled])
	if not button.has_meta(&"cell_recolor"):
		button.set_meta(&"cell_recolor", true)
		button.focus_entered.connect(_recolor.bind(button))
		button.focus_exited.connect(_recolor.bind(button))
	_recolor(button)
	var name: float = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var columns: float = 0.0
	for width: float in widths:
		columns += width
	columns += UiScale.px(GAP) * maxf(0.0, widths.size() - 1)
	var frame: float = UiScale.px(
		(
			UiSkinHd.ROW_PADDING.x
			+ UiSkinHd.ICON
			+ UiSkinHd.ICON_GAP
			+ UiSkinHd.ROW_PADDING.z
			+ NAME_GAP
		)
	)
	var least: float = name + columns + frame
	if fixed.size() == texts.size():
		# 定列位：宽 = 左内边距 + 末列左缘 + 末列字宽 + 右侧留给附注签的位置。
		var k: float = UiScale.factor / 1.5
		var last: float = fixed[-1]
		# 直接定宽（不取 max）：先前按最宽文字排过一次时留下的大宽度不能沿用，否则表比确认稿宽三成。
		button.custom_minimum_size.x = name_left() + (last + FIXED_TAIL) * k + widths[-1]
	else:
		button.custom_minimum_size.x = maxf(button.custom_minimum_size.x, least)
	# 最后一行装饰完再建表头：这时各行字号已定，表头与行同一套列宽。
	if ui != null and not ui._buttons.is_empty() and ui._buttons[-1] == button:
		var scale: float = (
			ui.facility_view.layout_scale() if is_instance_valid(ui.facility_view) else 1.5
		)
		header(ui, scale, ParchmentSkin.ink(ui.menu_id, UiSkinHd.SECONDARY, ParchmentSkin.MUTED))


## 定列位：单元格行从名字左缘起排，各列宽到下一列左缘，列内左对齐（数字也左对齐，同确认稿）。
static func _place_fixed(
	row: HBoxContainer, texts: PackedStringArray, fixed: Array, font: Font, size: int
) -> void:
	var k: float = UiScale.factor / 1.5
	# 名字的实际左缘（与表头名字列同一算法，见 _align）。
	var lead: float = name_left()
	var first: float = fixed[0]
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.offset_left = lead + first * k
	row.add_theme_constant_override(&"separation", 0)
	for index: int in texts.size():
		var here: float = fixed[index]
		var width: float = 0.0
		if index + 1 < fixed.size():
			var next: float = fixed[index + 1]
			width = (next - here) * k
		var cell: Label = _put_cell(row, index, texts[index], width, font, size)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


## 行内名字的左缘（行左内边距加图标位）。
static func name_left() -> float:
	return UiScale.px(UiSkinHd.ROW_PADDING.x + UiSkinHd.ICON + UiSkinHd.ICON_GAP)


## 单元格列的表头文字（不含名字列）；没登记时为空。
static func _headers(ui: GameUi) -> PackedStringArray:
	var result: PackedStringArray = []
	if ui == null:
		return result
	var keys: Array = HEADERS.get(String(ui.menu_id), [])
	for index: int in range(1, keys.size()):
		var key: String = keys[index]
		result.append(ui.label(TextRef.ui(key)) if not key.is_empty() else "")
	return result


static func _recolor(button: Button) -> void:
	var row: Node = button.get_node_or_null(NodePath(NODE))
	if row == null or not button.has_meta(&"cell_ids"):
		return
	var ids: Array[StringName] = button.get_meta(&"cell_ids")
	var colors: Array = button.get_meta(&"cell_colors")
	var plain: Color = colors[1] if button.has_focus() else colors[0]
	for index: int in mini(ids.size(), row.get_child_count()):
		var color: Color = colors[2] if button.disabled else plain
		if TINTS.has(ids[index]) and not button.disabled:
			color = TINTS[ids[index]]
		var label: Label = row.get_child(index) as Label
		# RC-411：颜色没变就不再覆盖（行已在树里，每次覆盖都会重排这格的字）。
		if not (
			label.has_theme_color_override(&"font_color")
			and label.get_theme_color(&"font_color") == color
		):
			label.add_theme_color_override(&"font_color", color)


static func _host(node: Node) -> GameUi:
	var current: Node = node
	while current != null and not current is GameUi:
		current = current.get_parent()
	return current as GameUi


## 每列宽度：同一列表里所有行与表头中最宽的文字。
static func column_widths(
	list: Node, font: Font, size: int, headers: PackedStringArray = []
) -> Array[float]:
	var widths: Array[float] = []
	if list == null:
		return widths
	var key: Array = [list.get_instance_id(), Engine.get_process_frames(), font, size, headers]
	if key == _widths_key:
		return _widths_memo.duplicate()
	for sibling: Node in list.get_children():
		if not sibling.has_meta(&"cell_texts"):
			continue
		var texts: PackedStringArray = sibling.get_meta(&"cell_texts")
		for index: int in texts.size():
			while widths.size() <= index:
				widths.append(0.0)
			var width: float = font.get_string_size(texts[index], 0, -1, size).x
			widths[index] = maxf(widths[index], width)
	for index: int in mini(headers.size(), widths.size()):
		widths[index] = maxf(widths[index], font.get_string_size(headers[index], 0, -1, size).x)
	_widths_key = key
	_widths_memo = widths.duplicate()
	return widths


## 表头行：放在列表上方占一行高；文字按第一行的名字位与各单元格的实际位置摆，跟着第一行的位置变动重摆。
static func header(ui: GameUi, scale: float, color: Color) -> void:
	var keys: Array = HEADERS.get(String(ui.menu_id), [])
	var column: VBoxContainer = ui._menu_column
	if keys.is_empty() or ui._buttons.is_empty() or not is_instance_valid(column):
		return
	var first: Button = ui._buttons[0]
	var size: int = first.get_theme_font_size(&"font_size")
	var font: Font = first.get_theme_font(&"font")
	var old: Node = column.get_node_or_null(NodePath(HEADER_NODE))
	if old != null:
		column.remove_child(old)
		old.queue_free()
	var holder: Control = Control.new()
	holder.name = HEADER_NODE
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size.y = 32.0 * scale
	for key: String in keys:
		var label: Label = _cell(
			ui.label(TextRef.ui(key)) if not key.is_empty() else "", 0.0, font, size
		)
		label.add_theme_color_override(&"font_color", color)
		holder.add_child(label)
	(holder.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if COLUMNS.has(String(ui.menu_id)):
		holder.set_meta(&"fixed", true)
		for label: Node in holder.get_children():
			(label as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(holder)
	column.move_child(holder, mini(1, column.get_child_count() - 1))
	# 表头每次重建都换新 holder：先断开第一行上一次绑旧 holder 的重摆，免得旧 holder 释放后
	# 信号仍带着已释放的对象调用（“Cannot convert argument 1 from Object to Object”），也免得重复连接。
	_drop_align(first)
	var align: Callable = _align.bind(holder, first)
	first.item_rect_changed.connect(align)
	holder.item_rect_changed.connect(align)
	align.call_deferred()


static func _drop_align(first: Button) -> void:
	for connection: Dictionary in first.item_rect_changed.get_connections():
		var bound: Callable = connection["callable"]
		if bound.get_method() == &"_align":
			first.item_rect_changed.disconnect(bound)


static func _align(holder: Control, first: Button) -> void:
	if not is_instance_valid(holder) or not is_instance_valid(first):
		return
	var cells: Node = first.get_node_or_null(NodePath(NODE))
	var lead: Label = holder.get_child(0) as Label
	var left: float = name_left()
	lead.global_position = Vector2(first.global_position.x + left, holder.global_position.y)
	lead.size = Vector2(first.size.x * 0.5, holder.size.y)
	for index: int in range(1, holder.get_child_count()):
		var label: Label = holder.get_child(index) as Label
		# 表头里可能另挂底条（HdSubPanel 选船表的 Bar），只排文字。
		if label == null:
			continue
		var source: Control = (
			cells.get_child(index - 1) as Control
			if cells != null and index - 1 < cells.get_child_count()
			else null
		)
		if source == null:
			label.hide()
			continue
		label.show()
		label.global_position = Vector2(source.global_position.x, holder.global_position.y)
		label.size = Vector2(source.size.x, holder.size.y)


## 表头用的新标签（表头整条每次重建，不复用）。
static func _cell(text: String, width: float, font: Font, size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = width
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", size)
	return label


## RC-411：排版每走一遍都会重新 dress；第 index 格已有标签就原地改字与宽度（不删了重建，
## 新标签进树要取主题、重排字），没有才新建。
static func _put_cell(
	row: HBoxContainer, index: int, text: String, width: float, font: Font, size: int
) -> Label:
	var label: Label = row.get_child(index) as Label if index < row.get_child_count() else null
	if label == null:
		# 新标签在进树前配好字体，进树时只取一次主题。
		label = _cell(text, width, font, size)
		row.add_child(label)
		return label
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size.x = width
	label.begin_bulk_theme_override()
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", size)
	label.end_bulk_theme_override()
	return label


## 去掉多出来的格（列数变少时）。
static func _trim(row: HBoxContainer, count: int) -> void:
	while row.get_child_count() > count:
		var extra: Node = row.get_child(row.get_child_count() - 1)
		row.remove_child(extra)
		extra.queue_free()
