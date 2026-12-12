# 验收：无（A2 城市 12 定稿帧“长按连发”；手柄方向键连发见 GamepadRepeat）
# 鼠标按住配给的 −／＋ 连发。每回答一次流程就整窗重建面板，按住状态记在静态变量里，
# 新窗里同名按钮接着连发；节奏同手柄（GameInputActions.REPEAT_DELAY / REPEAT_INTERVAL）。
# 短按仍走按钮原来的 pressed（松开时回答一次）；连发开始后旧窗已换掉，松开不会再多回答一次。
class_name HdHoldRepeat
extends Node

## 正按住的按钮名（重建前后同名）；空表示没在按。
static var _held: StringName = &""
## 下一次连发的时刻（毫秒）。
static var _next_ms: int = 0
var _fire: Callable


## 给按钮挂上连发：按住超过延迟后，指针还在钮上且钮可用时，按间隔调用 fire。
static func watch(button: Button, fire: Callable) -> void:
	var node: HdHoldRepeat = HdHoldRepeat.new()
	node.name = "HoldRepeat"
	node._fire = fire
	button.add_child(node)
	button.button_down.connect(
		func() -> void:
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				HdHoldRepeat.hold(button.name)
	)


## 记下按住的按钮并从现在起算延迟。
static func hold(button_name: StringName) -> void:
	_held = button_name
	_next_ms = Time.get_ticks_msec() + roundi(GameInputActions.REPEAT_DELAY * 1000.0)


## 当前是否在连发某个按钮（测试与提示用）。
static func holding() -> StringName:
	return _held


func _process(_delta: float) -> void:
	var button: Button = get_parent() as Button
	if _held == &"" or button == null or button.name != _held:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_held = &""
		return
	if button.disabled or not button.is_visible_in_tree():
		return
	if not button.get_global_rect().has_point(button.get_global_mouse_position()):
		return
	var now: int = Time.get_ticks_msec()
	if now < _next_ms:
		return
	_next_ms = now + roundi(GameInputActions.REPEAT_INTERVAL * 1000.0)
	_fire.call()
