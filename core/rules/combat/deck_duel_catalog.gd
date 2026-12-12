# 甲板读招单挑的内容表（docs/design/duel-deck.md §2–§7）：牌、牌池、主角、名器、BOSS、性格与参数。
# 默认读 content/duel/deck_duel.json；测试与内容包可传入别的表（R9：代码不写死牌种、主角与名器的数量与键）。
# 内容表里只存文案键（ui:duel.deck.*，主导 11-11）：牌名、主角特技专属奥义名、名器名、BOSS 名、text 段各句。
# 建表时按当前语言换成文字（text_lookup 由界面层接 TextService；没接时直接读简体界面包），换语言后 use_text 重建默认表。
class_name DeckDuelCatalog
extends RefCounted

const DEFAULT_PATH: String = "res://content/duel/deck_duel.json"
const KEY_PREFIX: String = "ui:duel.deck."
const FALLBACK_TEXT: String = "res://content/text/ui/zh_hans.json"

static var _default: DeckDuelCatalog
## 文案键 → 模板（{0:s} 等占位原样）；查不到返回空串。界面层接 TextService.template。
static var text_lookup: Callable
static var _fallback: Dictionary = {}

var params: Dictionary = {}
var cards: Dictionary = {}
var pool: Dictionary = {}
var hand_order: Array = []
var level_card: StringName = &"thrust"
var heroes: Dictionary = {}
var gear: Dictionary = {}
var bosses: Dictionary = {}
var personas: Dictionary = {}
## 界面文字（notes、effects、sources、tells、ui），建表时已由文案键换成当前语言的文字。
var text: Dictionary = {}


static func load_default() -> DeckDuelCatalog:
	if _default == null:
		_default = from_file(DEFAULT_PATH)
	return _default


static func from_file(path: String) -> DeckDuelCatalog:
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	if not parsed is Dictionary:
		Diagnostics.warn(&"duel.deck_catalog_invalid", {"path": path})
		return null
	var table: Dictionary = parsed
	return from_dict(table)


## 接上文案服务（换语言后再调一次）：之后建的表按它取字，默认表重建。
static func use_text(service: TextService) -> void:
	text_lookup = Callable(service, &"template") if service != null else Callable()
	_default = null


static func from_dict(source: Dictionary) -> DeckDuelCatalog:
	var resolved: Variant = _resolve(source.duplicate(true))
	var table: Dictionary = resolved
	var catalog: DeckDuelCatalog = DeckDuelCatalog.new()
	catalog.params = table.get("params", {})
	catalog.cards = table.get("cards", {})
	catalog.pool = table.get("pool", {})
	catalog.hand_order = table.get("hand_order", [])
	catalog.level_card = StringName(str(table.get("level_card", "thrust")))
	catalog.heroes = table.get("heroes", {})
	catalog.gear = table.get("gear", {})
	catalog.bosses = table.get("bosses", {})
	catalog.personas = table.get("personas", {})
	catalog.text = table.get("text", {})
	return catalog


## 整数参数；JSON 数字一律按整数取。
func param(key: String, fallback: int = 0) -> int:
	return number(params, key, fallback)


func card(key: StringName) -> Dictionary:
	var row: Variant = cards.get(String(key))
	return row if row is Dictionary else {}


func hero(person_key: StringName) -> Dictionary:
	var row: Variant = heroes.get(String(person_key))
	return row if row is Dictionary else {}


func gear_row(item_key: StringName) -> Dictionary:
	var row: Variant = gear.get(String(item_key))
	return row if row is Dictionary else {}


func boss(key: StringName) -> Dictionary:
	var row: Variant = bosses.get(String(key))
	return row if row is Dictionary else {}


func persona(key: StringName) -> Dictionary:
	var row: Variant = personas.get(String(key))
	return row if row is Dictionary else {}


## 整副牌（按 pool 展开，顺序同内容表）。
func deck() -> Array[StringName]:
	var result: Array[StringName] = []
	for key: Variant in pool:
		for _count: int in number(pool, str(key), 0):
			result.append(StringName(str(key)))
	return result


func card_name(key: StringName) -> String:
	return str(card(key).get("name", String(key)))


static func number(row: Dictionary, key: String, fallback: int = 0) -> int:
	var value: Variant = row.get(key, fallback)
	if value is int:
		return value
	if value is float:
		var real: float = value
		return roundi(real)
	return fallback


## 界面文字：text[group][key]，占位 {0:s}（或 {0}）依次替换；找不到时返回键名。
func say(group: String, key: String, arguments: Array = []) -> String:
	var rows: Variant = text.get(group)
	var line: String = key
	if rows is Dictionary:
		var table: Dictionary = rows
		line = str(table.get(key, key))
	return fill(line, arguments)


## 讲场地的文案：ashore（单挑舞台不是甲板）且表里有“<键>_land”时取陆上说法，否则照原句（RC-340）。
func say_place(ashore: bool, group: String, key: String, arguments: Array = []) -> String:
	var rows: Variant = text.get(group)
	if ashore and rows is Dictionary:
		var table: Dictionary = rows
		if table.has(key + "_land"):
			return say(group, key + "_land", arguments)
	return say(group, key, arguments)


## 按文案键取一行字（新手引导等不在内容表里的文字用）；查不到时返回键名。
static func line_of(identifier: String, arguments: Array = []) -> String:
	var found: String = _lookup(identifier)
	return fill(found if not found.is_empty() else identifier, arguments)


## 占位 {0:s}（或 {0}）依次替换成参数。
static func fill(line: String, arguments: Array) -> String:
	var holes: RegEx = RegEx.create_from_string("\\{(\\d+)(:[^{}]*)?\\}")
	var result: String = ""
	var cursor: int = 0
	for found: RegExMatch in holes.search_all(line):
		result += line.substr(cursor, found.get_start() - cursor)
		var index: int = int(found.get_string(1))
		result += str(arguments[index]) if index < arguments.size() else found.get_string()
		cursor = found.get_end()
	return result + line.substr(cursor)


## 把表里所有文案键（ui:duel.deck.*）换成文字；查不到的键原样留着（界面上看得出漏了哪条）。
static func _resolve(node: Variant) -> Variant:
	if node is String:
		var value: String = node
		if not value.begins_with(KEY_PREFIX):
			return value
		var found: String = _lookup(value)
		return found if not found.is_empty() else value
	if node is Array:
		var list: Array = node
		for index: int in list.size():
			list[index] = _resolve(list[index])
		return list
	if node is Dictionary:
		var rows: Dictionary = node
		for key: Variant in rows.keys():
			rows[key] = _resolve(rows[key])
		return rows
	return node


static func _lookup(identifier: String) -> String:
	if text_lookup.is_valid():
		var line: Variant = text_lookup.call(StringName(identifier))
		return str(line)
	if _fallback.is_empty():
		var parsed: Variant = JSON.parse_string(PackFiles.read_text(FALLBACK_TEXT))
		if parsed is Dictionary:
			var document: Dictionary = parsed
			var entries: Variant = document.get("entries", {})
			if entries is Dictionary:
				_fallback = entries
	var entry: Variant = _fallback.get(identifier)
	if entry is Dictionary:
		var row: Dictionary = entry
		return str(row.get("text", ""))
	return ""
