# 需求：REQ-M02-TEXT   验收：ACC-M02-TEXT
extends GutTest


func before_each() -> void:
	Diagnostics.clear()


func test_numeric_width_and_parameter_negation() -> void:
	var args: Array = [-3, 0x80000000, -1]
	assert_eq(TextFormat.argument("05d", args, 0), "000-3")
	var after_neg: int = args[0]
	assert_eq(after_neg, 3)
	assert_eq(TextFormat.argument("d", args, 0), "3")
	assert_eq(TextFormat.argument("ld", args, 1), "-2147483648")
	var after_wide_neg: int = args[1]
	assert_eq(after_wide_neg, 0x80000000)
	assert_eq(TextFormat.argument("u", args, 2), "65535")
	assert_eq(TextFormat.argument("lu", args, 2), "4294967295")
	assert_eq(TextFormat.argument(".1d", [123], 0), "123")
	assert_eq(TextFormat.argument("w", [42], 0), "４２")


func test_string_byte_width_and_precision() -> void:
	assert_eq(TextFormat.argument("5s", ["甲乙"], 0), " 甲乙")
	# 原版先按未截断长度计算补空格，再按字节精度截断。
	assert_eq(TextFormat.argument("5.2s", ["甲乙"], 0), " 甲")
	assert_eq(TextFormat.argument("-5s", ["甲乙"], 0), "甲乙 ")
	assert_eq(TextFormat.argument("c", [0x141], 0), "A")
	assert_eq(TextFormat.argument("q", [], 0), "q")


func test_loading_fallback_and_control_positions() -> void:
	var service: TextService = TextService.load_from("res://tests/oracles/text/locales")
	assert_eq(service.locale(), &"zh_Hans")
	assert_has(service.available_locales(), &"zh_Hant")
	var result: FormattedText = service.format(TextRef.of(&"fixture", [12]))
	assert_eq(result.text, "值12后")
	assert_eq(result.controls.size(), 1)
	assert_eq(result.controls[0].at, 3)
	assert_eq(result.controls[0].kind, TextControl.Kind.COLOR)
	assert_eq(service.plain(TextRef.of(&"fallback")), "原文")
	assert_eq(Diagnostics.history().size(), 2)
	service.set_locale(&"zh_Hant")
	assert_eq(service.locale(), &"zh_Hant")
	assert_eq(service.plain(TextRef.of(&"absent")), "absent")
	var code: StringName = Diagnostics.history()[-1]["code"]
	assert_eq(code, &"text.missing")


func test_nested_text_references() -> void:
	var service: TextService = TextService.load_from("res://tests/oracles/text/locales")
	var name: TextRef = TextRef.of(&"name")
	var ref: TextRef = TextRef.of(&"nested", [name])
	assert_eq(service.plain(ref), "姓名甲")
	assert_true(ref.args[0] is TextRef)


func test_negation_does_not_escape_one_format_call() -> void:
	var service: TextService = TextService.load_from("res://tests/oracles/text/locales")
	var ref: TextRef = TextRef.of(&"fixture", [-3])
	assert_eq(service.plain(ref), "值-3后")
	assert_eq(service.plain(ref), "值-3后")
	var original: int = ref.args[0]
	assert_eq(original, -3)


func test_local_negation_and_loading_diagnostic_once() -> void:
	var service: TextService = TextService.load_from("res://tests/oracles/text/controls")
	assert_eq(Diagnostics.history().size(), 1)
	var ref: TextRef = TextRef.of(&"twice", [-3])
	assert_eq(service.plain(ref), "-3/3")
	assert_eq(service.plain(ref), "-3/3")
	for iteration: int in range(3):
		assert_eq(service.plain(TextRef.of(&"other")), "甲")
	assert_eq(Diagnostics.history().size(), 1)


## RC-243：自定义船名已带“号”时模板不再加一个；原版船名和数字不受影响，控制位置跟着前移。
func test_ship_name_suffix_is_not_doubled() -> void:
	var service: TextService = TextService.load_from("res://tests/oracles/text/locales")
	assert_eq(service.plain(TextRef.of(&"ship", ["圣玛丽亚"])), "圣玛丽亚号失事了")
	assert_eq(service.plain(TextRef.of(&"ship", ["绘图号"])), "绘图号失事了")
	assert_eq(service.plain(TextRef.of(&"ship", ["新造一號"])), "新造一號失事了", "简繁混用")
	assert_eq(service.plain(TextRef.of(&"ship_number", [1])), "1号舰")
	var result: FormattedText = service.format(TextRef.of(&"ship", ["绘图号"]))
	assert_eq(result.controls[0].at, 3, "“失”紧跟船名")


## CONTENT-3：偏好语言码按已加载语言包匹配，语言列表显示各包自称；找不到退回简体。
func test_package_for_and_self_name_follow_loaded_packages() -> void:
	var service: TextService = TextService.load_from("res://content/text")
	assert_eq(service.package_for("zh_hant"), &"zh_Hant")
	assert_eq(service.package_for("zh_hans"), &"zh_Hans")
	assert_eq(service.package_for("en"), &"zh_Hans", "没有英文包时退回简体")
	assert_eq(service.self_name(&"zh_Hans"), "简体中文")
	assert_eq(service.self_name(&"zh_Hant"), "繁體中文")
	assert_eq(service.self_name(&"xx"), "xx")
