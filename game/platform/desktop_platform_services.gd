class_name DesktopPlatformServices
extends PlatformServices

const WINDOW_MULTIPLIERS: Array[int] = [2, 3, 4]
const HIGH_TIER_MAX_HEIGHT: int = 1200
const TIER_LOW: int = 0
const TIER_MEDIUM: int = 1
const TIER_HIGH: int = 2
## RC-356：引擎用掉的参数（--resolution、--windowed 等）不在 OS.get_cmdline_args() 里，只能看引擎建出的窗口。
## 窗口参数和工程默认相同时（例如只给 --windowed）看不出来，用这个开关明说“窗口照命令行，不套偏好”。
const KEEP_WINDOW: String = "--keep-window"
## 用例可注入。
var cmdline_args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
var _size_warning_sent: bool = false


func storage() -> SaveBackend:
	return UserDirSaveBackend.new()


func supports_quit() -> bool:
	return true


func button_layout() -> StringName:
	var pad: StringName = connected_pad_layout()
	return &"keyboard" if pad.is_empty() else pad


## DEC-DESKTOP-QUALITY（2026-10-26 用户批准）：画面高度不超过 1200 像素默认高档，超过默认中档
## （与海上高档关景深的分界一致）；虚拟显卡与软件渲染默认低档。画面高度取窗口所在屏幕的像素高，
## 即全屏时的渲染高度。无头没有屏幕，按高档。玩家在偏好里选了档位时不用这里。
func device_tier() -> int:
	if DisplayServer.get_name() == "headless":
		return TIER_HIGH
	var screen: int = DisplayServer.window_get_current_screen()
	return tier_for(
		DisplayServer.screen_get_size(screen).y, RenderingServer.get_video_adapter_type()
	)


static func tier_for(height: int, adapter: RenderingDevice.DeviceType) -> int:
	if adapter in [RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU, RenderingDevice.DEVICE_TYPE_CPU]:
		return TIER_LOW
	return TIER_HIGH if height <= HIGH_TIER_MAX_HEIGHT else TIER_MEDIUM


func supports_window_settings() -> bool:
	return true


func presets_for_area(area: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for multiplier: int in WINDOW_MULTIPLIERS:
		var size: Vector2i = Vector2i(640, 400) * multiplier
		if size.x <= area.x and size.y <= area.y:
			result.append(size)
	return result


func window_presets() -> Array[Vector2i]:
	if DisplayServer.get_name() == "headless":
		return []
	return presets_for_area(DisplayServer.screen_get_usable_rect().size)


func normalize_window_for_area(settings: Dictionary, area: Vector2i) -> Dictionary:
	var result: Dictionary = settings.duplicate(true)
	var raw: Variant = result.get("size")
	if raw is Array:
		var size: Array = raw
		if size.size() != 2 or not size[0] is int or not size[1] is int:
			result["size"] = null
		else:
			var width: int = size[0]
			var height: int = size[1]
			if width < 640 or height < 400 or width > area.x or height > area.y:
				result["size"] = null
	elif raw != null:
		result["size"] = null
	return result


func apply_window(settings: Dictionary) -> void:
	var area: Rect2i = _available_window_rect()
	if area.size.x <= 0 or area.size.y <= 0:
		# 无头环境没有可信屏幕边界，不能据虚构尺寸修改玩家偏好。
		return
	var normalized: Dictionary = normalize_window_for_area(settings, area.size)
	if settings.get("size") != normalized.get("size"):
		var requested: Variant = settings.get("size")
		# Dictionary按引用传递，使组合根持有的window设置也能看到回退null。
		settings["size"] = normalized.get("size")
		if not _size_warning_sent:
			_size_warning_sent = true
			Diagnostics.warn(
				&"settings.window_size_normalized", {"requested": requested, "usable": area.size}
			)
	var target: Vector2i = _project_window_size()
	var raw: Variant = normalized.get("size")
	if raw is Array:
		var size: Array = raw
		var width: int = size[0]
		var height: int = size[1]
		target = Vector2i(width, height)
	# 屏幕小于工程默认尺寸时仍须可见；null不代表保留上一次窗口大小。
	target = Vector2i(clampi(target.x, 1, area.size.x), clampi(target.y, 1, area.size.y))
	var mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN
		if normalized.get("mode", "windowed") == "fullscreen"
		else DisplayServer.WINDOW_MODE_WINDOWED
	)
	_commit_window(mode, target, area.position + (area.size - target) / 2)


## 启动时引擎建出的窗口是不是命令行定的：与工程默认不同才算。工程默认尺寸放不进屏幕可用区时系统会自己缩窗口，
## 不能当成命令行指定；最小化启动也不算。
static func startup_window_fixed(
	args: PackedStringArray,
	mode: DisplayServer.WindowMode,
	default_mode: DisplayServer.WindowMode,
	size: Vector2i,
	default_size: Vector2i,
	area: Vector2i
) -> bool:
	if KEEP_WINDOW in args:
		return true
	if mode == DisplayServer.WINDOW_MODE_MINIMIZED:
		return false
	if mode != default_mode:
		return true
	var fits: bool = default_size.x <= area.x and default_size.y <= area.y
	return mode == DisplayServer.WINDOW_MODE_WINDOWED and fits and size != default_size


## 启动时：命令行定了窗口就整窗不动（定了尺寸就是要窗口，偏好全屏也不切），偏好不改、不回写；没定照旧套偏好。
## 返回设置面板显示值：窗口照命令行时是实际窗口。
func apply_startup_window(settings: Dictionary) -> Dictionary:
	var area: Rect2i = _available_window_rect()
	if area.size.x <= 0 or area.size.y <= 0:
		return settings
	var mode: DisplayServer.WindowMode = _current_mode()
	var size: Vector2i = _current_size()
	var fixed: bool = startup_window_fixed(
		cmdline_args, mode, _project_window_mode(), size, _project_window_size(), area.size
	)
	print("NK2_WINDOW startup mode=%d size=%dx%d keep=%s" % [mode, size.x, size.y, fixed])
	if not fixed:
		apply_window(settings)
		return settings
	var shown: Dictionary = settings.duplicate(true)
	shown["mode"] = "windowed"
	if mode == DisplayServer.WINDOW_MODE_WINDOWED:
		shown["size"] = [size.x, size.y]
	elif mode != DisplayServer.WINDOW_MODE_MAXIMIZED:
		shown["mode"] = "fullscreen"
	return shown


func _current_mode() -> DisplayServer.WindowMode:
	return DisplayServer.window_get_mode()


func _current_size() -> Vector2i:
	return DisplayServer.window_get_size()


func _available_window_rect() -> Rect2i:
	return (
		Rect2i()
		if DisplayServer.get_name() == "headless"
		else DisplayServer.screen_get_usable_rect()
	)


func _project_window_mode() -> DisplayServer.WindowMode:
	var mode: int = ProjectSettings.get_setting("display/window/size/mode", 0)
	return mode as DisplayServer.WindowMode


func _project_window_size() -> Vector2i:
	var width: int = ProjectSettings.get_setting("display/window/size/window_width_override", 0)
	var height: int = ProjectSettings.get_setting("display/window/size/window_height_override", 0)
	if width <= 0:
		width = ProjectSettings.get_setting("display/window/size/viewport_width", 1280)
	if height <= 0:
		height = ProjectSettings.get_setting("display/window/size/viewport_height", 720)
	return Vector2i(width, height)


func _commit_window(mode: DisplayServer.WindowMode, size: Vector2i, position: Vector2i) -> void:
	DisplayServer.window_set_mode(mode)
	if mode == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(position)
