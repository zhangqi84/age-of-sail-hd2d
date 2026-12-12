# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 6254244781：物理点下限与窗口布局分离，九宫格纹理和边界统一落在整数像素。
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100, Vector2(1280, 720))


func test_retina_small_window_preserves_touch_and_font_point_floors() -> void:
	UiScale.configure(2.0, 80, Vector2(640, 360))
	assert_eq(UiScale.size(128, 150), Vector2(52, 60), "设计布局只乘窗口和偏好")
	assert_eq(UiScale.target(48), 88.0, "Retina热区不能缩到22pt")
	assert_eq(UiScale.font_size(20), 24, "Retina字号不能缩到12pt以下")
	UiScale.configure(3.0, 150, Vector2(1280, 720))
	assert_eq(UiScale.target(48), 132.0)
	assert_eq(UiScale.font_size(20), 36)


func test_large_design_dimensions_still_win_over_point_floors() -> void:
	UiScale.configure(2.0, 150, Vector2(2560, 1440))
	assert_eq(UiScale.target(48), 144.0)
	assert_eq(UiScale.font_size(20), 60)


func test_legacy_retina_clamped_controls_do_not_grow_on_preference_round_trip() -> void:
	UiScale.configure(2.0, 80)
	var button: Button = Button.new()
	button.custom_minimum_size = Vector2.ONE * UiScale.target()
	button.add_theme_font_size_override(&"font_size", UiScale.font_size(12))
	UiScale.configure(2.0, 100)
	UiScale.rescale_controls(button, 1.25)
	assert_eq(button.custom_minimum_size, Vector2(88, 88))
	assert_eq(button.get_theme_font_size(&"font_size"), 24)
	UiScale.configure(2.0, 80)
	UiScale.rescale_controls(button, 0.8)
	assert_eq(button.custom_minimum_size, Vector2(88, 88))
	assert_eq(button.get_theme_font_size(&"font_size"), 24)
	button.free()


func test_registered_control_refresh_enforces_new_device_point_floors() -> void:
	UiScale.configure(1.0, 100)
	var button: Button = Button.new()
	UiScale.touch_minimum(button, Vector2(48, 48))
	UiScale.control_font(button, 20)
	UiScale.configure(2.0, 80, Vector2(640, 360))
	UiScale.rescale_controls(button, 0.4)
	assert_eq(button.custom_minimum_size, Vector2(88, 88))
	assert_eq(button.get_theme_font_size(&"font_size"), 24)
	UiScale.configure(1.0, 100)
	UiScale.rescale_controls(button, 2.5)
	assert_eq(button.custom_minimum_size, Vector2(48, 48), "回程不把物理下限记成设计尺寸")
	assert_eq(button.get_theme_font_size(&"font_size"), 20)
	button.free()


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
