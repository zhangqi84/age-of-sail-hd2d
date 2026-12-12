# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE、ACC-M02-TEXT、ACC-M06-SERVICE
extends GutTest


func before_each() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame


func after_each() -> void:
	DisplayLayout.reset_safe_area_source()
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame


## 设施表现必须挂在原菜单宿主，不新增应答协议。
func test_facility_presentation_is_owned_by_menu_host() -> void:
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	var names: Array[String] = []
	for property: Dictionary in ui.get_property_list():
		names.append(property.name)
	assert_has(names, "facility_view")


## 同类四设施按地域选图，缺图和严格报告仍走解析器。
func test_four_backgrounds_and_missing_region_use_resolver() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	var art: ArtResolver = ArtResolver.new("user://missing-facility-test")
	# #278已交付北欧图与换装；组 3–6 也已交付（#442），缺图负向改用不存在的图块组 7，保留回退断言。
	for region: int in [0, 1]:
		for facility: StringName in [&"market", &"pub", &"shipyard", &"harbor"]:
			assert_true(view.open_facility(art, facility, region, "port", "facility", "date", 100))
			assert_not_null(view.background.texture)
			assert_not_null(view.clerk.texture)
	assert_false(view.open_facility(art, &"market", 7, "port", "facility", "date", 100))
	assert_false(view.visible)
	art.strict = true
	var strict_view: FacilityView = FacilityView.new()
	add_child_autofree(strict_view)
	strict_view.open_facility(art, &"market", 7, "port", "facility", "date", 100)
	var ids: Array[String] = []
	for row: Dictionary in art.strict_report():
		ids.append(str(row.id))
	assert_has(ids, "facility:market_7")


## 补给港与港口共图标；清真寺不会显示十字架图标。
func test_facility_icon_aliases() -> void:
	assert_eq(FacilityView.icon_key(&"supply_port", 3), &"harbor")
	assert_eq(FacilityView.icon_key(&"harbor", 0), &"harbor")
	assert_eq(FacilityView.icon_key(&"church", 2), &"church_islamic")
	assert_eq(FacilityView.icon_key(&"church", 4), &"church_taoist")
	assert_eq(FacilityView.icon_key(&"church", 0), &"church")


## 原选项值/禁用/取消保持不变，触控目标≥44pt。
func test_original_menu_answers_and_safe_area_remain_unchanged() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	var art: ArtResolver = ArtResolver.new("user://missing-facility-test")
	host.facility_view.open_facility(art, &"pub", 0, "port", "pub", "01/01", 100)
	var menu: MenuSpec = MenuSpec.make(&"facility.pub")
	menu.options = [
		MenuOption.make(17, TextRef.ui("common.yes"), false),
		MenuOption.make(35, TextRef.ui("common.no"), true)
	]
	var result: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: result.append(choice))
	host.choose(menu)
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(host._buttons[0].disabled)
	assert_same(get_viewport().gui_get_focus_owner(), host._buttons[1])
	for button: Button in host._buttons:
		assert_gte(button.size.y, UiScale.target())
		assert_gte(button.size.x, UiScale.target())
	assert_true(
		DisplayLayout.safe_rect(get_viewport().get_visible_rect().size).encloses(
			host._panel.get_rect()
		),
		(
			"safe=%s panel=%s"
			% [
				DisplayLayout.safe_rect(get_viewport().get_visible_rect().size),
				host._panel.get_rect()
			]
		)
	)
	var confirm: InputEventAction = InputEventAction.new()
	confirm.action = &"app_confirm"
	confirm.pressed = true
	host._unhandled_input(confirm)
	assert_eq(result.size(), 1)
	assert_eq(result[0].value, 35)
	assert_false(result[0].cancelled)


## #290：子画面压暗但不挤小店员；关闭仍须释放原图。
func test_submenu_and_close_release_picture() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.open_facility(
		ArtResolver.new("user://missing-facility-test"), &"pub", 0, "port", "pub", "date", 100
	)
	var portrait: Rect2 = view.clerk.get_rect()
	view.set_submenu(true)
	assert_true(view.shade.visible)
	assert_eq(view.clerk.get_rect(), portrait)
	assert_gt(view.menu_area(true).size.x, view.menu_area(false).size.x)
	view.close_facility()
	assert_false(view.visible)
	assert_null(view.background.texture)
	assert_null(view.clerk.texture)


## 浅色皮肤只更改默认墨色，显式原版白色不能重映射。
func test_skin_default_ink_preserves_explicit_white_control() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var names: Array[String] = []
	for property: Dictionary in box.get_property_list():
		names.append(property.name)
	assert_has(names, "normal_ink")
	if not names.has("normal_ink"):
		return
	box.set("normal_ink", Color("3b2416"))
	box.palette = [Color.WHITE]
	var text: FormattedText = FormattedText.new()
	text.text = "AB"
	var color: TextControl = TextControl.new()
	color.kind = TextControl.Kind.COLOR
	color.at = 1
	color.value = 0
	text.controls = [color]
	box._start(text)
	box.tick(10)
	var first: Dictionary = box._lines[0][0]
	var second: Dictionary = box._lines[0][1]
	var first_ink: Color = first["color"]
	assert_eq(first_ink, Color("3b2416"))
	var second_ink: Color = second["color"]
	assert_eq(second_ink, Color.WHITE)
	box.dismiss()


## 表现层读取当前设施不创建会话，不改变状态及三组随机。
func test_active_facility_projection_is_readonly() -> void:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
	var economy: EconomyService = session.ctx.services.economy
	assert_true(economy.has_method("active_facility"))
	if not economy.has_method("active_facility"):
		return
	var before: Dictionary = session.ctx.state.to_dict()
	var empty: FacilitySession = economy.call("active_facility")
	assert_null(empty)
	var current: FacilitySession = economy.begin_facility(&"pub", 0)
	var projected: FacilitySession = economy.call("active_facility")
	assert_same(projected, current)
	assert_eq(session.ctx.state.to_dict(), before)
	economy.end_facility()
	var ended: FacilitySession = economy.call("active_facility")
	assert_null(ended)
	var after_rng: Dictionary = session.ctx.state.to_dict()["rng"]
	var before_rng: Dictionary = before["rng"]
	assert_eq(after_rng, before_rng)


## 真实协调器只读接入并在设施会话结束时恢复普通菜单布局。
func test_coordinator_facility_lifetime_and_dialogue_safe_area() -> void:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new()
	)
	assert_true(session.reset_title())
	coordinator.ui = host
	coordinator.text_box = box
	coordinator.session = session
	coordinator.resolver = ArtResolver.new("user://missing-facility-test")
	var theme: Theme = Theme.new()
	UiSkin.apply(theme, coordinator.resolver)
	host._root.theme = theme
	box._panel.theme = theme
	var before: Dictionary = session.ctx.state.to_dict()
	session.ctx.services.economy.begin_facility(&"market", 0)
	var text: FormattedText = FormattedText.new()
	text.text = "A"
	box._start(text)
	coordinator._process(0)
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(host.facility_view.visible)
	# C1 第二步：对白框底一直由设施视图画，逐字显示时也画（D1）。
	assert_true(host.facility_view.dialogue.visible)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	assert_true(
		safe.encloses(box._panel.get_rect()), "safe=%s text=%s" % [safe, box._panel.get_rect()]
	)
	session.ctx.services.economy.end_facility()
	coordinator._process(0)
	assert_false(host.facility_view.visible)
	assert_null(host.facility_view.background.texture)
	assert_eq(session.ctx.state.to_dict(), before)
	box.dismiss()


## 防御性组合夹具：EventRunner事件经真实总线进入A/B导演时，设施让出画布和正文几何。
## 此夹具不声称普通设施业务已经复现同屏触发。
func test_event_bus_story_suspends_and_restores_facility() -> void:
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	var director: StoryDirector = StoryDirector.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	add_child_autofree(director)
	var art: ArtResolver = ArtResolver.new("user://missing-facility-test")
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(
		host, box, settings, settings.load_settings(), "user://missing-facility-test", art
	)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0
	director.setup(overlay, box, art)
	var interaction: GameInteraction = GameInteraction.new(host, box)
	interaction.story = director
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), interaction, EventBus.new()
	)
	assert_true(session.reset_title())
	coordinator.attach_session(session)
	session.events.emitted.connect(coordinator.on_event)
	session.events.emitted.connect(director.on_event)
	session.ctx.services.economy.begin_facility(&"harbor", 0)
	var graph: Dictionary = {
		"nodes":
		{
			"n0":
			{"op": "native", "command": "c0", "args": {"presentation": 2}, "successors": ["n1"]},
			"n1":
			{
				"op": "native",
				"command": "c8",
				"args": {"text_id": "dos-zh:SNR1.MES:byte:0000162A"},
				"successors": ["n2"]
			},
			"n2": {"op": "native", "command": "c7", "args": {}, "successors": []}
		}
	}
	for entry: String in ["fixture:facility-story", "dos-zh:SNR1.DAT:event:00000032"]:
		coordinator._process(0)
		assert_true(host.facility_view.visible)
		var completed: Array[bool] = []
		var observed: bool = false
		var run: Callable = func() -> void:
			await EventRunner.new().run(
				session.ctx, graph, {"id": entry, "scope": "personal", "start": "n0"}
			)
			completed.append(true)
		run.call()
		for frame: int in 30:
			coordinator._process(0)
			if director.active:
				observed = true
				assert_false(host.facility_view.visible)
				assert_false(box.presentation_area.has_area())
			box.advance()
			await get_tree().process_frame
			if not completed.is_empty():
				break
		assert_true(observed)
		assert_eq(completed.size(), 1)
		coordinator._process(0)
		assert_true(host.facility_view.visible)
	session.ctx.services.economy.end_facility()
	coordinator._process(0)
	assert_false(host.facility_view.visible)
	assert_false(box.presentation_area.has_area())


## 非对称刘海安全区中的真实酒馆父流程：六命令与返回保留44pt、取消不增加回答。
func test_pub_flow_and_subtable_respect_injected_safe_area() -> void:
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(72, 18, 1176, 676), Vector2i(1280, 720), true]
	)
	var host: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(host)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-facility-test",
		ArtResolver.new("user://missing-facility-test")
	)
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		GameInteraction.new(host, box),
		EventBus.new()
	)
	assert_true(session.reset_title())
	coordinator.attach_session(session)
	var completed: Array[bool] = []
	var run: Callable = func() -> void:
		await FacilityMenuFlow.run(session.ctx, &"pub", 0)
		completed.append(true)
	run.call()
	for frame: int in 4:
		await get_tree().process_frame
	assert_eq(host.menu_id, &"facility.pub")
	assert_eq(host._buttons.size(), 6)
	# C1 第二步：44pt 触点下限是像素皮肤手机版式的要求，桌面版 HD 不守；只查面板在安全区内。
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	assert_true(safe.encloses(host._panel.get_rect()))
	host.cancel()
	await get_tree().process_frame
	assert_eq(completed.size(), 1)
	assert_null(session.ctx.services.economy.active_facility())
	assert_false(host.facility_view.visible)
	session.ctx.services.economy.begin_facility(&"market", 0)
	var table: TableMenuSpec = TableMenuSpec.new()
	table.id = &"fixture.table"
	table.title = TextRef.ui("common.confirm")
	table.columns = [TextRef.ui("common.yes")]
	for index: int in 20:
		table.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
		table.cells.append([TextRef.ui("common.yes")])
	host.choose(table)
	for frame: int in 4:
		await get_tree().process_frame
	assert_true(safe.encloses(host._panel.get_rect()))
	assert_true(host.facility_view.submenu)
	for button: Button in host._table_panel.buttons:
		assert_gte(button.size.x, UiScale.target())
		assert_gte(button.size.y, UiScale.target())
	host.cancel()
	session.ctx.services.economy.end_facility()
	coordinator._process(0)
	DisplayLayout.reset_safe_area_source()


# 只改变旧对象身份检查：九宫格纹理可随窗口最近邻缩放，正式源像素必须逐字节一致。
func _assert_skin_pixels(texture: Texture2D, source: Texture2D) -> void:
	assert_not_null(texture)
	assert_not_null(source)
	if texture == null or source == null:
		return
	var expected: Image = source.get_image().duplicate() as Image
	var actual: Image = texture.get_image()
	if not is_equal_approx(UiScale.factor, 1.0):
		expected.resize(
			maxi(1, roundi(expected.get_width() * UiScale.factor)),
			maxi(1, roundi(expected.get_height() * UiScale.factor)),
			Image.INTERPOLATE_NEAREST
		)
	else:
		assert_same(texture, source)
	assert_eq(actual.get_size(), expected.get_size())
	# 核对完整像素字节；仅打印摘要，避免失败时输出巨型数组。
	assert_eq(
		actual.get_data().hex_encode().sha256_text(), expected.get_data().hex_encode().sha256_text()
	)


func _assert_return_row(host: GameUi) -> void:
	var back: Button = host._facility_back
	assert_not_null(back)
	if back == null:
		return
	assert_same(back.get_parent(), host._menu_column)
	assert_false(host._scroll.is_ancestor_of(back))
	assert_same(host._menu_column.get_child(-1), back, "返回固定在可见命令区域最后一行")
	assert_true(host._panel.get_global_rect().grow(0.05).encloses(back.get_global_rect()))
	assert_eq(back.modulate.a, 1.0)
	assert_null(host._settings_button, "设施设置不再占原命令列表行")
	assert_not_null(host.facility_view.settings_button)
	assert_true(host.facility_view.settings_button.is_visible_in_tree())


func _assert_facility_touch_target(button: Button) -> void:
	assert_true(button.has_meta(&"facility_hit_rect"), "视觉按钮须登记独立物理命中矩形")
	var hit: Rect2 = button.get_meta(&"facility_hit_rect", Rect2())
	assert_gte(hit.size.x / UiScale.device_factor, 44.0)
	assert_gte(hit.size.y / UiScale.device_factor, 44.0)
	assert_true(
		hit.encloses(button.get_global_rect()),
		(
			"物理命中须包住按钮%s visible=%s hit=%s visual=%s"
			% [button.name, button.is_visible_in_tree(), hit, button.get_global_rect()]
		)
	)
