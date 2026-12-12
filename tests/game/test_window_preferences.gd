# 需求：REQ-M13-HELP   验收：ACC-X-PORTABLE、ACC-M13-HELP
extends GutTest


class SimulatedDesktop:
	extends DesktopPlatformServices
	var area: Rect2i = Rect2i(100, 50, 1920, 1080)
	var default_size: Vector2i = Vector2i(1280, 720)
	var actual_size: Vector2i = Vector2i(9000, 9000)
	var actual_position: Vector2i
	var actual_mode: int = -1

	func _available_window_rect() -> Rect2i:
		return area

	func _project_window_size() -> Vector2i:
		return default_size

	func _commit_window(mode: DisplayServer.WindowMode, size: Vector2i, position: Vector2i) -> void:
		actual_mode = mode
		if mode == DisplayServer.WINDOW_MODE_WINDOWED:
			actual_size = size
			actual_position = position


## ACC-M13-HELP-C03：真实JSON往返后，新AppSettings实例保留合法窗口预设。
func test_window_preset_survives_json_restart_and_platform_normalization() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var preferences: Dictionary = AppSettings.defaults()
	preferences["window"] = {"mode": "windowed", "size": [1280, 800]}
	assert_eq(AppSettings.new(backend).save_settings(preferences), OK)
	var disk_json: Dictionary = JSON.parse_string(
		backend.read(AppSettings.NAME).get_string_from_utf8()
	)
	var disk_window: Dictionary = disk_json["window"]
	var disk_size: Array = disk_window["size"]
	assert_eq(typeof(disk_size[0]), TYPE_FLOAT, "重现JSON解析数值为float的真实边界")
	var reloaded: Dictionary = AppSettings.new(backend).load_settings()
	var window: Dictionary = reloaded["window"]
	var desktop: SimulatedDesktop = SimulatedDesktop.new()
	Diagnostics.clear()
	desktop.apply_window(window)
	var retained: bool = window["size"] == [1280, 800]
	assert_true(retained, "合法预设不可在重启后被误归一为null")
	assert_eq(desktop.actual_size, Vector2i(1280, 800))
	assert_eq(Diagnostics.history().size(), 0)
	assert_eq(AppSettings.new(backend).save_settings(reloaded), OK)
	var second_restart: Dictionary = AppSettings.new(backend).load_settings()
	var second_window: Dictionary = second_restart["window"]
	var retained_again: bool = second_window["size"] == [1280, 800]
	assert_true(retained_again, "再次保存/重启仍保留同一预设")
	var actual_size: Array = second_window["size"] if second_window["size"] is Array else []
	assert_eq(actual_size.size(), 2)
	if actual_size.size() == 2:
		assert_eq(typeof(actual_size[0]), TYPE_INT)
		assert_eq(typeof(actual_size[1]), TYPE_INT)


# 验收：ACC-X-PORTABLE
func test_desktop_presets_filter_and_mobile_hides_settings() -> void:
	var desktop: DesktopPlatformServices = DesktopPlatformServices.new()
	assert_true(desktop.has_method("window_presets"))
	if not desktop.has_method("window_presets"):
		return
	var presets: Array = desktop.call("presets_for_area", Vector2i(1920, 1080))
	assert_eq(presets, [Vector2i(1280, 800)])
	var desktop_supported: bool = desktop.call("supports_window_settings")
	assert_true(desktop_supported)
	var mobile_supported: bool = MobilePlatformServices.new().call("supports_window_settings")
	assert_false(mobile_supported)
	var normalized: Dictionary = desktop.call(
		"normalize_window_for_area",
		{"mode": "windowed", "size": [2560, 1600]},
		Vector2i(1920, 1080)
	)
	assert_true(normalized["size"] == null)
	desktop.call("apply_window", {"mode": "windowed", "size": null})


## ACC-M13-HELP-C03：无效窗口尺寸归一到调用方字典，实际恢复工程默认并居中。
func test_oversize_restores_default_and_normalizes_owner_preference() -> void:
	var desktop: SimulatedDesktop = SimulatedDesktop.new()
	var preferences: Dictionary = {"window": {"mode": "windowed", "size": [9000, 9000]}}
	var window: Dictionary = preferences["window"]
	Diagnostics.clear()
	desktop.apply_window(window)
	var normalized: Dictionary = preferences["window"]
	assert_true(normalized["size"] == null)
	assert_eq(desktop.actual_size, Vector2i(1280, 720))
	assert_eq(desktop.actual_position, Vector2i(420, 230))
	assert_eq(desktop.actual_mode, DisplayServer.WINDOW_MODE_WINDOWED)
	assert_eq(Diagnostics.history().size(), 1)
	var diagnostic: Dictionary = Diagnostics.history()[0]
	var code: StringName = diagnostic["code"]
	assert_eq(code, &"settings.window_size_normalized")
	desktop.apply_window(window)
	assert_eq(Diagnostics.history().size(), 1)


## ACC-M13-HELP-C03
func test_null_size_resets_previous_size_and_fits_small_screen() -> void:
	var desktop: SimulatedDesktop = SimulatedDesktop.new()
	var window: Dictionary = {"mode": "windowed", "size": null}
	Diagnostics.clear()
	desktop.apply_window(window)
	assert_eq(desktop.actual_size, Vector2i(1280, 720))
	assert_eq(Diagnostics.history().size(), 0, "显式null是合法默认，不是损坏偏好")
	desktop.area = Rect2i(20, 30, 800, 600)
	desktop.apply_window(window)
	assert_eq(desktop.actual_size, Vector2i(800, 600))
	assert_eq(desktop.actual_position, Vector2i(20, 30))


## ACC-M13-HELP-C03
func test_valid_size_survives_and_fullscreen_keeps_normalized_null() -> void:
	var desktop: SimulatedDesktop = SimulatedDesktop.new()
	var window: Dictionary = {"mode": "windowed", "size": [1280, 800]}
	Diagnostics.clear()
	desktop.apply_window(window)
	assert_eq(desktop.actual_size, Vector2i(1280, 800))
	assert_eq(desktop.actual_position, Vector2i(420, 190))
	assert_eq(Diagnostics.history().size(), 0)
	window = {"mode": "fullscreen", "size": [9000, 9000]}
	desktop.apply_window(window)
	assert_true(window["size"] == null)
	assert_eq(desktop.actual_mode, DisplayServer.WINDOW_MODE_FULLSCREEN)
	assert_eq(desktop.actual_size, Vector2i(1280, 800), "全屏调用不强行改窗口模式下的尺寸")
