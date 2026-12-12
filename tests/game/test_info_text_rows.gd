# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# CITY-9、NAV-19：港口情报、国家情报不把数组原样打印，改为逐国一行（只改显示）。
extends GutTest

var _text: TextService


func test_port_info_lists_support_per_nation() -> void:
	var ref: TextRef = ModernUiRefs.resolve(
		TextRef.ui("lodge.port_info", [99, [40, 25, 0], 1]), GameState.new(), null
	)
	var shown: String = _format(ref)
	assert_false(shown.contains("["), "不出现数组括号")
	assert_true(shown.contains("40%"))
	assert_true(shown.contains("25%"))
	assert_eq(shown.count("%"), 3, "每国一行")


func test_national_info_offsets_and_marks() -> void:
	var allied: Array[bool] = [false, true, false]
	var blockaded: Array[bool] = [false, false, true]
	var relations: Array[int] = [100, 50, 20]
	var ref: TextRef = ModernUiRefs.resolve(
		TextRef.ui("guild.national_info", [0, 1234, 130, relations, allied, blockaded]),
		GameState.new(),
		null
	)
	var shown: String = _format(ref)
	assert_false(shown.contains("["), "不出现数组括号")
	assert_false(shown.contains("true"))
	assert_true(shown.contains("友好度：30"), "友好度按原版减 100")
	assert_true(shown.contains("　20　同盟"), "关系减 30，同盟标记跟在后面")
	assert_true(shown.contains("　-10　封锁"))
	assert_false(shown.contains("　70"), "对自己那一项不列")


func test_lines_nest_by_halves() -> void:
	var rows: Array = []
	for index: int in 40:
		rows.append(str(index))
	var joined: Variant = ModernUiRefs._lines(rows)
	assert_true(joined is TextRef)
	var ref: TextRef = joined
	var shown: String = _format(ref)
	assert_eq(shown.split("\n").size(), 40, "国家多也不超过格式化嵌套上限")


func _format(ref: TextRef) -> String:
	if _text == null:
		var raw: Dictionary = JSON.parse_string(
			PackFiles.read_text("res://content/text/ui/zh_hans.json")
		)
		_text = TextService.new()
		_text._packages = {"zh_Hans": raw["entries"]}
	return _text.plain(ref)


## UI-16：发现卡有现代方图 discovery:<id> 时显示（不受原版色表限制），没登记就不取图。
func test_discovery_picture_only_when_registered() -> void:
	var root: String = "user://test_discovery_picture"
	DirAccess.make_dir_recursive_absolute(root.path_join("shared/discoveries"))
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	assert_eq(image.save_png(root.path_join("shared/discoveries/0.png")), OK)
	var file: FileAccess = FileAccess.open(root.path_join("shared/index.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": {"discovery:0": "discoveries/0.png"}}))
	file.close()
	var previous: ArtResolver = InfoWindow.art
	InfoWindow.art = ArtResolver.new("res://data", root)
	assert_not_null(InfoWindow.discovery_picture(0))
	assert_null(InfoWindow.discovery_picture(1), "未交付的发现物不取图")
	assert_null(InfoWindow.discovery_picture(-1))
	InfoWindow.art = previous
