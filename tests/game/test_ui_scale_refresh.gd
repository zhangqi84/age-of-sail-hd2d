# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
extends GutTest


func before_each() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))


func after_each() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))


func test_initial_coordinator_scale_updates_existing_text_controls() -> void:
	UiScale.configure(1.0, 100)
	var ui: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	add_child_autofree(ui)
	add_child_autofree(box)
	add_child_autofree(coordinator)
	coordinator.set_process(false)
	var values: Dictionary = AppSettings.defaults()
	values.ui_scale_percent = 150
	coordinator.configure(
		ui,
		box,
		AppSettings.new(MemorySaveBackend.new()),
		values,
		"res://missing",
		ArtResolver.new("res://missing")
	)
	var next: Button = box._panel.find_children("*", "Button", true, false)[0] as Button
	assert_eq(box.portrait.custom_minimum_size, Vector2(192, 192))
	assert_gte(next.custom_minimum_size.y, 66.0)


func test_initial_eighty_percent_touch_clamp_does_not_grow_on_round_trips() -> void:
	UiScale.configure(1.0, 80)
	var button: Button = Button.new()
	button.custom_minimum_size = Vector2.ONE * UiScale.target()
	button.add_theme_font_size_override("font_size", UiScale.font_size(12))
	for cycle: int in range(3):
		var previous: float = UiScale.factor
		UiScale.configure(1.0, 100)
		UiScale.rescale_controls(button, UiScale.factor / previous)
		assert_eq(button.custom_minimum_size, Vector2(44, 44))
		previous = UiScale.factor
		UiScale.configure(1.0, 80)
		UiScale.rescale_controls(button, UiScale.factor / previous)
		assert_eq(button.custom_minimum_size, Vector2(44, 44))
		assert_gte(button.get_theme_font_size("font_size"), 12)
	button.free()


func test_existing_twelve_pt_font_stays_at_floor_when_reduced() -> void:
	UiScale.configure(1.0, 100)
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", 12)
	var previous: float = UiScale.factor
	UiScale.configure(1.0, 80)
	UiScale.rescale_controls(label, UiScale.factor / previous)
	assert_eq(label.get_theme_font_size("font_size"), 12)
	label.free()


func test_travel_three_times_window_font_and_grid_stay_in_safe_area() -> void:
	UiScale.configure(1.0, 100, Vector2(3840, 2160))
	var travel: TravelInput = TravelInput.new()
	travel.sea = true
	add_child_autofree(travel)
	await get_tree().process_frame
	var panel: GridContainer = travel._buttons.get_child(0)
	var safe: Rect2 = Rect2(0, 0, 3840, 2160)
	travel.layout_in_safe_rect(panel, safe)
	assert_lte(panel.position.x + panel.get_combined_minimum_size().x, safe.end.x)
	for button: Button in panel.get_children():
		assert_eq(button.custom_minimum_size.x, 144.0)
		assert_eq(button.custom_minimum_size.y, 144.0)
		assert_eq(button.get_theme_font_size("font_size"), 72)


func test_travel_dimensions_are_path_independent_for_window_dpi_and_preference_scales() -> void:
	UiScale.configure(1.0, 80)
	var travel: TravelInput = TravelInput.new()
	travel.sea = true
	add_child_autofree(travel)
	await get_tree().process_frame
	var panel: GridContainer = travel._buttons.get_child(0)
	for viewport: Vector2 in [Vector2(640, 720), Vector2(3840, 2160), Vector2(1280, 720)]:
		for device: float in [1.0, 2.0, 3.0, 1.0]:
			for percent: int in [80, 100, 125, 150, 100, 80]:
				var previous: float = UiScale.factor
				UiScale.configure(device, percent, viewport)
				UiScale.rescale_controls(travel, UiScale.factor / previous)
				travel.layout_in_safe_rect(panel, Rect2(Vector2.ZERO, viewport))
				assert_lte(panel.position.x + panel.get_combined_minimum_size().x, viewport.x)
				for button: Button in panel.get_children():
					assert_eq(button.custom_minimum_size, Vector2.ONE * UiScale.target(48))
					assert_eq(button.get_theme_font_size("font_size"), UiScale.font_size(24))


func test_exact_logical_sizes_survive_creation_at_eighty_percent() -> void:
	UiScale.configure(1.0, 80)
	var control: Label = Label.new()
	UiScale.control_minimum(control, Vector2(128, 150))
	UiScale.control_constant(control, &"separation", 8)
	UiScale.control_font(control, 18)
	var previous: float = UiScale.factor
	UiScale.configure(1.0, 100)
	UiScale.rescale_controls(control, UiScale.factor / previous)
	assert_eq(control.custom_minimum_size, Vector2(128, 150))
	assert_eq(control.get_theme_font_size("font_size"), 18)
	assert_eq(control.get_theme_constant("separation"), 8)
	control.free()


func test_refresh_relayouts_travel_without_window_resize() -> void:
	UiScale.configure(1.0, 100)
	var travel: TravelInput = TravelInput.new()
	add_child_autofree(travel)
	await get_tree().process_frame
	var panel: GridContainer = travel._buttons.get_child(0)
	assert_eq(panel.position.x, 16.0)
	var previous: float = UiScale.factor
	UiScale.configure(3.0, 150, Vector2(1280, 720))
	UiScale.rescale_controls(travel, UiScale.factor / previous)
	assert_eq(panel.position.x, 24.0)


func test_existing_save_list_recomputes_page_capacity_on_scale_change() -> void:
	UiScale.configure(1.0, 100, Vector2(1080, 1920))
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	for index: int in range(40):
		menu.slots.append(SaveSlotStatus.new())
		menu.options.append(MenuOption.make(index, TextRef.ui("test"), true))
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(1080, 1920)
	add_child_autofree(viewport)
	var list: SaveSlotList = SaveSlotList.new()
	viewport.add_child(list)
	list.build(menu, func(ref: TextRef) -> String: return String(ref.id))
	var before: int = list.rows_per_page
	var previous: float = UiScale.factor
	UiScale.configure(3.0, 150, Vector2(1080, 1920))
	UiScale.rescale_controls(list, UiScale.factor / previous)
	assert_lt(list.rows_per_page, before)
	assert_eq(list.buttons.size(), list.rows_per_page)
	await get_tree().process_frame


func test_long_menu_labels_and_hint_wrap_inside_high_dpi_phone_width() -> void:
	UiScale.configure(3.0, 150, Vector2(1080, 1700))
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(1080, 1700)
	add_child_autofree(viewport)
	var ui: GameUi = GameUi.new()
	viewport.add_child(ui)
	ui.text_service = TextService.new()
	var theme: Theme = Theme.new()
	theme.default_font_size = UiScale.font_size(24)
	ui._root.theme = theme
	ui._begin(&"menu", "title", false)
	var button: Button = ui._button("continue navigation progress with a very long title", 0)
	ui._finish_build()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_lte(button.get_global_rect().end.x, 1080.0)
	assert_lte(ui._hint.get_global_rect().end.x, 1080.0)
	assert_gte(ui._panel.position.y, UiScale.target() + UiScale.px(24))


func test_shrinking_preference_button_keeps_its_actual_rect_inside_safe_area() -> void:
	UiScale.configure(1.0, 100)
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(1080, 1700)
	add_child_autofree(viewport)
	var ui: GameUi = GameUi.new()
	var box: GameTextBox = GameTextBox.new()
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	viewport.add_child(ui)
	viewport.add_child(box)
	viewport.add_child(coordinator)
	coordinator.set_process(false)
	coordinator.configure(
		ui,
		box,
		AppSettings.new(MemorySaveBackend.new()),
		AppSettings.defaults(),
		"res://missing",
		ArtResolver.new("res://missing")
	)
	await get_tree().process_frame
	coordinator.preferences.ui_scale_percent = 80
	coordinator._refresh_scale()
	await get_tree().process_frame
	assert_lte(coordinator.preference_button.get_global_rect().end.x, 1080.0)


func test_text_box_narrow_window_caps_minimum_width() -> void:
	UiScale.configure(3.0, 150, Vector2(640, 720))
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(640, 720)
	add_child_autofree(viewport)
	var box: GameTextBox = GameTextBox.new()
	viewport.add_child(box)
	box._layout()
	await get_tree().process_frame
	assert_lte(box._panel.get_global_rect().end.x, 640.0)
