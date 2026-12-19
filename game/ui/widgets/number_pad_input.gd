# APP-8：数字输入的手柄操作（现代补充，原版无手柄）。数值仍由 GameUi 的 SpinBox 持有，
# 这里只按动作调整：左右、滚轮 ±步长，肩键 ±大步进，X/Y 直达下限/上限。
class_name NumberPadInput
extends RefCounted


## 先于 LineEdit 处理返回键，避免首次 Esc 只结束编辑。数字 0 同时映射返回，仍交给输入框。
static func handle_card(ui: GameUi, event: InputEvent) -> bool:
	if not is_instance_valid(ui._number):
		return false
	if (
		event is InputEventKey
		and GameInputActions.pressed(event, &"app_cancel")
		and HdEditableNumber.digit_char(event).is_empty()
	):
		ui.cancel()
		return true
	# 先于原生 SpinBox 消费回车，避免纠偏后再次按带分隔符的原文改值。
	if HdEditableNumber.is_enter(event) and HdEditableNumber.is_editing(ui._number):
		if not event.is_echo():
			ui._accept_edit()
		return true
	return handle(event, ui._number)


## 处理一条手柄或滚轮事件；改了数值返回 true，调用方据此吃掉事件。
static func handle(event: InputEvent, number: SpinBox) -> bool:
	if event is InputEventKey:
		return _keyboard(event as InputEventKey, number)
	var wheel: InputEventMouseButton = event as InputEventMouseButton
	if wheel != null and wheel.pressed and number.editable:
		if wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var sign_step: int = 1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			HdNumberInput.adjust(number, number.value + number.step * sign_step)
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
		HdNumberInput.adjust(number, number.min_value)
		return true
	elif GameInputActions.pressed(event, &"app_stop"):
		HdNumberInput.adjust(number, number.max_value)
		return true
	if delta == 0.0:
		return false
	HdNumberInput.adjust(number, number.value + delta)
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


static func _keyboard(key: InputEventKey, number: SpinBox) -> bool:
	if not key.pressed or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return false
	if not number.editable:
		return HdEditableNumber.digit_char(key) == "0"
	# 主键盘的加号通常上报 Shift + 等号，小键盘则有独立键码。
	if key.keycode == KEY_EQUAL and key.shift_pressed:
		HdNumberInput.adjust(number, number.value + number.step)
		return true
	if HdEditableNumber.handle_digit(key, number):
		return true
	if key.keycode in [KEY_LEFT, KEY_RIGHT] and HdEditableNumber.is_editing(number):
		return false
	match key.keycode:
		KEY_LEFT, KEY_DOWN, KEY_MINUS, KEY_KP_SUBTRACT:
			HdNumberInput.adjust(number, number.value - number.step)
		KEY_RIGHT, KEY_UP, KEY_PLUS, KEY_KP_ADD:
			HdNumberInput.adjust(number, number.value + number.step)
		KEY_PAGEUP:
			HdNumberInput.adjust(number, number.value + big_step(number))
		KEY_PAGEDOWN:
			HdNumberInput.adjust(number, number.value - big_step(number))
		KEY_HOME:
			HdNumberInput.adjust(number, number.min_value)
		KEY_END:
			HdNumberInput.adjust(number, number.max_value)
		_:
			return false
	return true


static func protect_zero(ui: GameUi, event: InputEvent) -> bool:
	if HdEditableNumber.digit_char(event) != "0":
		return false
	if ui._kind == &"number":
		return true
	return (
		is_instance_valid(ui._table_panel)
		and ui._table_panel is InfoWindow
		and ui._table_panel.find_child("HdStepperField", true, false) != null
	)
