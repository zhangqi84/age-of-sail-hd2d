# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
extends GutTest
## 按 tests/oracles/text/menu_text_bindings.json 核对游戏实际加载的界面文案包。
## 核对数据只含 ID、序号和 SHA；这里不重新实现文案绑定，直接读 TextService 加载结果。

const ORACLE: String = "res://tests/oracles/text/menu_text_bindings.json"
const MENU_PREFIX: String = "dos-zh:MENU.DAT:byte:"
const LOCALES: Array[StringName] = [&"zh_Hans", &"zh_Hant"]

var _oracle: Dictionary = {}
var _service: TextService = null
## 核对数据里“游戏菜单键 -> 文本 ID”（来自 menus[].entries[]）
var _expected: Dictionary[String, String] = {}


func before_each() -> void:
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(ORACLE))
	assert_true(parsed is Dictionary, "核对数据应可解析")
	_oracle = parsed if parsed is Dictionary else {}
	_service = TextService.new()
	_service._load_directory("res://content/text/ui", true)
	_expected.clear()
	var menus: Array = _oracle.get("menus", [])
	for menu: Dictionary in menus:
		var entries: Array = menu["entries"]
		for entry: Dictionary in entries:
			var keys: Array = entry["ui_keys"]
			for key: String in keys:
				_expected[key] = entry["text_id"]


func _int(value: Variant) -> int:
	var number: float = value
	return int(number)


func _text_id_of(entry: Dictionary) -> String:
	var text_id: Variant = entry.get("text_id", "")
	if text_id is String:
		var found: String = text_id
		return found
	return ""


func _bound_text_id(locale: StringName, key: String) -> String:
	_service.set_locale(locale)
	return _text_id_of(_service._entry(StringName(key)))


## ACC-M13-INPUT-C10
func test_oracle_has_no_problems_and_summary_matches_rows() -> void:
	var summary: Dictionary = _oracle["summary"]
	var problems: Array = _oracle["problems"]
	var menus: Array = _oracle["menus"]
	var commands: Array = _oracle["commands"]
	assert_eq(problems.size(), 0, "核对数据问题数")
	assert_eq(_int(summary["problems"]), 0)
	assert_eq(menus.size(), _int(summary["menus"]))
	assert_eq(commands.size(), _int(summary["commands"]))
	assert_eq(_expected.size(), _int(summary["ui_keys"]), "游戏菜单键总数")
	assert_eq(_int(summary["english_index_differences"]), 0)
	assert_eq(_int(summary["selector_differences"]), 0)


## ACC-M13-INPUT-C10
func test_every_oracle_menu_key_exists_and_resolves_to_oracle_text_id_in_both_locales() -> void:
	assert_gt(_expected.size(), 0)
	for locale: StringName in LOCALES:
		for key: String in _expected:
			var actual: String = _bound_text_id(locale, key)
			assert_eq(actual, _expected[key], "%s / %s" % [locale, key])


## ACC-M13-INPUT-C10
func test_game_has_no_menu_key_missing_from_oracle() -> void:
	for locale: StringName in LOCALES:
		var package: Dictionary = _service._packages[String(locale)]
		for key: String in package:
			var entry: Dictionary = package[key]
			if _text_id_of(entry).begins_with(MENU_PREFIX):
				assert_true(_expected.has(key), "核对数据缺游戏菜单键：%s" % key)


## ACC-M13-INPUT-C10
func test_menu_entries_follow_entry_order_and_commands_match_menu_index() -> void:
	var location: Dictionary[String, Vector2i] = {}
	var menus: Array = _oracle["menus"]
	for menu: Dictionary in menus:
		var entries: Array = menu["entries"]
		assert_eq(entries.size(), _int(menu["entry_count"]), "菜单 %s 条目数" % menu["menu"])
		for index: int in entries.size():
			var entry: Dictionary = entries[index]
			assert_eq(_int(entry["entry"]), index)
			location[entry["text_id"]] = Vector2i(_int(menu["menu"]), index)
	var commands: Array = _oracle["commands"]
	for command: Dictionary in commands:
		var id: String = command["stable_id"]
		var chinese: Dictionary = command["chinese"]
		var english: Dictionary = command["english"]
		var chinese_id: String = chinese["text_id"]
		assert_true(location.has(chinese_id), id)
		if not location.has(chinese_id):
			continue
		var at: Vector2i = location[chinese_id]
		assert_eq(at.x, _int(command["menu"]), "%s 菜单号" % id)
		assert_eq(at.y, _int(chinese["index"]), "%s 中文序号" % id)
		assert_eq(_int(english["index"]), _int(chinese["index"]), "%s 中英文序号" % id)
		assert_eq(_int(command["selector"]), _int(chinese["index"]), "%s 选择序号" % id)
		var index_differs: bool = command["index_differs"]
		assert_false(index_differs, id)
		var selector_differs: bool = command["selector_differs"]
		assert_false(selector_differs, id)
		var keys: Array = command["ui_keys"]
		assert_gt(keys.size(), 0, "%s 应绑定游戏菜单键" % id)
		for locale: StringName in LOCALES:
			for key: String in keys:
				assert_eq(_bound_text_id(locale, key), chinese_id, "%s %s" % [id, key])
