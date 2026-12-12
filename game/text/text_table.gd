# RC-208：对白里的表格（交易所行情等）。含制表符的行是表格行，制表符分栏；表头原文里连续两个以上
# 空格也算分栏（原版按等宽字节对齐，比例字体下对不齐）。连续的表格行画成一张 RichTextLabel 表：
# 数字栏右对齐，整行空着的不画。
class_name TextTable
extends RefCounted

const TAB: String = "\t"
## 栏间留白（像素，1280 设计单位）。
const PAD: float = 12.0


static func is_row(cells: Array) -> bool:
	for cell: Dictionary in cells:
		if cell["text"] == TAB:
			return true
	return false


## 把这几行画进 body，返回对应的纯文本（rendered 用，栏间仍是制表符）。
static func draw(body: RichTextLabel, rows: Array) -> String:
	var table: Array[Array] = []
	var columns: int = 0
	var plain: PackedStringArray = []
	for cells: Array in rows:
		var row: Array[Array] = _split(cells)
		plain.append(_plain(cells))
		if row.all(func(segment: Array) -> bool: return _text(segment).strip_edges().is_empty()):
			continue
		table.append(row)
		columns = maxi(columns, row.size())
	if table.is_empty():
		return "\n".join(plain)
	body.push_table(columns)
	# 各栏都撑开，按该栏最长文字（全角按两格）分宽度，中文不被挤得折行；整栏都空的隔栏把左右两半分到两边。
	var numeric: Array[bool] = []
	for column: int in columns:
		var longest: int = 0
		var numbers: int = 0
		var words: int = 0
		for row: Array[Array] in table:
			var text: String = _text(row[column]).strip_edges() if column < row.size() else ""
			longest = maxi(longest, _width(text))
			if _is_number(text):
				numbers += 1
			elif not text.is_empty():
				words += 1
		body.set_table_column_expand(column, true, maxi(2, longest + 2), false)
		# 除表头一格外都是数字的栏整栏右对齐，表头跟数字对齐。
		numeric.append(numbers > 0 and words <= 1)
	for row: Array[Array] in table:
		for column: int in columns:
			body.push_cell()
			body.set_cell_padding(Rect2(0, 0, UiScale.px(PAD), 0))
			var segment: Array = row[column] if column < row.size() else []
			var text: String = _text(segment).strip_edges()
			body.push_paragraph(
				HORIZONTAL_ALIGNMENT_RIGHT if numeric[column] else HORIZONTAL_ALIGNMENT_LEFT
			)
			for cell: Dictionary in segment:
				var character: String = cell["text"]
				if character == " " and text.is_empty():
					continue
				var ink: Color = cell["color"]
				body.push_color(ink)
				body.add_text(character)
				body.pop()
			body.pop()
			body.pop()
	body.pop()
	return "\n".join(plain)


## 按制表符分栏；不含制表符的段里连续两个以上空格再分栏。每段去掉首尾空格。
static func _split(cells: Array) -> Array[Array]:
	var tabbed: Array[Array] = [[]]
	for cell: Dictionary in cells:
		if cell["text"] == TAB:
			tabbed.append([])
		else:
			tabbed[tabbed.size() - 1].append(cell)
	var result: Array[Array] = []
	for segment: Array in tabbed:
		var current: Array = []
		var spaces: Array = []
		for cell: Dictionary in segment:
			if cell["text"] == " ":
				spaces.append(cell)
				continue
			if spaces.size() >= 2 and not current.is_empty():
				result.append(current)
				current = []
			elif not current.is_empty():
				current.append_array(spaces)
			spaces = []
			current.append(cell)
		result.append(current)
	return result


## 栏宽权重：全角字（中文）按两格算，数字、空格、横线按一格，免得名字栏分得比价钱栏还窄而折行。
static func _width(text: String) -> int:
	var width: int = 0
	for index: int in text.length():
		width += 2 if text.unicode_at(index) > 0xFF else 1
	return width


## 数字或原版“不卖”的“----”。
static func _is_number(text: String) -> bool:
	return text.is_valid_int() or (not text.is_empty() and text.replace("-", "").is_empty())


static func _text(segment: Array) -> String:
	var text: String = ""
	for cell: Dictionary in segment:
		var character: String = cell["text"]
		text += character
	return text


static func _plain(cells: Array) -> String:
	var text: String = ""
	for cell: Dictionary in cells:
		var character: String = cell["text"]
		text += character
	return text
