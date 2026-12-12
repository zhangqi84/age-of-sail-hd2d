# 需求：REQ-M13-PRESENT、REQ-M13-INPUT 验收：ACC-M13-PRESENT、ACC-M13-INPUT、ACC-X-DEVICE
# #301：生产组合根的金额文案注入与640宽菜单避让；不代表真实设备验收。
extends GutTest

var _original_size: Vector2i


func before_each() -> void:
	_original_size = get_window().size
	get_window().size = Vector2i(640, 360)
	UiScale.configure(1.0, 100, Vector2(640, 360))
	await _settle()


func after_each() -> void:
	get_window().size = _original_size
	UiScale.configure(1.0, 100, Vector2(_original_size))
	DisplayLayout.reset_safe_area_source()
	await _settle()


func test_money_separator_uses_current_locale_text_through_production_coordinator() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var service: TextService = coordinator.ui.text_service
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		# 改变本测试的内存语言包，证明显示实际消费文案键，而非恰巧同为逗号。
		var separator: String = "·" if locale == &"zh_Hans" else " "
		service._packages[String(locale)]["ui:facility.status.money_separator"] = {
			"text": separator, "controls": []
		}
		for amount: int in [0, 999, 1000, 123456789, -12345]:
			coordinator.session.ctx.state.player.money = amount
			coordinator.present_facility(FacilitySession.new(&"market", 0))
			# RC-006：持有金钱拆成金块与金币（1 金块 = 10000 金币），各段数字照样用语言包的千分位。
			var bar: String = "金块" if locale == &"zh_Hans" else "金塊"
			var coin: String = "金币" if locale == &"zh_Hans" else "金幣"
			var expected: String = str(amount) + " " + coin
			match amount:
				1000:
					expected = "1" + separator + "000 " + coin
				123456789:
					expected = ("12" + separator + "345 " + bar + " 6" + separator + "789 " + coin)
				-12345:
					expected = "-1 " + bar + " 2" + separator + "345 " + coin
			# RC-171：数字与中文之间的空格换成不断行空格。
			expected = DisplayFormat.bind_digit_spaces(expected)
			assert_eq(coordinator.ui.facility_view.money_label.text, expected, str(locale))


func test_both_locale_packages_define_the_default_money_separator() -> void:
	var service: TextService = TextService.load_from("res://content/text")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		assert_eq(service.format(TextRef.ui("facility.status.money_separator")).text, ",")


func _settle() -> void:
	for frame: int in 4:
		await get_tree().process_frame


func _build() -> GameUiCoordinator:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("manifest.json")):
		pending("生产接线验证须设置NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return null
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(host, box, store, store.load_settings(), directory, ArtResolver.new())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	coordinator.attach_session(session)
	return coordinator
