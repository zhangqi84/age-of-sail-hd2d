# A0 分列表格（用户 2026-11-10 选 A）：表头底条（table.header）、固定列宽、数字右对齐、增减标记列。
# 口径沿用 RC-271 的 HdRowCells（用户 11-10：对齐、工整、属性变化上下对齐）：
# 每列宽取表头与所有行里最宽的那格，各行与表头用同一套列宽；增减拆成标记一列（▲▼）、差值一列，
# 相同时两格留空占位；增多深绿、减少红褐。第一列（名字）左对齐、占满剩余宽度，放不下时省略。
class_name HdTable
extends VBoxContainer

const GAP: float = 18.0
const PAD: float = 24.0
const SIZE: int = 26
const UP: Color = Color8(38, 104, 46)
const DOWN: Color = Color8(150, 50, 36)
## 单元格内容：字符串照写；以 ▲ / ▼ 开头的标记格着色；相邻差值格跟随标记的颜色。
const MARK_UP: String = "▲"
const MARK_DOWN: String = "▼"

var _art: ArtResolver
var _k: float = 1.0
var _headers: PackedStringArray = []
var _rows: Array[PackedStringArray] = []


static func make(
	art: ArtResolver, headers: PackedStringArray, rows: Array[PackedStringArray], k: float
) -> HdTable:
	var table: HdTable = HdTable.new()
	table._art = art
	table._k = k
	table._headers = headers
	table._rows = rows
	table.add_theme_constant_override(&"separation", 0)
	table._build()
	return table


## 各列宽（不含第一列名字）：表头与所有行里最宽的那格。
func column_widths(font: Font, size: int) -> Array[float]:
	var widths: Array[float] = []
	var all: Array[PackedStringArray] = [_headers]
	all.append_array(_rows)
	for cells: PackedStringArray in all:
		for index: int in range(1, cells.size()):
			while widths.size() < index:
				widths.append(0.0)
			var width: float = font.get_string_size(cells[index], 0, -1, size).x
			widths[index - 1] = maxf(widths[index - 1], width)
	return widths


func _build() -> void:
	var font: Font = UiSkinHd.font(false)
	var size: int = TextFit.font_size(SIZE, _k)
	var widths: Array[float] = column_widths(font, size)
	var head: PanelContainer = PanelContainer.new()
	head.name = "HdTableHeader"
	var style: StyleBox = StyleBoxEmpty.new()
	if HdWidgets.has_cut(_art, "table.header"):
		var strip: StyleBoxTexture = UiSkin.box(_art, &"hd2d.table.header")
		strip.set_content_margin_all(0)
		style = strip
	head.add_theme_stylebox_override(&"panel", style)
	add_child(head)
	_row(head, _headers, widths, ParchmentSkin.MUTED, true)
	for cells: PackedStringArray in _rows:
		var line: Control = Control.new()
		line.custom_minimum_size.y = 56 * _k
		add_child(line)
		var holder: MarginContainer = MarginContainer.new()
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.add_child(holder)
		_row(holder, cells, widths, ParchmentSkin.INK, false)


func _row(
	parent: Control, cells: PackedStringArray, widths: Array[float], ink: Color, bold: bool
) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Cells"
	row.add_theme_constant_override(&"separation", roundi(GAP * _k))
	parent.add_child(row)
	var pad: Control = Control.new()
	pad.custom_minimum_size.x = PAD * _k
	row.add_child(pad)
	var tint: Color = ink
	for index: int in cells.size():
		var text: String = cells[index]
		var color: Color = ink
		if text.begins_with(MARK_UP):
			tint = UP
			color = UP
		elif text.begins_with(MARK_DOWN):
			tint = DOWN
			color = DOWN
		elif index > 0 and _follows_mark(cells, index):
			color = tint
		var label: Label = HdWidgets.line(row, text, SIZE, color, _k, bold)
		if index == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			TextFit.apply(label, TextFit.Mode.ELLIPSIS)
		else:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			label.custom_minimum_size.x = widths[index - 1] if index - 1 < widths.size() else 0.0
	var tail: Control = Control.new()
	tail.custom_minimum_size.x = PAD * _k
	row.add_child(tail)


## 差值格：紧跟在一个非空标记格之后。
static func _follows_mark(cells: PackedStringArray, index: int) -> bool:
	var before: String = cells[index - 1]
	return before.begins_with(MARK_UP) or before.begins_with(MARK_DOWN)
