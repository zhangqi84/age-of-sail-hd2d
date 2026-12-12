# #207 ACC-M13-INPUT-C04：手柄方向按住连发。
# 手柄十字键与摇杆按住时引擎不产生重复事件（键盘有系统连发）；这里在按住超过
# GameInputActions.REPEAT_DELAY 后，按 REPEAT_INTERVAL 把同一事件的副本重新送入视口，
# 菜单、列表、偏好面板的焦点导航因此与按住键盘方向键一致。只在 gate 返回 true 时连发
# （界面焦点导航）；城市/海上的连续移动由 TravelInput 自己的按住状态负责，不在此重复。
class_name GamepadRepeat
extends Node

## func() -> bool：当前是否允许连发。未设置时不连发。
var gate: Callable
var _held: InputEvent
var _key: String = ""
var _elapsed: float = 0.0
var _next: float = 0.0
var _injecting: bool = false


func _ready() -> void:
	GameInputActions.ensure()


func _input(event: InputEvent) -> void:
	if _injecting:
		return
	if event is InputEventJoypadButton:
		var button: InputEventJoypadButton = event
		if not _is_direction(event):
			return
		var key: String = "pad:%d:%d" % [button.device, button.button_index]
		if button.pressed:
			_hold(event, key)
		elif key == _key:
			release()
	elif event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		if motion.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return
		var key: String = "axis:%d:%d" % [motion.device, motion.axis]
		if absf(motion.axis_value) >= TravelInput.DEAD_ZONE and _is_direction(event):
			if key != _key or signf(motion.axis_value) != signf(_axis_value()):
				_hold(event, key)
			elif gate.is_valid() and gate.call():
				# 摇杆推住时会持续上报细微变化，引擎把每条超过死区的事件都当“按下”，焦点会乱跳。
				# 界面导航时只认越过死区的那一次，之后同轴同向的抖动吞掉，连发由计时负责。
				get_viewport().set_input_as_handled()
		elif key == _key:
			release()


func _process(delta: float) -> void:
	if _held == null:
		return
	if not gate.is_valid() or not gate.call():
		# 离开可连发界面时重新计首次延迟，避免切回菜单后立刻跳行。
		_elapsed = 0.0
		_next = GameInputActions.REPEAT_DELAY
		return
	_elapsed += delta
	while _elapsed >= _next:
		_next += GameInputActions.REPEAT_INTERVAL
		repeat_once()


## 送入一次按住事件的副本；测试也用它代替真实计时。
func repeat_once() -> void:
	if _held == null or not is_inside_tree():
		return
	_injecting = true
	get_viewport().push_input(_held.duplicate() as InputEvent)
	_injecting = false


func release() -> void:
	_held = null
	_key = ""


func is_holding() -> bool:
	return _held != null


func _hold(event: InputEvent, key: String) -> void:
	_held = event.duplicate() as InputEvent
	_key = key
	_elapsed = 0.0
	_next = GameInputActions.REPEAT_DELAY


func _axis_value() -> float:
	var motion: InputEventJoypadMotion = _held as InputEventJoypadMotion
	return 0.0 if motion == null else motion.axis_value


## 按下与松开都要识别（松开用于停止连发）。
static func _is_direction(event: InputEvent) -> bool:
	for action: StringName in [&"app_up", &"app_down", &"app_left", &"app_right"]:
		if GameInputActions.matches(event, action):
			return true
	return false
