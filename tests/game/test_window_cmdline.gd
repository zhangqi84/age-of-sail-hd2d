# 验收：无（RC-356：命令行定的窗口不被启动时的窗口偏好盖掉；平台逻辑修复）
# 引擎用掉的窗口参数不进 OS.get_cmdline_args()，所以这里只摆引擎建出的窗口，不注入 --resolution。
extends GutTest


## 模拟桌面：屏幕区、当前窗口状态可设，记下每次改模式、改尺寸。
class FakeDesktop:
	extends DesktopPlatformServices
	var area: Rect2i = Rect2i(0, 0, 2560, 1440)
	var mode_now: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
	var size_now: Vector2i = Vector2i(1280, 720)
	var full_commits: int = 0

	func _available_window_rect() -> Rect2i:
		return area

	func _project_window_size() -> Vector2i:
		return Vector2i(1280, 720)

	func _project_window_mode() -> DisplayServer.WindowMode:
		return DisplayServer.WINDOW_MODE_WINDOWED

	func _current_mode() -> DisplayServer.WindowMode:
		return mode_now

	func _current_size() -> Vector2i:
		return size_now

	func _commit_window(
		_mode: DisplayServer.WindowMode, _size: Vector2i, _position: Vector2i
	) -> void:
		full_commits += 1


func _desktop(size: Vector2i, args: Array[String] = []) -> FakeDesktop:
	var desktop: FakeDesktop = FakeDesktop.new()
	desktop.size_now = size
	desktop.cmdline_args = PackedStringArray(args)
	return desktop


func test_engine_sized_window_is_kept_and_panel_shows_actual() -> void:
	for mode: String in ["windowed", "fullscreen"]:
		var desktop: FakeDesktop = _desktop(Vector2i(1920, 1080))
		var prefs: Dictionary = {"mode": mode, "size": [1280, 720]}
		var shown: Dictionary = desktop.apply_startup_window(prefs)
		assert_eq(desktop.full_commits, 0, "引擎按命令行建了 1920×1080：不套偏好，偏好全屏也不切")
		assert_eq(prefs, {"mode": mode, "size": [1280, 720]}, "偏好原样，不回写")
		assert_eq(shown, {"mode": "windowed", "size": [1920, 1080]}, "面板显示实际窗口")


func test_engine_fullscreen_is_kept() -> void:
	var desktop: FakeDesktop = _desktop(Vector2i(2560, 1440))
	desktop.mode_now = DisplayServer.WINDOW_MODE_FULLSCREEN
	var shown: Dictionary = desktop.apply_startup_window({"mode": "windowed", "size": [1280, 800]})
	assert_eq(desktop.full_commits, 0, "命令行全屏：不套偏好")
	assert_eq(shown, {"mode": "fullscreen", "size": [1280, 800]}, "面板显示实际全屏，尺寸留偏好值")


func test_engine_maximized_is_kept() -> void:
	var desktop: FakeDesktop = _desktop(Vector2i(2560, 1400))
	desktop.mode_now = DisplayServer.WINDOW_MODE_MAXIMIZED
	desktop.apply_startup_window({"mode": "fullscreen", "size": [1280, 800]})
	assert_eq(desktop.full_commits, 0, "命令行最大化：不动窗口")


func test_minimized_start_still_applies_preferences() -> void:
	var desktop: FakeDesktop = _desktop(Vector2i(1280, 720))
	desktop.mode_now = DisplayServer.WINDOW_MODE_MINIMIZED
	desktop.apply_startup_window({"mode": "windowed", "size": null})
	assert_eq(desktop.full_commits, 1, "系统最小化启动不当成命令行指定")


func test_default_window_applies_preferences() -> void:
	for mode: String in ["windowed", "fullscreen"]:
		var desktop: FakeDesktop = _desktop(Vector2i(1280, 720))
		var prefs: Dictionary = {"mode": mode, "size": [1280, 800]}
		var shown: Dictionary = desktop.apply_startup_window(prefs)
		assert_eq(desktop.full_commits, 1, "没给窗口参数：照旧整套应用偏好")
		assert_same(shown, prefs, "面板值就是偏好本身")


func test_small_screen_shrunk_window_still_applies_preferences() -> void:
	var desktop: FakeDesktop = _desktop(Vector2i(1200, 660))
	desktop.area = Rect2i(0, 0, 1200, 660)
	desktop.apply_startup_window({"mode": "windowed", "size": null})
	assert_eq(desktop.full_commits, 1, "屏幕放不下默认窗口被系统缩小：不当成命令行指定")


func test_keep_window_flag_covers_values_equal_to_defaults() -> void:
	var desktop: FakeDesktop = _desktop(Vector2i(1280, 720), ["--keep-window"])
	var prefs: Dictionary = {"mode": "fullscreen", "size": [1280, 800]}
	var shown: Dictionary = desktop.apply_startup_window(prefs)
	assert_eq(desktop.full_commits, 0, "明说保留：不动窗口")
	assert_eq(shown, {"mode": "windowed", "size": [1280, 720]}, "面板显示实际窗口")
	assert_eq(prefs, {"mode": "fullscreen", "size": [1280, 800]}, "偏好不回写")


func test_no_trusted_screen_changes_nothing() -> void:
	var desktop: FakeDesktop = _desktop(Vector2i(100, 100))
	desktop.area = Rect2i()
	var prefs: Dictionary = {"mode": "windowed", "size": [9000, 9000]}
	assert_same(desktop.apply_startup_window(prefs), prefs)
	assert_eq(desktop.full_commits, 0)
	assert_eq(prefs, {"mode": "windowed", "size": [9000, 9000]})
