@abstract class_name PlatformServices
extends RefCounted
## platforms.md §4 的 button_layout() 枚举；返回值只能取其一。
const LAYOUTS: Array[StringName] = [&"xbox", &"playstation", &"nintendo", &"keyboard", &"touch"]
var _suspend_callback: Callable
var _resume_callback: Callable

@abstract func storage() -> SaveBackend
@abstract func supports_quit() -> bool
@abstract func button_layout() -> StringName
@abstract func device_tier() -> int


## 按手柄名（Input.get_joy_name，SDL 映射库名称）粗分按键标识。
## 识别不出的手柄按 Xbox 标识：Godot 的 JOY_BUTTON_A 即下方键，与 Xbox 的 A 同位。
static func layout_for_joy_name(joy_name: String) -> StringName:
	var lower: String = joy_name.to_lower()
	for word: String in ["playstation", "dualshock", "dualsense", "ps3", "ps4", "ps5", "sony"]:
		if word in lower:
			return &"playstation"
	for word: String in ["nintendo", "switch", "joy-con"]:
		if word in lower:
			return &"nintendo"
	return &"xbox"


## 已连接手柄时取第一个手柄的标识，否则返回空。
static func connected_pad_layout() -> StringName:
	var pads: Array[int] = Input.get_connected_joypads()
	return &"" if pads.is_empty() else layout_for_joy_name(Input.get_joy_name(pads[0]))


## 系统软键盘是否可用；false时调用方直接使用选字界面或桌面输入框（CONTRACT 19）。
func supports_text_input() -> bool:
	return false


## 系统软键盘输入（CONTRACT 19起为协程，调用方必须await）。
## 返回玩家确认的文字；取消或不支持时返回空字符串，由调用方回退到选字界面。
## max_chars≤0表示不限；返回值已按max_chars截断，控制字符过滤仍由调用方负责。
## captions依次为[标题, 确认, 取消]的已本地化文字，平台层不读文案库。
func show_text_input(
	_initial: String, _max_chars: int = 0, _captions: PackedStringArray = PackedStringArray()
) -> String:
	# 基类同样让出一帧，保证所有实现对调用方都是协程，不出现同步/异步两种语义。
	var loop: SceneTree = Engine.get_main_loop() as SceneTree
	if loop != null:
		await loop.process_frame
	return ""


func supports_window_settings() -> bool:
	return false


func apply_window(_settings: Dictionary) -> void:
	pass


## 启动时按偏好设窗口；返回设置面板该显示的窗口值（命令行指定了的项取实际窗口）。默认同 apply_window。
func apply_startup_window(settings: Dictionary) -> Dictionary:
	apply_window(settings)
	return settings


func window_presets() -> Array[Vector2i]:
	return []


func on_suspend(callback: Callable) -> void:
	_suspend_callback = callback


func on_resume(callback: Callable) -> void:
	_resume_callback = callback


func notify_suspend() -> void:
	if _suspend_callback.is_valid():
		_suspend_callback.call()


func notify_resume() -> void:
	if _resume_callback.is_valid():
		_resume_callback.call()
