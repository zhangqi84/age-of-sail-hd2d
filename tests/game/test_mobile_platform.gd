# 需求：REQ-M13-NAME   验收：ACC-X-DEVICE、ACC-X-NAME-ZH、ACC-X-PORTABLE
# #209：安全区注入、设备分级与软键盘覆盖层的无头测试；真机行为见mobile-device-checklist.md。
extends HdReleaseTest

const GIB: int = 1024 * 1024 * 1024


class FakeKeyboardPlatform:
	extends PlatformServices
	var reply: String = ""
	var requests: Array[Array] = []

	func storage() -> SaveBackend:
		return MemorySaveBackend.new()

	func supports_quit() -> bool:
		return false

	func button_layout() -> StringName:
		return &"touch"

	func device_tier() -> int:
		return 1

	func supports_text_input() -> bool:
		return true

	func show_text_input(
		initial: String, max_chars: int = 0, captions: PackedStringArray = PackedStringArray()
	) -> String:
		requests.append([initial, max_chars, captions])
		await (Engine.get_main_loop() as SceneTree).process_frame
		return reply


var shown: Array[Array] = []
var hidden: int = 0


func before_each() -> void:
	await super.before_each()
	shown.clear()
	hidden = 0


func after_each() -> void:
	DisplayLayout.reset_safe_area_source()
	await super.after_each()


func test_safe_rect_maps_notch_area_into_viewport() -> void:
	# 横屏刘海机：左侧刘海141px、底部手势条21px，viewport为屏幕一半。
	var rect: Rect2 = DisplayLayout.safe_rect_from(
		Vector2(1266, 585), Rect2i(141, 0, 2250, 1149), Vector2i(2532, 1170), true
	)
	assert_eq(rect, Rect2(70.5, 0, 1125, 574.5))


func test_safe_rect_desktop_or_missing_data_uses_full_viewport() -> void:
	var viewport: Vector2 = Vector2(1280, 800)
	var full: Rect2 = Rect2(Vector2.ZERO, viewport)
	assert_eq(
		DisplayLayout.safe_rect_from(
			viewport, Rect2i(10, 10, 100, 100), Vector2i(1920, 1080), false
		),
		full
	)
	assert_eq(DisplayLayout.safe_rect_from(viewport, Rect2i(), Vector2i(1920, 1080), true), full)
	assert_eq(
		DisplayLayout.safe_rect_from(viewport, Rect2i(0, 0, 10, 10), Vector2i.ZERO, true), full
	)
	# 安全区落在屏幕外属异常数据，不能让界面尺寸变成零。
	assert_eq(
		DisplayLayout.safe_rect_from(viewport, Rect2i(5000, 0, 10, 10), Vector2i(1920, 1080), true),
		full
	)


func test_safe_rect_is_clipped_to_viewport() -> void:
	var rect: Rect2 = DisplayLayout.safe_rect_from(
		Vector2(100, 100), Rect2i(-20, 0, 120, 120), Vector2i(100, 100), true
	)
	assert_eq(rect, Rect2(0, 0, 100, 100))


func test_injected_safe_area_source_drives_safe_rect_and_resets() -> void:
	var viewport: Vector2 = Vector2(1266, 585)
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(141, 0, 2250, 1149), Vector2i(2532, 1170), true]
	)
	assert_eq(DisplayLayout.safe_rect(viewport), Rect2(70.5, 0, 1125, 574.5))
	DisplayLayout.reset_safe_area_source()
	# 无头桌面没有移动端特性，复位后回到完整viewport。
	assert_eq(DisplayLayout.safe_rect(viewport), Rect2(Vector2.ZERO, viewport))


func test_invalid_safe_area_source_falls_back_to_display_server() -> void:
	var viewport: Vector2 = Vector2(640, 400)
	DisplayLayout.set_safe_area_source(func() -> Array: return ["bad"])
	assert_eq(DisplayLayout.safe_rect(viewport), Rect2(Vector2.ZERO, viewport))


func test_device_tier_is_conservative() -> void:
	var mobile: String = "mobile"
	assert_eq(MobilePlatformServices.tier_for(-1, "Adreno (TM) 740", mobile), 0, "内存未知按低档")
	assert_eq(MobilePlatformServices.tier_for(2 * GIB, "Adreno (TM) 740", mobile), 0)
	assert_eq(MobilePlatformServices.tier_for(8 * GIB, "Adreno (TM) 740", "gl_compatibility"), 0)
	assert_eq(MobilePlatformServices.tier_for(4 * GIB, "Mali-G52 MC2", mobile), 0)
	assert_eq(MobilePlatformServices.tier_for(4 * GIB, "PowerVR Rogue GE8320", mobile), 0)
	assert_eq(MobilePlatformServices.tier_for(4 * GIB, "Adreno (TM) 740", mobile), 1, "内存不足6G不升高档")
	assert_eq(MobilePlatformServices.tier_for(8 * GIB, "Unknown GPU", mobile), 1, "未知GPU按中档")
	assert_eq(MobilePlatformServices.tier_for(8 * GIB, "Adreno (TM) 740", mobile), 2)
	assert_eq(MobilePlatformServices.tier_for(6 * GIB, "Apple A15 GPU", mobile), 2)
	assert_eq(MobilePlatformServices.tier_for(12 * GIB, "Mali-G710 MC10", mobile), 2)


func test_device_tier_reads_injected_probes() -> void:
	var platform: MobilePlatformServices = MobilePlatformServices.new()
	platform.memory_info = func() -> Dictionary: return {"physical": 8 * GIB}
	platform.adapter_name = func() -> String: return "Adreno (TM) 750"
	platform.rendering_method = func() -> String: return "mobile"
	assert_eq(platform.device_tier(), 2)
	platform.memory_info = func() -> Dictionary: return {}
	assert_eq(platform.device_tier(), 0)


func test_headless_mobile_has_no_soft_keyboard_and_returns_empty_async() -> void:
	var platform: MobilePlatformServices = MobilePlatformServices.new()
	assert_false(platform.supports_text_input())
	var text: String = await platform.show_text_input("甲", 6)
	assert_eq(text, "")
	assert_null(platform.active_text_input())


func test_base_platform_text_input_is_async_and_empty() -> void:
	var text: String = await DesktopPlatformServices.new().show_text_input("甲", 6)
	assert_eq(text, "")
	assert_false(DesktopPlatformServices.new().supports_text_input())


func test_soft_keyboard_overlay_confirms_truncated_text() -> void:
	var platform: MobilePlatformServices = _fake_mobile()
	var result: Array[String] = []
	_collect(platform, "船", 6, result)
	await get_tree().process_frame
	var overlay: MobileTextInput = platform.active_text_input()
	assert_not_null(overlay)
	assert_eq(shown.size(), 1)
	var first_call: Array = shown[0]
	var first_text: String = first_call[0]
	var first_limit: int = first_call[3]
	assert_eq(first_text, "船")
	assert_eq(first_limit, 6, "最大长度传给系统键盘")
	assert_eq(overlay.confirm_button.text, "确定")
	overlay.edit.text = "甲乙丙丁戊己庚"
	await RealInput.press(self, overlay.confirm_button)
	await get_tree().process_frame
	assert_eq(result, ["甲乙丙丁戊己"])
	assert_eq(hidden, 1)
	assert_null(platform.active_text_input())


func test_soft_keyboard_overlay_cancel_and_submit() -> void:
	var platform: MobilePlatformServices = _fake_mobile()
	var result: Array[String] = []
	_collect(platform, "甲", 6, result)
	await get_tree().process_frame
	await RealInput.press(self, platform.active_text_input().cancel_button)
	await get_tree().process_frame
	assert_eq(result, [""])
	_collect(platform, "", 0, result)
	await get_tree().process_frame
	var overlay: MobileTextInput = platform.active_text_input()
	var second_call: Array = shown[1]
	var second_limit: int = second_call[3]
	assert_eq(second_limit, -1, "不限长度时传-1")
	overlay.edit.text = "海風"
	overlay.edit.text_submitted.emit("海風")
	await get_tree().process_frame
	assert_eq(result, ["", "海風"])


func test_second_request_cancels_previous_overlay() -> void:
	var platform: MobilePlatformServices = _fake_mobile()
	var result: Array[String] = []
	_collect(platform, "甲", 6, result)
	await get_tree().process_frame
	var first: MobileTextInput = platform.active_text_input()
	_collect(platform, "乙", 6, result)
	await get_tree().process_frame
	assert_false(is_instance_valid(first), "旧覆盖层已取消并释放")
	assert_eq(result, [""])
	platform.active_text_input().confirm()
	await get_tree().process_frame
	assert_eq(result, ["", "乙"])


func test_game_ui_direct_name_uses_soft_keyboard_on_mobile() -> void:
	var platform: FakeKeyboardPlatform = FakeKeyboardPlatform.new()
	platform.reply = "张\u0001三" + NameText.BLANK
	var host: GameUi = _host(platform)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.input_name(TextRef.ui("synthetic.name"), 6)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(platform.requests.size(), 1, "移动端直接弹软键盘")
	var request: Array = platform.requests[0]
	var request_limit: int = request[1]
	assert_eq(request_limit, 6)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 1)
	assert_eq(answers[0].text, "张三", "过滤控制字符并去掉尾部空格")


func test_game_ui_empty_soft_keyboard_result_stays_on_line_edit() -> void:
	var platform: FakeKeyboardPlatform = FakeKeyboardPlatform.new()
	var host: GameUi = _host(platform)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.input_name(TextRef.ui("synthetic.name"), 6)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(answers.size(), 0)
	assert_true(host.active)
	assert_not_null(host._edit, "取消软键盘后留在界面内输入框")
	host._cancel_name()


func test_game_ui_desktop_direct_name_keeps_line_edit() -> void:
	var host: GameUi = _host(DesktopPlatformServices.new())
	host.input_name(TextRef.ui("synthetic.name"), 6)
	await get_tree().process_frame
	assert_not_null(host._edit, "桌面使用界面内输入框")
	host._cancel_name()


func _fake_mobile() -> MobilePlatformServices:
	var platform: MobilePlatformServices = MobilePlatformServices.new()
	var holder: Node = Node.new()
	add_child_autofree(holder)
	platform.overlay_host = holder
	platform.keyboard_available = func() -> bool: return true
	platform.keyboard_show = func(
		text: String, _rect: Rect2, _type: int, limit: int, _start: int, _end: int
	) -> void:
		shown.append([text, _rect, _type, limit])
	platform.keyboard_hide = func() -> void: hidden += 1
	return platform


func _collect(
	platform: MobilePlatformServices, initial: String, limit: int, result: Array[String]
) -> void:
	var text: String = await platform.show_text_input(
		initial, limit, PackedStringArray(["姓名", "确定", "返回"])
	)
	result.append(text)


func _host(platform: PlatformServices) -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	host.platform = platform
	add_child_autofree(host)
	return host
