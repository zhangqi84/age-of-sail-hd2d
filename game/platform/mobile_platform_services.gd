# Android/iOS共用；运行时只通过平台接口选择，不依赖原生插件。
class_name MobilePlatformServices
extends PlatformServices

## device_tier编码（CONTRACT 19）：与hd2d.md §7画质档位一一对应。
const TIER_LOW: int = 0
const TIER_MEDIUM: int = 1
const TIER_HIGH: int = 2
const GIB: int = 1024 * 1024 * 1024
# 保守阈值：3 GiB以下的机型只给低档；6 GiB以上且GPU属已知高端系列才给高档。
const LOW_MEMORY_BYTES: int = 3 * GIB
const HIGH_MEMORY_BYTES: int = 6 * GIB
# 小写匹配；名单只用于降档或升档的保守判断，未知GPU一律按中档。
const LOW_GPU_PATTERNS: PackedStringArray = [
	"mali-4",
	"mali-t",
	"mali-g31",
	"mali-g51",
	"mali-g52",
	"mali-g57",
	"adreno (tm) 3",
	"adreno (tm) 4",
	"adreno (tm) 50",
	"adreno (tm) 51",
	"adreno (tm) 61",
	"powervr",
	"swiftshader",
	"llvmpipe",
]
const HIGH_GPU_PATTERNS: PackedStringArray = [
	"adreno (tm) 7",
	"adreno (tm) 8",
	"adreno (tm) 66",
	"adreno (tm) 69",
	"immortalis",
	"mali-g71",
	"mali-g72",
	"mali-g76",
	"mali-g77",
	"mali-g78",
	"mali-g710",
	"mali-g715",
	"mali-g720",
	"mali-g925",
	"xclipse",
	"apple",
]

## 覆盖层挂载点；未注入时挂到场景树根。
var overlay_host: Node
## 以下依赖可注入，无头测试据此模拟有软键盘的设备。
var keyboard_available: Callable = func() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD)
var keyboard_show: Callable = DisplayServer.virtual_keyboard_show
var keyboard_hide: Callable = DisplayServer.virtual_keyboard_hide
var memory_info: Callable = OS.get_memory_info
var adapter_name: Callable = RenderingServer.get_video_adapter_name
var rendering_method: Callable = RenderingServer.get_current_rendering_method
var _text_input: MobileTextInput


func storage() -> SaveBackend:
	return UserDirSaveBackend.new()


func supports_quit() -> bool:
	return false


func button_layout() -> StringName:
	# 移动端外接手柄时按手柄标识提示，否则为触屏。
	var pad: StringName = connected_pad_layout()
	return &"touch" if pad.is_empty() else pad


func device_tier() -> int:
	var memory: Dictionary = memory_info.call()
	var physical: int = memory.get("physical", -1)
	var adapter: String = adapter_name.call()
	var method: String = rendering_method.call()
	return tier_for(physical, adapter, method)


## 纯函数：physical为字节数（未知为-1），adapter为GPU名，method为当前渲染方式。
static func tier_for(physical: int, adapter: String, method: String) -> int:
	var gpu: String = adapter.to_lower()
	# Compatibility渲染器下HD-2D按低档跑（忠实2D已退役，移动版上线前重议），效果不应默认开启。
	if method == "gl_compatibility" or physical <= 0 or physical < LOW_MEMORY_BYTES:
		return TIER_LOW
	if _matches(gpu, LOW_GPU_PATTERNS):
		return TIER_LOW
	if physical >= HIGH_MEMORY_BYTES and _matches(gpu, HIGH_GPU_PATTERNS):
		return TIER_HIGH
	return TIER_MEDIUM


func supports_text_input() -> bool:
	var available: bool = keyboard_available.call()
	return available


func show_text_input(
	initial: String, max_chars: int = 0, captions: PackedStringArray = PackedStringArray()
) -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var host: Node = overlay_host
	if not is_instance_valid(host) and tree != null:
		host = tree.root
	if not supports_text_input() or host == null:
		if tree != null:
			await tree.process_frame
		return ""
	if is_instance_valid(_text_input):
		# 同时只允许一个软键盘请求；旧请求按取消返回。
		_text_input.cancel()
	var overlay: MobileTextInput = MobileTextInput.new()
	overlay.keyboard_show = keyboard_show
	overlay.keyboard_hide = keyboard_hide
	_text_input = overlay
	host.add_child(overlay)
	overlay.open(initial, max_chars, captions)
	var text: String = await overlay.finished
	if _text_input == overlay:
		_text_input = null
	return text


## 只读：当前打开的软键盘覆盖层，供宿主退出与测试使用。
func active_text_input() -> MobileTextInput:
	return _text_input if is_instance_valid(_text_input) else null


static func _matches(gpu: String, patterns: PackedStringArray) -> bool:
	for pattern: String in patterns:
		if gpu.contains(pattern):
			return true
	return false
