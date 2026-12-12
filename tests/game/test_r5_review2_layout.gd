# 需求：REQ-M13-INPUT 验收：ACC-M13-INPUT、ACC-X-DEVICE
# PR #297 二轮6254975717：真实物理像素、字形容器和模态层级回归；非业务流程证明。
extends GutTest


class LayoutFixture:
	extends RefCounted
	var canvas: SubViewport
	var ui: GameUi
	var box: GameTextBox
	var coordinator: GameUiCoordinator
	var session: GameSession


class DeviceCase:
	extends RefCounted
	var pixels: Vector2i
	var density: float

	func _init(canvas_pixels: Vector2i, device_density: float) -> void:
		pixels = canvas_pixels
		density = device_density


func after_each() -> void:
	UiScale.configure(1.0, 100)
	DisplayLayout.reset_safe_area_source()


## ACC-X-DEVICE：1280×720pt Retina须用2560×1440像素，与Windows归一到相同点坐标。
func test_retina_canvas_matches_windows_when_normalized_to_points() -> void:
	var windows: LayoutFixture = await _stage(Vector2i(1280, 720), 1.0)
	var base: FacilityView = windows.ui.facility_view
	# C1 第二步：HD 的旧状态条收起不画，只比名牌与对白框。
	var rectangles: Array[Rect2] = [
		base.nameplate.get_global_rect(), base.dialogue.get_global_rect()
	]
	_destroy(windows)
	await get_tree().process_frame
	var retina: LayoutFixture = await _stage(Vector2i(2560, 1440), 2.0)
	var view: FacilityView = retina.ui.facility_view
	var measured: Array[Rect2] = [view.nameplate.get_global_rect(), view.dialogue.get_global_rect()]
	for index: int in rectangles.size():
		var normalized: Rect2 = Rect2(measured[index].position / 2.0, measured[index].size / 2.0)
		assert_almost_eq(normalized.position.x, rectangles[index].position.x, 1.0)
		assert_almost_eq(normalized.position.y, rectangles[index].position.y, 1.0)
		assert_almost_eq(normalized.size.x, rectangles[index].size.x, 1.0)
		# HD 对白框按正文行数往上长（fit_text），行高随字形取整，高度只比到 2%。
		assert_almost_eq(
			normalized.size.y, rectangles[index].size.y, rectangles[index].size.y * 0.02
		)
	_destroy(retina)
	await get_tree().process_frame


## ACC-M13-INPUT：实际打开偏好面板，名牌不能越过模态层。
func test_preferences_modal_draws_above_facility_nameplate() -> void:
	var stage: LayoutFixture = await _stage(Vector2i(1280, 720), 1.0)
	var ui: GameUi = stage.ui
	var coordinator: GameUiCoordinator = stage.coordinator
	coordinator._open_preferences()
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(coordinator.preferences_panel.is_visible_in_tree())
	var name_layer: CanvasLayer = ui.facility_view.nameplate.get_canvas_layer_node()
	var modal_layer: CanvasLayer = coordinator.preferences_panel.get_canvas_layer_node()
	assert_lte(name_layer.layer, modal_layer.layer, "设施名牌不能在偏好面板的CanvasLayer上方")
	if name_layer == modal_layer:
		assert_gt(
			coordinator.preferences_panel.get_index(),
			ui.facility_view.get_index(),
			"同层时偏好面板须在设施之后绘制"
		)
	_destroy(stage)
	await get_tree().process_frame


func _stage(pixels: Vector2i, density: float) -> LayoutFixture:
	var canvas: SubViewport = SubViewport.new()
	canvas.size = pixels
	canvas.handle_input_locally = true
	add_child(canvas)
	var ui: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	canvas.add_child(ui)
	canvas.add_child(box)
	canvas.add_child(coordinator)
	coordinator.set_process(false)
	var directory: String = CityFixture.package()
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	var art: ArtResolver = ArtResolver.new()
	coordinator.configure(ui, box, store, store.load_settings(), directory, art)
	# 显式物理像素与设备密度，不能把1280像素@2x误称1280pt。
	UiScale.configure(density, 100, Vector2(pixels))
	var session: GameSession = GameSession.new(
		GameData.load_from(directory), GameInteraction.new(ui, box), EventBus.new()
	)
	assert_true(session.reset_title())
	coordinator.attach_session(session)
	session.ctx.services.economy.begin_facility(&"market", 0)
	coordinator.present_facility(session.ctx.services.economy.active_facility())
	var menu: MenuSpec = MenuSpec.make(&"facility.market")
	for index: int in 6:
		menu.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	ui.choose(menu)
	# 合成数据没有原版MENU正文；几何验证只用自有文案，不能测量缺失源ID占位符。
	assert_eq(ui._buttons[0].text, "确认")
	assert_false(ui._buttons[0].text.contains("dos-zh:"), "命令文案必须已格式化而非缺失源ID")
	var example: FormattedText = FormattedText.new()
	example.text = "欢迎光临，请问需要什么？"
	box._start(example)
	box.tick(10.0)
	coordinator.present_facility(session.ctx.services.economy.active_facility())
	for frame: int in 5:
		await get_tree().process_frame
	var result: LayoutFixture = LayoutFixture.new()
	result.canvas = canvas
	result.ui = ui
	result.box = box
	result.coordinator = coordinator
	result.session = session
	return result


func _assert_label_glyphs(label: Label) -> void:
	var font: Font = label.get_theme_font(&"font")
	var points: int = label.get_theme_font_size(&"font_size")
	var ink: Vector2 = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	ink.y = maxf(ink.y, font.get_ascent(points) + font.get_descent(points))
	var inset: Vector2 = label.get_theme_stylebox(&"normal").get_minimum_size()
	assert_gte(label.size.x - inset.x, ink.x, "名牌左右内边距之外容纳完整字形")
	assert_gte(label.size.y - inset.y, ink.y, "名牌上下内边距之外容纳完整字形")


func _assert_button_glyphs(button: Button) -> void:
	var font: Font = button.get_theme_font(&"font")
	var points: int = button.get_theme_font_size(&"font_size")
	var ink: Vector2 = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	ink.y = maxf(ink.y, font.get_ascent(points) + font.get_descent(points))
	var inset: Vector2 = button.get_theme_stylebox(&"normal").get_minimum_size()
	assert_gte(button.size.x - inset.x, ink.x, "命令左右内边距之外容纳完整字形")
	assert_gte(button.size.y - inset.y, ink.y, "命令上下内边距之外容纳完整字形")


func _destroy(stage: LayoutFixture) -> void:
	stage.ui.release_for_quit()
	stage.box.release_for_quit()
	stage.canvas.queue_free()
