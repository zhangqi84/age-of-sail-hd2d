# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT
# #290：窗口与偏好决定设计布局，触控与字号下限按设备物理点换算。
extends GutTest


func before_each() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))


func after_each() -> void:
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))


func test_scale_module_exists() -> void:
	assert_true(ResourceLoader.exists("res://game/ui/ui_scale.gd"))


func test_window_and_preference_scales_preserve_logical_touch_and_font_floors() -> void:
	for viewport: Vector2 in [Vector2(640, 360), Vector2(1280, 720), Vector2(3840, 2160)]:
		var window_factor: float = minf(viewport.x / 1280.0, viewport.y / 720.0)
		for device: float in [1.0, 2.0, 3.0]:
			for percent: int in [80, 100, 125, 150]:
				UiScale.configure(device, percent, viewport)
				assert_almost_eq(UiScale.factor, window_factor * percent / 100.0, 0.0001)
				assert_gte(UiScale.target(44) / device, 44.0)
				assert_gte(UiScale.font_size(12) / device, 12.0)


func test_different_device_dpi_keeps_the_same_logical_layout() -> void:
	for viewport: Vector2 in [Vector2(640, 720), Vector2(1280, 720), Vector2(3840, 2160)]:
		for percent: int in [80, 100, 125, 150]:
			UiScale.configure(1.0, percent, viewport)
			var baseline_factor: float = UiScale.factor
			var baseline_size: Vector2 = UiScale.size(128, 150)
			for device: float in [2.0, 3.0]:
				UiScale.configure(device, percent, viewport)
				assert_eq(UiScale.device_factor, device)
				assert_eq(UiScale.factor, baseline_factor)
				assert_eq(UiScale.size(128, 150), baseline_size)
				assert_gte(UiScale.target(48) / device, 44.0)
				assert_gte(UiScale.font_size(24) / device, 12.0)


func test_existing_controls_refresh_fonts_and_targets_without_scaling_world() -> void:
	var root: Node2D = Node2D.new()
	var button: Button = Button.new()
	button.custom_minimum_size = Vector2(44, 44)
	button.add_theme_font_size_override("font_size", 24)
	root.add_child(button)
	var previous: float = UiScale.factor
	# 三倍布局来自两倍窗口与150%偏好，不能用设备DPI模拟。
	UiScale.configure(2.0, 150, Vector2(2560, 1440))
	UiScale.rescale_controls(root, UiScale.factor / previous)
	assert_eq(button.get_theme_font_size("font_size"), 72)
	assert_eq(button.custom_minimum_size, Vector2(132, 132))
	assert_eq(root.scale, Vector2.ONE)
	previous = UiScale.factor
	UiScale.configure(3.0, 80, Vector2(1280, 720))
	UiScale.rescale_controls(root, UiScale.factor / previous)
	assert_gte(button.custom_minimum_size.y, 132.0)
	assert_eq(button.get_theme_font_size("font_size"), 36)
	assert_eq(root.scale, Vector2.ONE)
	root.free()
