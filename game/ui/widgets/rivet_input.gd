# 翻页铆扣的现代化操作（RC-387 起，RC-392 推广到所有长列表，主导定）：Home／End 与手柄 LT／RT 跳首末，
# 按住铆扣 0.4 秒后每 0.1 秒连翻一页、松手那一下不再多翻。只管输入的判定与计时，翻页由宿主执行：
# RivetPager（自排内容）与 FrameScrollController（整行列表）共用这一份。
class_name RivetInput
extends RefCounted

## 按住铆扣：先等 HOLD 秒，再每 REPEAT 秒翻一页。
const HOLD: float = 0.4
const REPEAT: float = 0.1
## 扳机过半才算按下。
const TRIGGER: float = 0.5

var _held: float = 0.0
var _repeated: bool = false
var _trigger: int = 0


## 跳首末：Home、LT 为 -1，End、RT 为 1，别的输入为 0。扳机过半按下的那一下才算，按住不重复。
func jump(event: InputEvent) -> int:
	if event is InputEventKey:
		var key: InputEventKey = event
		if not key.pressed or key.echo or key.keycode not in [KEY_HOME, KEY_END]:
			return 0
		return -1 if key.keycode == KEY_HOME else 1
	if event is InputEventJoypadMotion:
		return _trigger_jump(event as InputEventJoypadMotion)
	return 0


func _trigger_jump(motion: InputEventJoypadMotion) -> int:
	if motion.axis not in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		return 0
	var side: int = -1 if motion.axis == JOY_AXIS_TRIGGER_LEFT else 1
	if motion.axis_value < TRIGGER:
		if _trigger == side:
			_trigger = 0
		return 0
	if _trigger == side:
		return 0
	_trigger = side
	return side


## 是不是一次跳首末的按键（不改扳机状态），宿主据此决定要不要先看别的条件。
static func jump_key(event: InputEvent) -> bool:
	if event is InputEventKey:
		return (event as InputEventKey).keycode in [KEY_HOME, KEY_END]
	if event is InputEventJoypadMotion:
		var axis: JoyAxis = (event as InputEventJoypadMotion).axis
		return axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
	return false


## 铆扣 button_down 时调用。
func hold_started() -> void:
	_held = 0.0
	_repeated = false


## 每帧调用：返回这一帧要连翻的方向（-1、1），不翻为 0。
func held_turn(delta: float, back: BaseButton, on: BaseButton) -> int:
	var direction: int = 0
	for hint: BaseButton in [back, on]:
		if is_instance_valid(hint) and hint.is_visible_in_tree() and hint.is_pressed():
			direction = -1 if hint == back else 1
	if direction == 0:
		_held = 0.0
		return 0
	_held += delta
	if _held < HOLD:
		return 0
	_held -= REPEAT
	_repeated = true
	return direction


## 铆扣 pressed（松手）时调用：按住已连翻过就返回假，这一下不再多翻。
func click_turns() -> bool:
	if _repeated:
		_repeated = false
		return false
	return true
