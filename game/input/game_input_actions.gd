# PR-10 / #206：统一输入动作表。只注册输入，不触碰游戏状态或随机。
# 键位依据中文DOS版 MOD13:DOS-CH:RULE:INPUT-KEY/FILTER/PAUSE 与 keyboard-map.json：
# 空格等同Enter确认；F1..F4 等同 / * + =，中文版 - 等同 +；F5..F10 无效（不绑定）。
# 小键盘 8 9 6 3 2 1 4 7 为北起顺时针8向，5 为目的地；侧栏0..3对应城市输入行8..11（/ * + =）。
class_name GameInputActions
extends RefCounted

# 8向动作，序号与 TravelInput.SEA_DIRS 一致（0=北，顺时针）。
const DIRECTIONS: Array[StringName] = [
	&"app_dir_0",
	&"app_dir_1",
	&"app_dir_2",
	&"app_dir_3",
	&"app_dir_4",
	&"app_dir_5",
	&"app_dir_6",
	&"app_dir_7"
]
## 菜单与确认时，这些键（含引擎内建的 ui_*）交给 GameUi，不让焦点导航或别的层吃掉。
const MENU_KEYS: Array[StringName] = [
	&"app_confirm",
	&"app_cancel",
	&"app_up",
	&"app_down",
	&"app_left",
	&"app_right",
	&"app_page_up",
	&"app_page_down"
]
const ENGINE_MENU_KEYS: Array[StringName] = [
	&"ui_accept",
	&"ui_cancel",
	&"ui_up",
	&"ui_down",
	&"ui_left",
	&"ui_right",
	&"ui_page_up",
	&"ui_page_down"
]
const SIDEBAR: Array[StringName] = [
	&"app_sidebar_0", &"app_sidebar_1", &"app_sidebar_2", &"app_sidebar_3"
]
const DIRECTION_KEYS: Array[int] = [KEY_8, KEY_9, KEY_6, KEY_3, KEY_2, KEY_1, KEY_4, KEY_7]
const KEYPAD_KEYS: Array[int] = [
	KEY_KP_8, KEY_KP_9, KEY_KP_6, KEY_KP_3, KEY_KP_2, KEY_KP_1, KEY_KP_4, KEY_KP_7
]
# 键盘绑定同时按 keycode 与 physical_keycode 注册，逻辑键与物理键事件都能命中。
const KEYS: Dictionary = {
	&"app_confirm": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE],
	&"app_cancel": [KEY_ESCAPE, KEY_0],
	&"app_up": [KEY_UP],
	&"app_down": [KEY_DOWN],
	&"app_left": [KEY_LEFT],
	&"app_right": [KEY_RIGHT],
	&"app_page_up": [KEY_PAGEUP],
	&"app_page_down": [KEY_PAGEDOWN],
	&"app_menu": [KEY_TAB],
	&"app_dir_0": [KEY_8, KEY_KP_8, KEY_UP],
	&"app_dir_1": [KEY_9, KEY_KP_9],
	&"app_dir_2": [KEY_6, KEY_KP_6, KEY_RIGHT],
	&"app_dir_3": [KEY_3, KEY_KP_3],
	&"app_dir_4": [KEY_2, KEY_KP_2, KEY_DOWN],
	&"app_dir_5": [KEY_1, KEY_KP_1],
	&"app_dir_6": [KEY_4, KEY_KP_4, KEY_LEFT],
	&"app_dir_7": [KEY_7, KEY_KP_7],
	&"app_destination": [KEY_5, KEY_KP_5],
	# 停船、偏好、全屏是现代补充键位，原版没有对应键。
	&"app_stop": [KEY_S],
	# 城市里按住换走跑（用户 2026-11-24：默认走、按住 Shift 跑），只按住有效，由 TravelInput 查按住状态。
	&"app_run": [KEY_SHIFT],
	# 港内直开海港地图的快捷键（现代补充，原版无对应键）。
	&"app_harbor_map": [KEY_M],
	# DEC-FLEET-MENU-SPLIT：独立“舰队”指令树直达键（现代补充，保留 F1..F4 与 F5..F10 契约）。
	&"app_fleet": [KEY_F],
	&"app_info": [KEY_SLASH, KEY_KP_DIVIDE, KEY_F1],
	&"app_preferences": [KEY_F12],
	&"app_fullscreen": [KEY_F11],
	&"app_sidebar_0": [KEY_SLASH, KEY_KP_DIVIDE, KEY_F1],
	&"app_sidebar_1": [KEY_ASTERISK, KEY_KP_MULTIPLY, KEY_F2],
	&"app_sidebar_2": [KEY_PLUS, KEY_KP_ADD, KEY_F3, KEY_MINUS, KEY_KP_SUBTRACT],
	&"app_sidebar_3": [KEY_EQUAL, KEY_F4],
}
# 需带 Shift 的键：美式键盘上 + 为 Shift+=。
const SHIFT_KEYS: Dictionary = {
	&"app_sidebar_2": [KEY_EQUAL],
}
# RELEASE-X2：全屏另加两组组合键（逻辑键，修饰键须完全一致）。macOS 默认把 F11 用作“显示桌面”，
# 惯用 Ctrl+⌘+F；Windows 惯用 Alt+Enter。pressed() 精确匹配修饰键，不会误触确认键 Enter。
const CHORD_KEYS: Dictionary = {
	&"app_fullscreen":
	[{"key": KEY_F, "ctrl": true, "meta": true}, {"key": KEY_ENTER, "alt": true}],
}
# 只做逻辑键匹配的键：符号键随布局变化，物理位置不可靠。
const LOGICAL_ONLY: Array[int] = [KEY_SLASH, KEY_ASTERISK, KEY_PLUS, KEY_MINUS, KEY_EQUAL]
const BUTTONS: Dictionary = {
	&"app_confirm": JOY_BUTTON_A,
	&"app_cancel": JOY_BUTTON_B,
	&"app_up": JOY_BUTTON_DPAD_UP,
	&"app_down": JOY_BUTTON_DPAD_DOWN,
	&"app_left": JOY_BUTTON_DPAD_LEFT,
	&"app_right": JOY_BUTTON_DPAD_RIGHT,
	&"app_page_up": JOY_BUTTON_LEFT_SHOULDER,
	&"app_page_down": JOY_BUTTON_RIGHT_SHOULDER,
	&"app_menu": JOY_BUTTON_START,
	# APP-1：侧栏人事、指令与翻页共用肩键。翻页只在列表界面生效，侧栏只在城市/海上等待移动时生效，
	# 两处不会同时等待输入；侧栏一、四已由 Back（情报）、Start（菜单）覆盖。
	&"app_sidebar_1": JOY_BUTTON_LEFT_SHOULDER,
	&"app_sidebar_2": JOY_BUTTON_RIGHT_SHOULDER,
	&"app_dir_0": JOY_BUTTON_DPAD_UP,
	&"app_dir_2": JOY_BUTTON_DPAD_RIGHT,
	&"app_dir_4": JOY_BUTTON_DPAD_DOWN,
	&"app_dir_6": JOY_BUTTON_DPAD_LEFT,
	&"app_destination": JOY_BUTTON_X,
	&"app_stop": JOY_BUTTON_Y,
	&"app_info": JOY_BUTTON_BACK,
	&"app_preferences": JOY_BUTTON_LEFT_STICK,
}
const MOUSE: Dictionary = {
	&"app_confirm": MOUSE_BUTTON_LEFT,
	&"app_cancel": MOUSE_BUTTON_RIGHT,
	# 滚轮只供列表翻页；单独成动作，不与键盘/手柄翻页混用（详情区内滚轮仍滚动文字）。
	&"app_scroll_up": MOUSE_BUTTON_WHEEL_UP,
	&"app_scroll_down": MOUSE_BUTTON_WHEEL_DOWN,
}
# 手柄方向连发：首次延迟与间隔（秒）。现代补充，原版无手柄。
const REPEAT_DELAY: float = 0.4
const REPEAT_INTERVAL: float = 0.1


static func register() -> void:
	for action: StringName in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code: int in KEYS[action]:
			var key: InputEventKey = InputEventKey.new()
			key.keycode = code
			InputMap.action_add_event(action, key)
			if code not in LOGICAL_ONLY:
				var physical: InputEventKey = InputEventKey.new()
				physical.physical_keycode = code
				InputMap.action_add_event(action, physical)
		for code: int in SHIFT_KEYS.get(action, []):
			var shifted: InputEventKey = InputEventKey.new()
			shifted.keycode = code
			shifted.shift_pressed = true
			InputMap.action_add_event(action, shifted)
		for chord: Dictionary in CHORD_KEYS.get(action, []):
			var combined: InputEventKey = InputEventKey.new()
			combined.keycode = chord["key"]
			combined.ctrl_pressed = chord.get("ctrl", false)
			combined.alt_pressed = chord.get("alt", false)
			combined.meta_pressed = chord.get("meta", false)
			InputMap.action_add_event(action, combined)
		if BUTTONS.has(action):
			var button: InputEventJoypadButton = InputEventJoypadButton.new()
			button.button_index = BUTTONS[action]
			InputMap.action_add_event(action, button)
	for action: StringName in MOUSE:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mouse: InputEventMouseButton = InputEventMouseButton.new()
		mouse.button_index = MOUSE[action]
		if not InputMap.action_has_event(action, mouse):
			InputMap.action_add_event(action, mouse)

	for action: StringName in [&"app_up", &"app_down", &"app_left", &"app_right"]:
		var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
		motion.axis = JOY_AXIS_LEFT_X if action in [&"app_left", &"app_right"] else JOY_AXIS_LEFT_Y
		motion.axis_value = -1.0 if action in [&"app_left", &"app_up"] else 1.0
		if not InputMap.action_has_event(action, motion):
			InputMap.action_add_event(action, motion)


# 静态查询入口用：动作表尚未注册时先注册。
static func ensure() -> void:
	if not InputMap.has_action(SIDEBAR[SIDEBAR.size() - 1]):
		register()


## 改键允许独立修饰键和弦；各消费点与冲突比较使用相同的精确匹配口径。
static func pressed(event: InputEvent, action: StringName, allow_echo: bool = false) -> bool:
	return event.is_action_pressed(action, allow_echo, true)


static func matches(event: InputEvent, action: StringName) -> bool:
	return event.is_action(action, true)
