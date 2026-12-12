# 验收：无（用户 10-29：交易所店员名称卡片压住对话正文）
# HD 设施对话框：名称卡片压在框上沿，正文（常驻台词与弹出文字框）从卡片下沿再留 HD_INNER_PAD 开始。
extends GutTest

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1920, 1080)


func after_each() -> void:
	get_window().size = original_size


func test_text_starts_below_nameplate() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	if not PackFiles.exists(directory.path_join("manifest.json")):
		pending("需要真实生成内容；没有数据不计通过")
		return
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
	var current: FacilitySession = FacilitySession.new(&"market", data.id_of(&"original:port:1"))
	coordinator.present_facility(current)
	await wait_process_frames(4)
	var view: FacilityView = host.facility_view
	view.nameplate.text = "店员"
	view.nameplate.show()
	var clear: float = view.nameplate_clear()
	var plate_bottom: float = view.nameplate.position.y + view.nameplate.size.y
	var pad: float = UiSkin.HD_INNER_PAD * UiScale.factor
	gut.p("dialogue=%s plate_bottom=%s clear=%s" % [view.dialogue.position, plate_bottom, clear])
	assert_gt(plate_bottom, view.dialogue.position.y, "卡片确实压在框上沿")
	assert_almost_eq(view.dialogue.position.y + clear, plate_bottom + pad, 1.0, "让开到卡片下沿再留白")
	box.presentation_area = Rect2(view.dialogue.position, view.dialogue.size)
	box.top_clear = clear
	box._layout()
	var top: float = box._panel.get_theme_stylebox(&"panel").get_margin(SIDE_TOP)
	assert_gte(top, clear - 0.5, "弹出文字框上边距让开卡片")
	view.show_line("购买税", coordinator._dialogue_theme(view.layout_scale()), Color.WHITE)
	var line_style: StyleBox = view.line.get_theme_stylebox(&"normal")
	if line_style != null:
		assert_gte(line_style.get_margin(SIDE_TOP), clear - 0.5, "常驻台词上边距让开卡片")
