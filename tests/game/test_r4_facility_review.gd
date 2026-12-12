# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE、ACC-M02-TEXT
# PR280评审：生产装配、地域缺店员、王宫映射、状态避让和刷新边界。
extends GutTest


class CountingText:
	extends TextService
	var calls: int = 0

	func format(ref: TextRef) -> FormattedText:
		calls += 1
		return super.format(ref)


func before_each() -> void:
	# C1 第二步：像素皮肤 b 退役，按 HD 跑。
	# 写在每条用例前后而不是 before_all：本文件公共方法已到 lint 上限。
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame


func after_each() -> void:
	DisplayLayout.reset_safe_area_source()
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame


func _build() -> GameUiCoordinator:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		directory = "res://data"
	if not PackFiles.exists(directory.path_join("manifest.json")):
		pending("未找到生成数据；设置NEWKOUKAI2_DATA或构建res://data，不计为通过")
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


func settle() -> void:
	for frame: int in 3:
		await get_tree().process_frame


## 实际生产装配必须加载内联UI文案，两个locale都不能把设施键当正文。
func test_production_text_assembly_resolves_facility_names() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		coordinator.ui.text_service.set_locale(locale)
		for key: String in [
			"market",
			"pub",
			"shipyard",
			"harbor",
			"lodge",
			"palace",
			"guild",
			"bank",
			"item_shop",
			"church",
			"church_islamic",
			"fortune",
			"supply_port"
		]:
			var caption: String = coordinator.ui.label(TextRef.ui("facility.name." + key))
			assert_false(caption.begins_with("ui:"), "%s/%s" % [locale, key])


## 伊斯兰组店员已交付（#281），交易所用本地店员；某组背景存在而当地店员缺图时，
## 保留背景且立绘位为空，不借欧洲店员（从已载入的索引中去掉该店员来模拟缺图）。
func test_background_without_regional_clerk_still_opens_and_reports_missing() -> void:
	var shown: FacilityView = FacilityView.new()
	add_child_autofree(shown)
	var full: ArtResolver = ArtResolver.new("user://missing-review-data")
	full.strict = true
	assert_true(shown.open_facility(full, &"market", 2, "port", "market", "date", 100))
	assert_same(shown.clerk.texture, full.resolve(&"modern:clerk:market:2", &"shared"))
	assert_true(shown.clerk.visible)
	assert_eq(full.strict_report().size(), 0)
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	var art: ArtResolver = ArtResolver.new("user://missing-review-data")
	art.strict = true
	art.resolve(&"facility:market_2", &"shared")
	var shared_index: Dictionary = art._sets[&"shared"]
	shared_index.erase("modern:clerk:market:2")
	assert_true(view.open_facility(art, &"market", 2, "port", "market", "date", 100))
	assert_same(view.background.texture, art.resolve(&"facility:market_2", &"shared"))
	assert_null(view.clerk.texture)
	assert_false(view.clerk.visible)
	var ids: Array[String] = []
	for row: Dictionary in art.strict_report():
		ids.append(str(row.id))
	assert_has(ids, "modern:clerk:market:2")
	assert_false("modern:clerk:market:0" in ids)


## 伦敦按组1，伊斯坦布尔王宫按稳定港口映射，王宫画控制国君主、不请求虚构的普通店员。
func test_london_market_and_istanbul_palace_use_registered_assets() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var data: GameData = coordinator.session.data
	coordinator.present_facility(FacilitySession.new(&"market", data.id_of(&"original:port:29")))
	assert_true(coordinator.ui.facility_view.visible)
	assert_same(
		coordinator.ui.facility_view.background.texture,
		coordinator.resolver.resolve(&"facility:market_1", &"shared")
	)
	coordinator.resolver.strict = true
	coordinator.present_facility(FacilitySession.new(&"palace", data.id_of(&"original:port:2")))
	assert_true(coordinator.ui.facility_view.visible)
	assert_same(
		coordinator.ui.facility_view.background.texture,
		coordinator.resolver.resolve(&"facility:palace_istanbul", &"shared")
	)
	# 王宫君主取控制国（奥斯曼：名人第 12 条，头像 29），不请求普通店员。RC-351：进门是大臣说话，
	# 大臣图没入库时不画人物；谒见时才换成君主。
	var view: FacilityView = coordinator.ui.facility_view
	assert_eq(view.monarch_id, PortraitIds.kao(29))
	# 大臣图在美术分支（12 月入库）：按索引里有没有这一港的大臣键分两种口径（线 6 RC15 探跑合并树上有图）。
	var minister: StringName = FacilityView.clerk_key(
		coordinator.resolver, "palace_minister", view.region, view._port_key
	)
	if FacilityView.indexed(coordinator.resolver, minister):
		assert_eq(view.clerk_id, minister, "进门：大臣图已入库，显示大臣")
	else:
		assert_eq(view.clerk_id, &"", "进门：大臣图未入库，不画人物")
	view.palace_audience = true
	assert_eq(view.clerk_id, PortraitIds.kao(29), "谒见：换成君主")
	view.palace_audience = false
	var ids: Array[String] = []
	for row: Dictionary in coordinator.resolver.strict_report():
		ids.append(str(row.id))
	assert_false("modern:clerk:palace:2" in ids)


## 状态三项来自已核GameDate与资金；偏好真实矩形不遮内容，展示不改规则状态。
func test_status_date_clock_money_and_preference_rectangle_do_not_overlap() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var state: GameState = coordinator.session.ctx.state
	state.calendar.year_offset = 16
	state.calendar.month = 4
	state.calendar.day = 21
	state.calendar.tick = 71
	state.player.money = 12345
	var before: Dictionary = state.to_dict()
	var current: FacilitySession = FacilitySession.new(&"market", 0)
	coordinator.present_facility(current)
	await settle()
	coordinator._layout_preferences()
	coordinator.present_facility(current)
	await settle()
	var view: FacilityView = coordinator.ui.facility_view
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
	_assert_visible_preferences_clear(
		coordinator,
		[view.heading, view.date_label, view.gold, view.money_label, view.facility_icon]
	)
	assert_eq(state.to_dict(), before)


## 读档/换会话后不能沿用中途剧情标志，也不能每帧重复格式化相同状态。
func test_load_reset_and_unchanged_frames_do_not_reformat_facility() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	coordinator._facility_story_active = true
	coordinator.present_facility(null)
	assert_false(coordinator._facility_story_active)
	coordinator._facility_story_active = true
	coordinator.attach_session(coordinator.session)
	assert_false(coordinator._facility_story_active)
	var counter: CountingText = CountingText.new()
	counter._packages = coordinator.ui.text_service._packages
	coordinator.ui.text_service = counter
	coordinator.session.ctx.services.economy.begin_facility(&"market", 0)
	coordinator._process(0)
	await settle()
	coordinator._process(0)
	var before: int = counter.calls
	for frame: int in 4:
		coordinator._process(0)
	assert_eq(counter.calls, before)
	coordinator.session.ctx.state.player.money += 1
	coordinator._process(0)
	assert_gt(counter.calls, before)


## 滚动值自动量化为整行；所有可见命令完整容纳，焦点恢复后仍提交原值。
func test_partial_menu_rows_are_fully_hidden_and_focus_restores_whole_row() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var host: GameUi = coordinator.ui
	host.facility_view.open_facility(coordinator.resolver, &"pub", 0, "port", "pub", "date", 100)
	host._begin(&"menu", "", true)
	host.menu_id = &"facility.pub"
	for index: int in 16:
		host._button("scrolling long label ".repeat(8), index)
	host._finish_build()
	await settle()
	assert_gt(host._list.size.y, host._scroll.size.y, "16行必须形成真实滚动内容")
	host._scroll.scroll_vertical = 40
	await settle()
	var viewport: Rect2 = host._scroll.get_global_rect()
	var pitch: int = roundi(host._buttons[0].size.y)
	assert_eq(host._scroll.scroll_vertical % pitch, 0, "不再制造半行滚动位置")
	var visible_rows: int = 0
	for button: Button in host._buttons:
		if button.modulate.a > 0.0:
			visible_rows += 1
			assert_true(viewport.grow(0.05).encloses(button.get_global_rect()))
			var original_mouse: int = button.get_meta(&"whole_row_mouse")
			assert_eq(button.mouse_filter, original_mouse, "完整行保留原生悬停与tooltip，点击由宿主提前消费")
		else:
			assert_eq(button.mouse_filter, Control.MOUSE_FILTER_IGNORE, "屏外行不参与原生命中")
	assert_gt(visible_rows, 0, "滚动后不能把所有命令藏起来")
	host._buttons[0].grab_focus()
	host._scroll.ensure_control_visible(host._buttons[0])
	await settle()
	assert_true(
		host._scroll.get_global_rect().grow(0.05).encloses(host._buttons[0].get_global_rect())
	)
	assert_eq(host._buttons[0].modulate.a, 1.0)
	var revealed_mouse: int = host._buttons[0].get_meta(&"whole_row_mouse")
	assert_eq(host._buttons[0].mouse_filter, revealed_mouse)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		Input.parse_input_event(key)
	await settle()
	assert_eq(answers.size(), 1)
	if not answers.is_empty():
		assert_eq(answers[0].value, 0, "恢复焦点不能改变原命令值")
	host.release_for_quit()


## 存档列表使用内部整行滚动，不能把整个列表当一项透明处理或要求外层溢出。
func test_small_window_save_menu_keeps_composite_slots_visible() -> void:
	get_window().size = Vector2i(640, 240)
	await settle()
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var host: GameUi = coordinator.ui
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	menu.id = &"app.save"
	menu.title = TextRef.ui("menu.app.save")
	for index: int in 12:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.slot = "slot_%02d" % index
		menu.slots.append(status)
		menu.options.append(MenuOption.make(index, TextRef.ui("save.slot", [index + 1])))
	host.choose(menu)
	await settle()
	var slots: SaveSlotList = host._slot_list
	var inner: ScrollContainer = slots._row_scroll
	assert_gt(slots._rows.size.y, inner.size.y, "12槽必须在内部形成真实滚动内容")
	assert_lte(slots.size.y, host._scroll.size.y, "复合列表不依赖外层溢出")
	assert_eq(slots.modulate.a, 1.0)
	assert_false(slots.buttons.is_empty())
	assert_true(slots.buttons[0].is_visible_in_tree())
	var last: Button = slots._all_buttons.back()
	last.grab_focus()
	await settle()
	assert_gt(inner.scroll_vertical, 0, "末槽通过真实内部滚动进入视口")
	assert_true(last.is_visible_in_tree())
	assert_gt(last.modulate.a, 0.0)
	assert_true(inner.get_global_rect().grow(0.05).encloses(last.get_global_rect()))
	# C1 第二步：存档列表由 HdSaveLayout 摆放，不再套在外层滚动区里；只要末槽整个在画面内。
	assert_true(
		host.get_viewport().get_visible_rect().grow(0.05).encloses(last.get_global_rect()),
		"末槽整个在画面内"
	)
	host.release_for_quit()


## 真实键盘和手柄确认不能激活已裁掉的焦点行；先恢复完整可见再提交原值。
func test_real_keyboard_and_pad_confirm_reveal_hidden_focus_before_answer() -> void:
	for keyboard: bool in [true, false]:
		var coordinator: GameUiCoordinator = _build()
		if coordinator == null:
			return
		var host: GameUi = coordinator.ui
		host.facility_view.open_facility(
			coordinator.resolver, &"pub", 0, "port", "pub", "date", 100
		)
		host._begin(&"menu", "", true)
		host.menu_id = &"facility.pub"
		for index: int in 16:
			host._button("keyboard scroll label ".repeat(3), index + 19)
		host._finish_build()
		await settle()
		assert_gt(host._list.size.y, host._scroll.size.y, "16行必须形成真实滚动内容")
		var button: Button = host._buttons[0]
		var answers: Array[Choice] = []
		host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
		button.pressed.connect(
			func() -> void:
				assert_eq(button.modulate.a, 1.0)
				assert_true(
					host._scroll.get_global_rect().grow(0.05).encloses(button.get_global_rect())
				)
		)
		host._scroll.scroll_vertical = 40
		await settle()
		assert_same(get_viewport().gui_get_focus_owner(), button)
		assert_eq(button.modulate.a, 0.0, "确认前焦点行确实不完整")
		var event: InputEvent
		if keyboard:
			var key: InputEventKey = InputEventKey.new()
			key.keycode = KEY_ENTER
			key.pressed = true
			event = key
		else:
			var pad: InputEventJoypadButton = InputEventJoypadButton.new()
			pad.button_index = JOY_BUTTON_A
			pad.pressed = true
			event = pad
		Input.parse_input_event(event)
		event = event.duplicate()
		event.set("pressed", false)
		Input.parse_input_event(event)
		assert_true(answers.is_empty(), "不可见行不能同步执行")
		await settle()
		assert_eq(answers.size(), 1)
		if not answers.is_empty():
			assert_eq(answers[0].value, 19)
		host.release_for_quit()


## 待布局的确认不能让宿主销毁后恢复死协程，也不能在新菜单执行旧应答。
func test_freeing_menu_host_during_pending_confirmation_has_no_late_answer() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var host: GameUi = coordinator.ui
	host.facility_view.open_facility(coordinator.resolver, &"pub", 0, "port", "pub", "date", 100)
	host._begin(&"menu", "", true)
	host.menu_id = &"facility.pub"
	for index: int in 16:
		host._button("pending confirm label ".repeat(3), index)
	host._finish_build()
	await settle()
	assert_gt(host._list.size.y, host._scroll.size.y, "16行必须形成真实滚动内容")
	host._scroll.scroll_vertical = 40
	await settle()
	assert_eq(host._buttons[0].modulate.a, 0.0)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host._confirm_button(host._buttons[0])
	assert_not_null(host._confirm_pending)
	host.queue_free()
	await settle()
	assert_false(is_instance_valid(host))
	assert_true(answers.is_empty())


## 隐藏设施仍会收到偏好和屏幕布局通知；零安全区不构造负尺寸Rect。
func test_hidden_facility_layout_tolerates_tiny_safe_area() -> void:
	DisplayLayout.set_safe_area_source(
		func() -> Array: return [Rect2i(0, 0, 20, 20), Vector2i(1280, 720), true]
	)
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.set_reserved_rect(Rect2(0, 0, 16, 16))
	view.fit_area()
	assert_false(view.visible)
	assert_null(view.background.texture)


## 1280参考画布的生产投影必须有可读状态矩形；有text值不等于实际绘制了数字。
func test_production_facility_status_has_readable_date_money_and_no_loading() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var state: GameState = coordinator.session.ctx.state
	state.calendar.tick = 71
	state.player.money = 12345
	coordinator.present_facility(FacilitySession.new(&"market", 0))
	await settle()
	var view: FacilityView = coordinator.ui.facility_view
	assert_false(coordinator.loading.visible, "设施展示不能残留启动loading")
	for caption: Label in [view.date_label, view.money_label]:
		var font: Font = caption.get_theme_font(&"font")
		var pixels: float = (
			font
			. get_string_size(
				caption.text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				caption.get_theme_font_size(&"font_size")
			)
			. x
		)
		assert_gte(caption.size.x, pixels, "日期/时刻/钱必须实际容纳完整正文")
		assert_true(view.status.get_global_rect().encloses(caption.get_global_rect()))
	_assert_visible_preferences_clear(coordinator, [view.status])


## 标准参考画布里真实设施命令必须有完整可见的焦点项，不能只留下返回。
func test_production_facility_menu_keeps_a_complete_selected_command() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	var host: GameUi = coordinator.ui
	coordinator.present_facility(FacilitySession.new(&"market", 0))
	var menu: MenuSpec = MenuSpec.make(&"facility.market")
	var commands: Array = FacilityMenuFlow.COMMANDS[&"market"]
	for index: int in commands.size():
		menu.options.append(
			MenuOption.make(index, TextRef.ui("facility.market." + str(commands[index])))
		)
	host.choose(menu)
	await settle()
	assert_eq(host._buttons.size(), commands.size())
	var selected: Button = get_viewport().gui_get_focus_owner() as Button
	assert_not_null(selected)
	if selected != null:
		assert_true(selected in host._buttons)
		assert_eq(selected.modulate.a, 1.0)
		assert_true(host._scroll.get_global_rect().grow(0.05).encloses(selected.get_global_rect()))
	host.release_for_quit()


## 名牌的正文垂直居中，真实字体高度与上下边距不得被固定40px截断。
func test_facility_nameplate_centers_text_inside_skin_content_margins() -> void:
	var coordinator: GameUiCoordinator = _build()
	if coordinator == null:
		return
	coordinator.present_facility(FacilitySession.new(&"market", 0))
	await settle()
	var label: Label = coordinator.ui.facility_view.nameplate
	var frame: StyleBox = label.get_theme_stylebox(&"normal")
	var font: Font = label.get_theme_font(&"font")
	var text_height: float = font.get_height(label.get_theme_font_size(&"font_size"))
	assert_eq(label.vertical_alignment, VERTICAL_ALIGNMENT_CENTER)
	assert_gte(
		label.size.y,
		text_height + frame.get_content_margin(SIDE_TOP) + frame.get_content_margin(SIDE_BOTTOM)
	)


# 隐藏浮动入口不参与几何；设施设置位于状态条右端，应避开金额与其他正文。
func _assert_visible_preferences_clear(
	coordinator: GameUiCoordinator, contents: Array[Control]
) -> void:
	var view: FacilityView = coordinator.ui.facility_view
	var entries: Array[Control] = [coordinator.preference_button, view.settings_button]
	for entry: Control in entries:
		if not is_instance_valid(entry) or not entry.is_visible_in_tree():
			continue
		for content: Control in contents:
			if entry == view.settings_button and content == view.status:
				assert_false(entry.get_global_rect().intersects(view.money_label.get_global_rect()))
				assert_false(entry.get_global_rect().intersects(view.date_label.get_global_rect()))
				continue
			if content.is_visible_in_tree():
				assert_false(
					entry.get_global_rect().intersects(content.get_global_rect()),
					"可见设置入口%s不得遮挡%s" % [entry.get_global_rect(), content.get_global_rect()]
				)
