# REQ-M13-NAME：中文MAIN.EXE 35935..35C30；117 selector。
# SHA5854c3fc，完整SHA见docs/inputs/original-files.sha256。
# 与13×12普通菜单无关；现代布局只映射selector，不复制原版坐标。
class_name NameSelector
extends RefCounted
const SELECTOR_COUNT: int = 117
const PAGE_SIZE: int = 60
const BLANK: String = "　"  # 原码8130。
var capacity: int
var text: String = ""
var cursor: int = 0
var selector: int = 10
var category: int = 10
var alternative: bool = false
var page: int = 0
# 注入的字类为 {selector: [普通范围String, 备选范围String]}。
var categories: Dictionary = {}


func _init(cells: int = 6, tables: Dictionary = {}) -> void:
	capacity = maxi(1, cells)
	categories = tables.duplicate(true)


func candidates() -> String:
	var ranges: Array = categories.get(category, [])
	if ranges.is_empty():
		return ""
	var value: String = ranges[mini(1 if alternative else 0, ranges.size() - 1)]
	return value


func page_text() -> String:
	if is_original():
		var result: String = ""
		for item: Dictionary in page_items():
			var character: String = item.unicode if item.get("unicode") is String else "□"
			result += character
		return result
	return candidates().substr(page * PAGE_SIZE, PAGE_SIZE)


func is_original() -> bool:
	return categories.get("schema", 0) == 1 and categories.has("tables")


func current_table() -> Dictionary:
	if alternative:
		return categories.get("common_alternative", {})
	for table: Dictionary in categories.get("tables", []):
		var value: int = table.get("selector", -1)
		if value == category:
			return table
	return {}


func page_items() -> Array:
	if not is_original():
		return []
	var pages: Array = current_table().get("pages", [])
	return pages[page] if page >= 0 and page < pages.size() else []


func candidate_selectable(index: int) -> bool:
	var items: Array = page_items()
	if index < 0 or index >= items.size():
		return false
	var item: Dictionary = items[index]
	if not item.get("unicode") is String:
		return false
	var character: String = item.unicode
	return item.get("selectable", false) and character.length() == 1


func _turn_page(direction: String) -> void:
	if is_original():
		var transitions: Array = current_table().get("page_transitions", [])
		if page >= 0 and page < transitions.size():
			var transition: Dictionary = transitions[page]
			page = transition.get(direction, page)
	elif direction == "previous":
		page = maxi(0, page - 1)
	else:
		page = mini(maxi(0, (candidates().length() - 1) / PAGE_SIZE), page + 1)


func activate(value: int) -> Choice:
	if value < 0 or value >= SELECTOR_COUNT:
		return null
	selector = value
	match value:
		0:
			var result: Choice = Choice.answer(2)
			result.cancelled = true
			return result
		1:
			alternative = true if is_original() else not alternative
			page = 0
		2:
			var trimmed: String = text
			while trimmed.ends_with(BLANK):
				trimmed = trimmed.left(-1)
			var result: Choice = Choice.answer(3 if trimmed.is_empty() else 1)
			result.text = trimmed
			return result
		5:
			cursor = maxi(0, cursor - 1)
		6:
			if cursor < text.length() and cursor < capacity - 1:
				cursor += 1
		7:
			write(BLANK)
		_:
			if value >= 10 and value <= 29:
				category = value
				page = 0
				if is_original():
					alternative = false
			elif value >= 30 and value <= 89:
				var index: int = value - 30
				if is_original():
					if candidate_selectable(index):
						var item: Dictionary = page_items()[index]
						var character: String = item.unicode
						write(character)
				elif index < page_text().length():
					write(page_text().substr(index, 1))
			elif value == 90:
				_turn_page("previous")
			elif value >= 91:
				_turn_page("next")
	return null


func write(character: String) -> void:
	if character.length() != 1:
		return
	var code: int = character.unicode_at(0)
	if code < 32 or (code >= 127 and code <= 159):
		return
	text = text.left(cursor) + character + text.substr(cursor + 1)
	text = text.left(capacity)
	cursor = mini(capacity - 1, cursor + 1)


func switch_region() -> void:
	# 中文NAME-EDGE：Esc1Bh/ASCII 0 30h切10/30，不取消。
	selector = 30 if selector < 30 else 10


static func synthetic_tables() -> Dictionary:
	# 明确为非原版字表；20字类/两个范围仅供控件与分页演示。
	var result: Dictionary = {}
	for value: int in range(10, 30):
		result[value] = ["甲乙丙丁船長若昂".repeat(9), "天地海風".repeat(16)]
	return result
