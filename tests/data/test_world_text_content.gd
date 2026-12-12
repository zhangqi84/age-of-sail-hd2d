# 需求：REQ-M08-EXPLORE、REQ-M08-WEATHER、REQ-M02-TEXT   验收：ACC-M08-EXPLORE、ACC-X-CONTENT
# 海上/世界提示按中文 MESSAGE.DAT 记录号绑定：用真实内容包格式化，只断言结构与参数，
# 不在仓库复制原版文字。
extends GutTest

var _text: TextService


func before_each() -> void:
	_text = null
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		return
	_text = TextService.load_from(directory.path_join("text"))
	# 原内容读取data；UI覆盖层读取本次待发布源。
	_text._load_directory("res://content/text/ui", true)


func _plain(ref: TextRef) -> String:
	return _text.plain(SeaPresentationRefs.resolve(ref))


func _assert_clean() -> void:
	for item: Dictionary in Diagnostics.history():
		var code: StringName = item["code"]
		assert_false(
			(
				code
				in [
					&"text.missing",
					&"text.variant_missing",
					&"text.argument_missing",
					&"text.argument_type"
				]
			),
			str(item)
		)


## ACC-M08-EXPLORE-C08
func test_treasure_map_confirm_and_coordinates_render_in_one_box() -> void:
	if _text == null:
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_text.set_locale(locale)
		Diagnostics.clear()
		for message: int in [239, 786]:
			assert_false(_plain(TextRef.ui("world.message", [message])).is_empty(), str(message))
		assert_false(_plain(TextRef.ui("world.confirm", [785])).is_empty())
		var coordinates: Dictionary = {
			"latitude": 35, "longitude": 140, "latitude_message": 127, "longitude_message": 129
		}
		var joined: String = _plain(
			TextRef.ui("world.message", [783] + WorldText.locate_args(coordinates))
		)
		var parts: String = ""
		for piece: TextRef in WorldText.locate_args(coordinates):
			parts += _plain(piece)
		assert_eq(joined, parts)
		assert_true(joined.contains("35") and joined.contains("140"), joined)
		_assert_clean()


## ACC-M08-EXPLORE-C40
func test_explore_messages_carry_category_discovery_and_direction_names() -> void:
	if _text == null:
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_text.set_locale(locale)
		Diagnostics.clear()
		var package: Dictionary = _text._packages[String(locale)]
		var bound: Dictionary = package["ui:world.message"]["variants"]
		for selector: String in bound:
			if selector != "783":
				assert_false(_plain(TextRef.ui("world.message", [selector.to_int()])).is_empty())
		# 上面逐号只看非空；带占位符的号此处不传参，参数诊断从这里重新计。
		Diagnostics.clear()
		for value: int in 8:
			var category: String = _plain(WorldText.category(value))
			assert_false(category.is_empty())
			assert_true(
				_plain(TextRef.ui("world.message", [431, WorldText.category(value)])).contains(
					category
				)
			)
		var rumor: Dictionary = {"longitude": 25, "latitude": 40, "west": true, "north": false}
		var line: String = _plain(TextRef.ui("world.message", [492] + WorldText.rumor_args(rumor)))
		for direction: String in ["west", "south"]:
			var name: String = _plain(TextRef.ui("world.direction", [direction]))
			assert_false(name.is_empty())
			assert_true(line.contains(name), line)
		assert_true(line.contains("25") and line.contains("40"), line)
		var reward: String = _plain(TextRef.ui("world.message", [486, "某地", 1234]))
		assert_true(reward.contains("某地") and reward.contains("1,234"), reward)
		var village: String = _plain(
			TextRef.ui("world.confirm", [439] + WorldText.village_landing())
		)
		assert_eq(
			village,
			(
				_plain(TextRef.ui("world.fragment", [439]))
				+ _plain(TextRef.ui("world.fragment", [440]))
			)
		)
		var water: String = _plain(TextRef.ui("world.number", [423, "晨星", 12]))
		assert_true(water.contains("晨星") and water.contains("12"), water)
		_assert_clean()


func test_weather_disease_and_sea_event_families_all_render() -> void:
	if _text == null:
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		_text.set_locale(locale)
		Diagnostics.clear()
		var package: Dictionary = _text._packages[String(locale)]
		for key: String in [
			"weather_warning", "weather_begin", "weather_end", "sea_event", "rats", "scurvy"
		]:
			for selector: String in package["ui:world." + key]["variants"]:
				assert_false(_plain(TextRef.ui("world." + key, [selector.to_int()])).is_empty())
		for key: String in ["storm_lost", "ship_missing", "storm_rescued"]:
			for selector: String in package["ui:world." + key]["variants"]:
				var shown: String = _plain(TextRef.ui("world." + key, [selector.to_int(), "晨星"]))
				assert_true(shown.contains("晨星"), key + selector)
		_assert_clean()
