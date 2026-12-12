# 需求：REQ-M13-INPUT 验收：ACC-M13-INPUT、ACC-X-DEVICE、ACC-M02-TEXT
# PR297完整复审：真实组合根的称呼、对白位置与高频投影复用。
extends GutTest


func before_each() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func after_each() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _build() -> GameUiCoordinator:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	if not PackFiles.exists(directory.path_join("manifest.json")):
		pending("需要真实生成内容；没有数据不计通过")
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
	var data: GameData = GameData.load_from(directory)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	coordinator.attach_session(session)
	return coordinator


func _settle() -> void:
	for frame: int in 4:
		await get_tree().process_frame


func test_palace_speaker_and_status_use_approved_labels() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var state: GameState = coordinator.session.ctx.state
	state.calendar.year_offset = 16
	state.calendar.month = 4
	state.calendar.day = 21
	state.calendar.tick = 71
	state.player.money = 12345
	coordinator.present_facility(
		FacilitySession.new(&"palace", coordinator.session.data.id_of(&"original:port:2"))
	)
	await _settle()
	var view: FacilityView = coordinator.ui.facility_view
	# #619：没有说话人时王宫名签默认“大臣”（主导批准，8F03/7E60）。
	assert_eq(view.nameplate.text, "大臣")
	# RC-135：界面文字的数字与年月日之间插了不可见的 U+2060；RC-171：数字旁的空格换成不断行空格。
	assert_eq(
		view.date_label.text,
		DisplayFormat.join_units(DisplayFormat.bind_digit_spaces("1517年5月22日 23:40"))
	)
	# RC-006：持有金钱拆成金块与金币。
	assert_eq(
		view.money_label.text,
		DisplayFormat.join_units(DisplayFormat.bind_digit_spaces("1 金块 2,345 金币"))
	)


func test_locale_change_refreshes_actual_facility_command_font() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	coordinator.present_facility(FacilitySession.new(&"market", 0))
	var host: GameUi = coordinator.ui
	host._begin(&"menu", "", true)
	host.menu_id = &"facility.market"
	host._button("命令", 0)
	host._finish_build()
	await _settle()
	assert_same(host._buttons[0].get_theme_font(&"font"), host._root.theme.default_font)
	var values: Dictionary = coordinator.preferences.duplicate(true)
	values["locale"] = "zh_hant"
	coordinator._save_preferences(values)
	coordinator.present_facility(FacilitySession.new(&"market", 0))
	await _settle()
	assert_same(
		host._buttons[0].get_theme_font(&"font"), host._root.theme.default_font, "原地切换字库后命令须采用新字体"
	)
	host.release_for_quit()


## RC-070：“钱没带够”之后买卖扣款成功、回到列表，底部不再挂着那句旧提示。
func test_facility_line_clears_after_money_changes() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var current: FacilitySession = FacilitySession.new(
		&"shipyard", coordinator.session.data.id_of(&"original:port:0")
	)
	coordinator.present_facility(current)
	var text: FormattedText = FormattedText.new()
	text.text = "先生，您好像钱没带够。"
	coordinator.text_box._start(text)
	coordinator.text_box.tick(10.0)
	coordinator.present_facility(current)
	coordinator.text_box.active = false
	coordinator.present_facility(current)
	var view: FacilityView = coordinator.ui.facility_view
	assert_eq(view._spoken, text.text, "提示关掉后仍在底部留一句")
	coordinator.session.ctx.state.player.money -= 100
	coordinator.present_facility(current)
	assert_eq(view._spoken, "", "扣款后旧提示清掉")
