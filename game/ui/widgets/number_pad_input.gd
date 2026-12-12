# APP-8：数字输入的手柄操作（现代补充，原版无手柄）。数值仍由 GameUi 的 SpinBox 持有，
# 这里只按动作调整：左右、滚轮 ±步长，肩键 ±大步进，X/Y 直达下限/上限。
class_name NumberPadInput
extends RefCounted


## 处理一条手柄或滚轮事件；改了数值返回 true，调用方据此吃掉事件。
static func handle(event: InputEvent, number: SpinBox) -> bool:
	var wheel: InputEventMouseButton = event as InputEventMouseButton
	if wheel != null and wheel.pressed and number.editable:
		if wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			number.value += number.step * (1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			return true
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return false
	var delta: float = 0.0
	if GameInputActions.pressed(event, &"app_left"):
		delta = -number.step
	elif GameInputActions.pressed(event, &"app_right"):
		delta = number.step
	elif GameInputActions.pressed(event, &"app_page_up", true):
		delta = -big_step(number)
	elif GameInputActions.pressed(event, &"app_page_down", true):
		delta = big_step(number)
	elif GameInputActions.pressed(event, &"app_destination"):
		number.value = number.min_value
		return true
	elif GameInputActions.pressed(event, &"app_stop"):
		number.value = number.max_value
		return true
	if delta == 0.0:
		return false
	number.value += delta
	return true


## 大步进：不超过可调范围十分之一的最大 10 的幂，至少 10。
## 例如上限 50000 时为 1000，每按一次肩键约走全程的 2%，再配合 X/Y 直达两端。
static func big_step(number: SpinBox) -> int:
	if not is_instance_valid(number):
		return 10
	var span: int = int(number.max_value - number.min_value) / 10
	var step: int = 10
	while step * 10 <= span:
		step *= 10
	return step
