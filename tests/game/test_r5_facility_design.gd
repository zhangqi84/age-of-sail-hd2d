# 需求：REQ-M13-INPUT 验收：ACC-M13-INPUT、ACC-X-DEVICE
# #290：确认稿薄状态条与设备倍率无关；检查真实控件，不把静态素材清单当画面。
extends HdReleaseTest

var original_size: Vector2i


## 设施中的确认问题和数字提示是唯一的动作说明，不能随菜单重复标题隐藏。
func test_facility_confirmation_and_number_prompt_stay_visible_and_answerable() -> void:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	host.facility_view.open_facility(
		ArtResolver.new(), &"market", 0, "里斯本", "交易所", "1517/05/22 23:40", 12345
	)
	var answers: Array[Choice] = []
	host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
	host.confirm(TextRef.ui("market.price", [0, 120]))
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(host._title.is_visible_in_tree(), "购买确认的商品和价格必须可见")
	assert_false(host._title.text.is_empty())
	assert_true(host._panel.get_global_rect().encloses(host._title.get_global_rect()))
	await RealInput.press(self, host._buttons[0])
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 1)
	host.input_number(TextRef.ui("bank.message", [105, 9]), 3, 9)
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(host._title.is_visible_in_tree(), "数字输入的动作提示必须可见")
	assert_eq(host._title.text, host.label(TextRef.ui("bank.message", [105, 9])))
	assert_true(host._panel.get_global_rect().encloses(host._title.get_global_rect()))
	host._number.get_line_edit().text = "7"
	host._accept_edit()
	assert_eq(answers.size(), 2)
	assert_eq(answers[1].value, 7)


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	DisplayLayout.reset_safe_area_source()
	await get_tree().process_frame
	await super.after_each()


func test_device_density_only_changes_sharpness_not_logical_layout() -> void:
	for density: float in [1.0, 2.0, 3.0]:
		UiScale.configure(density, 100)
		assert_eq(UiScale.factor, 1.0, "1280窗口不能乘设备倍率")
		assert_eq(UiScale.px(28), 28.0)
		assert_gte(UiScale.font_size(16) / density, 12.0)
		assert_eq(UiScale.target() / density, 44.0)


func test_window_scale_also_scales_nine_slice_borders() -> void:
	var art: ArtResolver = ArtResolver.new()
	UiScale.configure(1.0, 100)
	var standard: StyleBoxTexture = UiSkin.box(art, &"hd2d.nameplate")
	UiScale.configure(2.0, 100, Vector2(1920, 1080))
	var enlarged: StyleBoxTexture = UiSkin.box(art, &"hd2d.nameplate")
	var grown: Vector2 = standard.texture.get_size() * 1.5
	assert_almost_eq(enlarged.texture.get_size().x, grown.x, 1.0)
	assert_almost_eq(enlarged.texture.get_size().y, grown.y, 1.0)
	for side: int in 4:
		assert_almost_eq(
			enlarged.get_texture_margin(side), standard.get_texture_margin(side) * 1.5, 1.0
		)


func test_invalid_skin_axis_is_rejected_with_explicit_diagnostic() -> void:
	Diagnostics.clear()
	UiSkin._axis_mode("diagonal")
	var rejected: bool = false
	for entry: Dictionary in Diagnostics.history():
		if entry.code == &"ui.skin_axis_invalid" and entry.level == &"error":
			rejected = true
	assert_true(rejected, "非法轴模式不能悄悄回退TILE")


func test_date_and_heading_are_localized_parameterized_ui_text() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		assert_eq(
			text.format(TextRef.ui("facility.status.date", [1517, 5, 22, 23, 40])).text,
			"1517年5月22日 23:40"
		)
		assert_eq(text.format(TextRef.ui("facility.status.heading", ["港口", "设施"])).text, "港口－设施")


## C1 第二步：像素皮肤状态条里的设置钮已随皮肤退役，这里只守“返回”钉在面板内。
func test_long_facility_menu_pins_back() -> void:
	var host: GameUi = _facility_menu(8)
	for frame: int in 5:
		await get_tree().process_frame
	assert_lte(host._panel.get_global_rect().end.y, host.facility_view.nameplate.position.y - 8)
	assert_false(host._scroll.get_v_scroll_bar().is_visible_in_tree())
	assert_null(host._settings_button)
	assert_same(host._facility_back.get_parent(), host._menu_column)
	host._facility_back.grab_focus()
	for frame: int in 5:
		await get_tree().process_frame
	assert_true(host._panel.get_global_rect().encloses(host._facility_back.get_global_rect()))
	assert_gt(host._facility_back.modulate.a, 0.0)
	assert_true(host._facility_back.is_visible_in_tree())
	host.release_for_quit()
	host.free()


## ART-12：王宫设施文本（8F03）是大臣说的；国王只在国王窗（7E60）说话，名签随立绘改成国王名字。
func test_palace_nameplate_defaults_to_minister() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	var speaker: String = (
		TextService
		. load_from("res://content/text")
		. format(TextRef.ui("facility.speaker", [&"palace"]))
		. text
	)
	view.open_facility(ArtResolver.new(), &"palace", 0, "里斯本", "王宫", "", 0, &"lisbon", speaker)
	assert_eq(view.nameplate.text, "大臣")


func test_small_retina_facility_scrolls_without_reducing_physical_touch_floor() -> void:
	# 640×360pt的真实Retina小窗对应1280×720物理画布。
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(2.0, 100, Vector2(1280, 720))
	var host: GameUi = _facility_menu(5)
	for frame: int in 5:
		await get_tree().process_frame
	for button: Button in host._buttons:
		var hit: Rect2 = button.get_meta(&"facility_hit_rect")
		assert_gte(hit.size.y, 88.0)
		assert_gte(button.get_theme_font_size(&"font_size"), 24)
	assert_false(host._scroll.get_v_scroll_bar().is_visible_in_tree())
	assert_gte(host._scroll.size.y, 68.0, "至少容纳一个完整视觉行，触点独立放大")
	host.release_for_quit()
	host.free()


func _facility_menu(commands: int) -> GameUi:
	var host: GameUi = GameUi.new()
	add_child(host)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(theme, ArtResolver.new())
	host._root.theme = theme
	host.text_service = TextService.load_from("res://content/text")
	host.facility_view.open_facility(
		ArtResolver.new(), &"market", 0, "里斯本", "交易所", "1522年5月3日 23:40", 12345
	)
	host._begin(&"menu", "", true)
	host.menu_id = &"facility.market"
	for index: int in commands:
		host._button("命令%d" % index, index)
	host._finish_build()
	return host


func test_notch_and_user_scale_keep_the_whole_facility_in_safe_area() -> void:
	for pixels: Vector2i in [Vector2i(640, 360), Vector2i(1280, 720), Vector2i(2400, 1080)]:
		get_window().size = pixels
		DisplayLayout.set_safe_area_source(
			func() -> Array: return [Rect2i(20, 10, pixels.x - 36, pixels.y - 20), pixels, true]
		)
		for percent: int in [80, 100, 125, 150]:
			UiScale.configure(2.0, percent, Vector2(pixels))
			var view: FacilityView = FacilityView.new()
			add_child(view)
			view.open_facility(
				ArtResolver.new(), &"market", 0, "港口", "设施", "1517/05/22 23:40", 12345
			)
			for frame: int in 3:
				await get_tree().process_frame
			var safe: Rect2 = DisplayLayout.safe_rect(Vector2(pixels))
			# C1 第二步：HD 的旧状态条收起不画；店员立绘是背景人物，按定稿可伸到页边外，不计入。
			for control: Control in [view.status, view.nameplate, view.dialogue]:
				if not control.is_visible_in_tree():
					continue
				assert_true(
					safe.grow(0.01).encloses(control.get_global_rect()),
					"%s/%s %s" % [pixels, percent, control.get_global_rect()]
				)
			assert_true(safe.grow(0.01).encloses(view.menu_area(false)))
			if view.status.is_visible_in_tree():
				assert_false(view.status.get_global_rect().intersects(view.menu_area(false)))
			assert_false(view.dialogue.get_global_rect().intersects(view.menu_area(false)))
			view.free()
