# DEC-REBIND / #298：改键只修改应用输入映射，不触碰规则和存档。
class_name GameInputBindings
extends RefCounted

## 可以单独绑修饰键的动作（按住生效）与允许的修饰键。
const HOLD_ACTIONS: Array[StringName] = [&"app_run"]
## HOLD_ACTIONS 的手柄键由视图直接读扳机，固定不可改绑，键帽写这个。
const FIXED_PAD_CAP: String = "RT"
const HOLD_MODIFIERS: Array[int] = [KEY_SHIFT, KEY_CTRL, KEY_ALT]
const ALIASES: Array[Array] = [
	[&"app_up", &"app_dir_0"],
	[&"app_right", &"app_dir_2"],
	[&"app_down", &"app_dir_4"],
	[&"app_left", &"app_dir_6"],
	[&"app_info", &"app_sidebar_0"]
]
const SYSTEM: StringName = &"app_fullscreen"
# Godot @GlobalScope.Key / core/os/keyboard.h 的已定义连续区段；不把保留孔洞当按键。
# 包括国际Globe/JIS键、媒体/启动键与全部小键盘；修饰位单独存在descriptor字段。
const SPECIAL_KEY_RANGES: Array[Vector2i] = [
	Vector2i(KEY_ESCAPE, KEY_F35),
	Vector2i(KEY_BACK, KEY_VOLUMEUP),
	Vector2i(KEY_MEDIAPLAY, KEY_JIS_KANA),
	Vector2i(KEY_KP_MULTIPLY, KEY_KP_9)
]
const OTHER_SPECIAL_KEYS: Array[int] = [KEY_MENU, KEY_HYPER, KEY_HELP]
const KEY_NAMES: Dictionary = {
	# 单独的修饰键只给“按住”类动作（HOLD_ACTIONS）。
	KEY_SHIFT: "shift",
	KEY_CTRL: "ctrl",
	KEY_ALT: "alt",
	KEY_ESCAPE: "escape",
	KEY_TAB: "tab",
	KEY_BACKTAB: "backtab",
	KEY_BACKSPACE: "backspace",
	KEY_ENTER: "enter",
	KEY_KP_ENTER: "kp_enter",
	KEY_INSERT: "insert",
	KEY_DELETE: "delete",
	KEY_PAUSE: "pause",
	KEY_PRINT: "print",
	KEY_SYSREQ: "sysreq",
	KEY_CLEAR: "clear",
	KEY_HOME: "home",
	KEY_END: "end",
	KEY_LEFT: "left",
	KEY_UP: "up",
	KEY_RIGHT: "right",
	KEY_DOWN: "down",
	KEY_PAGEUP: "pageup",
	KEY_PAGEDOWN: "pagedown",
	KEY_CAPSLOCK: "capslock",
	KEY_NUMLOCK: "numlock",
	KEY_SCROLLLOCK: "scrolllock",
	KEY_MENU: "menu",
	KEY_HYPER: "hyper",
	KEY_HELP: "help",
	KEY_BACK: "back",
	KEY_FORWARD: "forward",
	KEY_STOP: "stop",
	KEY_REFRESH: "refresh",
	KEY_VOLUMEDOWN: "volumedown",
	KEY_VOLUMEMUTE: "volumemute",
	KEY_VOLUMEUP: "volumeup",
	KEY_MEDIAPLAY: "mediaplay",
	KEY_MEDIASTOP: "mediastop",
	KEY_MEDIAPREVIOUS: "mediaprevious",
	KEY_MEDIANEXT: "medianext",
	KEY_MEDIARECORD: "mediarecord",
	KEY_HOMEPAGE: "homepage",
	KEY_FAVORITES: "favorites",
	KEY_SEARCH: "search",
	KEY_STANDBY: "standby",
	KEY_OPENURL: "openurl",
	KEY_LAUNCHMAIL: "launchmail",
	KEY_LAUNCHMEDIA: "launchmedia",
	KEY_GLOBE: "globe",
	KEY_KEYBOARD: "keyboard",
	KEY_JIS_EISU: "jis_eisu",
	KEY_JIS_KANA: "jis_kana",
	KEY_SPACE: "space",
}
const PAD_NAMES: Array[String] = [
	"a",
	"b",
	"x",
	"y",
	"back",
	"guide",
	"start",
	"left_stick",
	"right_stick",
	"left_shoulder",
	"right_shoulder",
	"dpad_up",
	"dpad_down",
	"dpad_left",
	"dpad_right",
	"misc1",
	"paddle1",
	"paddle2",
	"paddle3",
	"paddle4",
	"touchpad"
]
## 手柄按钮的键帽图形键名：keycap.<名> 切图，或 HdKeycap 程序画的十字键；表里没有的按钮写短标签。
const PAD_CAPS: Dictionary[int, String] = {
	JOY_BUTTON_A: "a",
	JOY_BUTTON_B: "b",
	JOY_BUTTON_X: "x",
	JOY_BUTTON_Y: "y",
	JOY_BUTTON_LEFT_SHOULDER: "lb",
	JOY_BUTTON_RIGHT_SHOULDER: "rb",
	JOY_BUTTON_START: "start.xbox",
	JOY_BUTTON_DPAD_UP: "dpad_up",
	JOY_BUTTON_DPAD_DOWN: "dpad_down",
	JOY_BUTTON_DPAD_LEFT: "dpad_left",
	JOY_BUTTON_DPAD_RIGHT: "dpad_right",
}
static var _display_text: TextService
static var _defaults: Dictionary = {}
# 仅用于隔离测试布局变换；默认由当前显示后端提供真实布局服务。
static var _layout_mapper: Callable


## 从唯一动作表获取可改动作；滚轮、鼠标及系统全屏不在此页改绑。
static func actions() -> Array[StringName]:
	var result: Array[StringName] = []
	for action: StringName in GameInputActions.KEYS:
		if action != SYSTEM:
			result.append(action)
	return result


## 启动、偏好变化时调用。任何损坏条目让整组退回默认，避免半应用。
static func apply(value: Variant) -> Dictionary:
	_ensure_defaults()
	var maps: Dictionary = AppSettings.normalize_keymaps(value)
	var valid: bool = value == null or value is Dictionary
	if valid:
		var source: Dictionary = value if value is Dictionary else {}
		valid = not maps.is_empty() or source.is_empty()
	if valid:
		valid = _valid_maps(maps)
	if not valid:
		Diagnostics.warn(&"input.keymaps_invalid")
		maps = {}
	_restore_defaults()
	for action: String in maps:
		var slots: Dictionary = maps[action]
		for device_kind: String in slots:
			var binding: Dictionary = slots[device_kind]
			_replace(StringName(action), device_kind, _decode(binding))
	return maps.duplicate(true)


static func reset() -> Dictionary:
	return apply({})


## 手柄键由视图直接读、不能改绑的动作：走／跑切换固定 RT。
static func is_fixed(action: StringName, device_kind: String) -> bool:
	return device_kind == "gamepad" and action in HOLD_ACTIONS


## 拒绝冲突；原动作表中已存在的合法共享、方向/侧栏别名保持可用。
static func rebind(
	value: Variant, action: StringName, device_kind: String, event: InputEvent
) -> Dictionary:
	var maps: Dictionary = apply(value)
	if action not in actions() or device_kind not in ["keyboard", "gamepad"]:
		return _failure(maps, "reserved")
	if is_fixed(action, device_kind):
		return _failure(maps, "reserved")
	var binding: Dictionary = _encode(event, device_kind, action)
	if binding.is_empty():
		return _failure(maps, "unsupported")
	if event is InputEventKey:
		var key: InputEventKey = event
		if key.keycode == KEY_F11 or key.physical_keycode == KEY_F11:
			return _failure(maps, "reserved")
	var aliases: Array[StringName] = _device_aliases(action, device_kind)
	for other: StringName in GameInputActions.KEYS:
		if other in aliases:
			continue
		for existing: InputEvent in InputMap.action_get_events(other):
			if _same(existing, event):
				return {"ok": false, "keymaps": maps, "error": "conflict", "conflict": other}
	for member: StringName in aliases:
		var slots: Dictionary = maps.get(String(member), {})
		slots[device_kind] = binding.duplicate(true)
		maps[String(member)] = slots
	return {"ok": true, "keymaps": maps, "error": "", "conflict": &""}


## 显示全部当前键位（包括保留的鼠标/摇杆以外的同设备多绑定）。
static func binding_text(
	action: StringName, device_kind: String, text: TextService = null
) -> String:
	if text == null:
		if _display_text == null:
			_display_text = TextService.load_from("res://content/text")
		text = _display_text
	var names: PackedStringArray = []
	for event: InputEvent in InputMap.action_get_events(action):
		if not _matches_device(event, device_kind):
			continue
		var label: String = _event_label(event, text)
		if label not in names:
			names.append(label)
	return _display(text, "separator").join(names)


## 与 action 共用键位、改一处一起变的动作（含自己）。device_kind 为空时不分设备，只看是否同组。
static func linked_actions(action: StringName, device_kind: String = "") -> Array[StringName]:
	_ensure_defaults()
	if device_kind.is_empty():
		return _aliases(action)
	return _device_aliases(action, device_kind)


## 键帽用：这个动作在该设备上的每个键位一项 [图形键名, 键帽短字]（A4 按键设置页、帮助页、提示条）。
## 短字取 ui:bindings.cap.*（Esc、PgUp、L3 这类键帽刻字），没有就用 binding_text 的那套名字。
static func binding_caps(
	action: StringName, device_kind: String, text: TextService = null
) -> Array[PackedStringArray]:
	if text == null:
		if _display_text == null:
			_display_text = TextService.load_from("res://content/text")
		text = _display_text
	var result: Array[PackedStringArray] = []
	if is_fixed(action, device_kind):
		result.append(PackedStringArray(["", FIXED_PAD_CAP]))
		return result
	var seen: PackedStringArray = []
	for event: InputEvent in InputMap.action_get_events(action):
		if not _matches_device(event, device_kind):
			continue
		var cap: PackedStringArray = event_cap(event, text)
		var identity: String = cap[0] + "|" + cap[1]
		if identity not in seen:
			seen.append(identity)
			result.append(cap)
	return result


## 单个键位的键帽：[图形键名, 键帽短字]；键盘键一律程序排字，图形键名为空。
static func event_cap(event: InputEvent, text: TextService) -> PackedStringArray:
	if event is InputEventJoypadButton:
		var button: int = (event as InputEventJoypadButton).button_index
		var id: String = PAD_CAPS.get(button, "")
		var short: String = (
			"bindings.cap.pad."
			+ (PAD_NAMES[button] if button >= 0 and button < PAD_NAMES.size() else "")
		)
		if text.has(StringName("ui:" + short)):
			return [id, text.plain(TextRef.ui(short))]
		return [id, _event_label(event, text)]
	var key: InputEventKey = event as InputEventKey
	var code: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
	var parts: PackedStringArray = []
	for pair: Array in [
		[key.ctrl_pressed, "ctrl"],
		[key.alt_pressed, "alt"],
		[key.shift_pressed, "shift"],
		[key.meta_pressed, "meta"]
	]:
		if pair[0]:
			parts.append(_display(text, str(pair[1])))
	var name: String = KEY_NAMES.get(code, "")
	if not name.is_empty() and text.has(StringName("ui:bindings.cap." + name)):
		parts.append(text.plain(TextRef.ui("bindings.cap." + name)))
	else:
		parts.append(_key_label(code, text))
	return ["", _display(text, "chord_separator").join(parts)]


static func _display(text: TextService, key: String, args: Array = []) -> String:
	return text.plain(TextRef.ui("bindings.key." + key, args))


static func _event_label(event: InputEvent, text: TextService) -> String:
	if event is InputEventJoypadButton:
		var button: int = (event as InputEventJoypadButton).button_index
		if button >= 0 and button < PAD_NAMES.size():
			return text.plain(TextRef.ui("bindings.pad." + PAD_NAMES[button]))
		return _display(text, "button", [button])
	var key: InputEventKey = event as InputEventKey
	var code: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
	var parts: PackedStringArray = []
	if key.ctrl_pressed:
		parts.append(_display(text, "ctrl"))
	if key.alt_pressed:
		parts.append(_display(text, "alt"))
	if key.shift_pressed:
		parts.append(_display(text, "shift"))
	if key.meta_pressed:
		parts.append(_display(text, "meta"))
	parts.append(_key_label(code, text))
	return _display(text, "chord_separator").join(parts)


static func _key_label(code: int, text: TextService) -> String:
	if KEY_NAMES.has(code):
		var name: String = KEY_NAMES[code]
		return _display(text, name)
	if code >= KEY_F1 and code <= KEY_F35:
		return _display(text, "function", [code - KEY_F1 + 1])
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return _display(text, "kp", [str(code - KEY_KP_0)])
	var operators: Dictionary = {
		KEY_KP_MULTIPLY: "*",
		KEY_KP_DIVIDE: "/",
		KEY_KP_SUBTRACT: "-",
		KEY_KP_PERIOD: ".",
		KEY_KP_ADD: "+"
	}
	if operators.has(code):
		var symbol: String = operators[code]
		return _display(text, "kp", [symbol])
	if code >= KEY_LAUNCH0 and code <= KEY_LAUNCHF:
		return _display(text, "launch", [code - KEY_LAUNCH0])
	return String.chr(code)


static func _ensure_defaults() -> void:
	if not _defaults.is_empty():
		return
	var previous: Dictionary = {}
	for action: StringName in GameInputActions.KEYS:
		if InputMap.has_action(action):
			previous[action] = InputMap.action_get_events(action)
			InputMap.erase_action(action)
	GameInputActions.register()
	for action: StringName in GameInputActions.KEYS:
		_defaults[action] = InputMap.action_get_events(action)
		if previous.has(action):
			InputMap.action_erase_events(action)
			for event: InputEvent in previous[action]:
				InputMap.action_add_event(action, event)


static func _restore_defaults() -> void:
	for action: StringName in _defaults:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for event: InputEvent in _defaults[action]:
			InputMap.action_add_event(action, event)


static func _replace(action: StringName, device_kind: String, replacement: InputEvent) -> void:
	for event: InputEvent in InputMap.action_get_events(action):
		if _replaceable(action, device_kind, event):
			InputMap.action_erase_event(action, event)
	InputMap.action_add_event(action, replacement)


## 同步共有按键；各动作独有的原版数字/小键盘等快捷键继续保留。
static func _replaceable(action: StringName, device_kind: String, event: InputEvent) -> bool:
	if not _matches_device(event, device_kind):
		return false
	var group: Array[StringName] = _device_aliases(action, device_kind)
	if group.size() == 1:
		return true
	for member: StringName in group:
		var shared: bool = false
		for candidate: InputEvent in _defaults[member]:
			if _matches_device(candidate, device_kind) and _same(candidate, event):
				shared = true
		if not shared:
			return false
	return true


static func _device_aliases(action: StringName, device_kind: String) -> Array[StringName]:
	var group: Array[StringName] = _aliases(action)
	if group.size() == 1:
		return group
	for event: InputEvent in _defaults[group[0]]:
		if not _matches_device(event, device_kind):
			continue
		var shared: bool = true
		for member: StringName in group:
			var found: bool = false
			for candidate: InputEvent in _defaults[member]:
				if _same(event, candidate):
					found = true
			shared = shared and found
		if shared:
			return group
	return [action]


static func _matches_device(event: InputEvent, device_kind: String) -> bool:
	return event is InputEventKey if device_kind == "keyboard" else event is InputEventJoypadButton


static func _aliases(action: StringName) -> Array[StringName]:
	var result: Array[StringName] = [action]
	for group: Array in ALIASES:
		if action in group:
			result.assign(group)
			break
	return result


static func _failure(maps: Dictionary, error: String) -> Dictionary:
	return {"ok": false, "keymaps": maps, "error": error, "conflict": &""}


## 单独的修饰键只给“按住”类动作（用户 2026-11-24：跑步默认 Shift），其他动作照旧不许。
static func _encode(event: InputEvent, device_kind: String, action: StringName = &"") -> Dictionary:
	if device_kind == "keyboard" and event is InputEventKey:
		var key: InputEventKey = event
		var code: int = key.physical_keycode if key.physical_keycode != 0 else key.keycode
		var hold: bool = action in HOLD_ACTIONS and code in HOLD_MODIFIERS
		if not hold and not _valid_keycode(code):
			return {}
		# 按下修饰键本身的事件会带上自己的修饰标记，不算组合键。
		return {
			"kind": "key",
			"code": code,
			"physical": key.physical_keycode != 0,
			"shift": key.shift_pressed and not (hold and code == KEY_SHIFT),
			"ctrl": key.ctrl_pressed and not (hold and code == KEY_CTRL),
			"alt": key.alt_pressed and not (hold and code == KEY_ALT),
			"meta": key.meta_pressed
		}
	if device_kind == "gamepad" and event is InputEventJoypadButton:
		var button: InputEventJoypadButton = event
		return {"kind": "button", "button": button.button_index}
	return {}


static func _decode(binding: Dictionary) -> InputEvent:
	if binding.kind == "button":
		var button: InputEventJoypadButton = InputEventJoypadButton.new()
		button.button_index = binding.button
		return button
	var key: InputEventKey = InputEventKey.new()
	if binding.physical:
		key.physical_keycode = binding.code
	else:
		key.keycode = binding.code
	key.shift_pressed = binding.shift
	key.ctrl_pressed = binding.ctrl
	key.alt_pressed = binding.alt
	key.meta_pressed = binding.meta
	return key


static func _same(first: InputEvent, second: InputEvent) -> bool:
	if first is InputEventKey and second is InputEventKey:
		var a: InputEventKey = first
		var b: InputEventKey = second
		if (
			a.shift_pressed != b.shift_pressed
			or a.ctrl_pressed != b.ctrl_pressed
			or a.alt_pressed != b.alt_pressed
			or a.meta_pressed != b.meta_pressed
		):
			return false
		if a.physical_keycode != 0 and b.physical_keycode != 0:
			return a.physical_keycode == b.physical_keycode
		return _logical_code(a) == _logical_code(b)
	return (
		first is InputEventJoypadButton
		and second is InputEventJoypadButton
		and (
			(first as InputEventJoypadButton).button_index
			== (second as InputEventJoypadButton).button_index
		)
	)


## 旧v5逻辑键保持逻辑含义；混合比较按当前键盘布局把物理位置映射为逻辑键。
static func _logical_code(key: InputEventKey) -> int:
	if key.keycode != 0:
		return key.keycode
	return _physical_to_logical(
		key.physical_keycode, _layout_mapper.is_valid() or DisplayServer.get_name() != "headless"
	)


## Headless没有键盘布局服务；恒等回退只证明默认布局，不代表AZERTY设备实测。
static func _physical_to_logical(code: int, layout_available: bool) -> int:
	# 布局只转换可打印键；导航/小键盘的枚举身份不可按NumLock语义互换。
	# Windows会把物理KP9/KP3转成PageUp/PageDown，默认的独立动作因此误报冲突。
	if code >= KEY_SPECIAL:
		return code
	if not layout_available:
		return code
	if _layout_mapper.is_valid():
		var mapped: int = _layout_mapper.call(code)
		return mapped
	return DisplayServer.keyboard_get_keycode_from_physical(code)


static func _valid_maps(maps: Dictionary) -> bool:
	for action: String in maps:
		if StringName(action) not in actions():
			return false
		var slots: Dictionary = maps[action]
		for device_kind: String in slots:
			var binding: Dictionary = slots[device_kind]
			var event: InputEvent = _decode(binding)
			if event is InputEventKey:
				var key: InputEventKey = event
				if (
					key.keycode == KEY_F11
					or key.physical_keycode == KEY_F11
					or _encode(event, device_kind, StringName(action)).is_empty()
				):
					return false
			for alias: StringName in _device_aliases(StringName(action), device_kind):
				var alias_slots: Dictionary = maps.get(String(alias), {})
				if alias_slots.get(device_kind) != binding:
					return false
			for other: StringName in GameInputActions.KEYS:
				if other in _aliases(StringName(action)):
					continue
				var other_slots: Dictionary = maps.get(String(other), {})
				if other_slots.has(device_kind):
					var other_binding: Dictionary = other_slots[device_kind]
					if _same(_decode(other_binding), event):
						return false
				for existing: InputEvent in _defaults[other]:
					if other_slots.has(device_kind) and _replaceable(other, device_kind, existing):
						continue
					if _same(existing, event):
						return false
	return true


## 只接受引擎Key枚举中的真实身份。未知special不能交get_keycode_string：
## 该API会回退String::chr，非法Unicode还会额外产生引擎错误。
## 出处：https://github.com/godotengine/godot/blob/master/core/os/keyboard.cpp
static func _valid_keycode(code: int) -> bool:
	if code <= 0 or code >= KEY_UNKNOWN or code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
		return false
	if code >= KEY_SPECIAL:
		if code in OTHER_SPECIAL_KEYS:
			return true
		for interval: Vector2i in SPECIAL_KEY_RANGES:
			if code >= interval.x and code <= interval.y:
				return true
		return false
	# Key的可打印身份为Latin-1标签（含Yen/Section）；文本输入unicode另有字段。
	if code < KEY_SPACE or code > KEY_SECTION:
		return false
	return OS.find_keycode_from_string(OS.get_keycode_string(code)) == code
