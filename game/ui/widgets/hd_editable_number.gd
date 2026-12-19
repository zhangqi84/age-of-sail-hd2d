# 数量编辑保留原始输入，预览只使用范围内的整数。失焦时引擎可能先改写显示文本。
class_name HdEditableNumber
extends RefCounted


static func attach(box: SpinBox, slider: HSlider, apply_cb: Callable) -> void:
	var edit: LineEdit = box.get_line_edit()
	box.set_meta(&"normal_ink", edit.get_theme_color(&"font_color"))
	if is_instance_valid(slider):
		slider.value_changed.connect(func(_value: float) -> void: reset(box))
	edit.text_changed.connect(
		func(raw: String) -> void:
			if is_instance_valid(box):
				box.set_meta(&"dirty_text", raw)
			clear_blocked(box)
			apply_text(box, slider, raw, apply_cb)
	)
	# 原生 SpinBox 收到提交信号后会自行解析逗号前的数字。只让它看到已预览的整数；
	# dirty_text 留到提交时判定是否需要首次纠偏，不依赖入树前后的信号连接顺序。
	edit.gui_input.connect(
		func(event: InputEvent) -> void:
			if is_enter(event) and box.has_meta(&"dirty_text"):
				edit.text = str(roundi(box.value))
	)
	edit.text_submitted.connect(
		func(_raw: String) -> void:
			if commit_edit(box, slider, apply_cb):
				box.set_meta(&"blur_corrected_frame", Engine.get_process_frames())
	)
	var on_end_edit: Callable = func() -> void:
		if is_instance_valid(box) and box.editable:
			if commit_edit(box, slider, apply_cb):
				box.set_meta(&"blur_corrected_frame", Engine.get_process_frames())
	edit.focus_exited.connect(on_end_edit)
	edit.editing_toggled.connect(
		func(toggled_on: bool) -> void:
			if not toggled_on:
				on_end_edit.call()
	)


static func reset(box: SpinBox) -> void:
	if box.has_meta(&"dirty_text"):
		box.remove_meta(&"dirty_text")
	_warn(box, false)
	clear_blocked(box)


## 滑条、步进和装满接管输入。即使新值与钳制预览相同，也要替换框中尚未提交的原文。
## 键入预览直接走 preview，保留越界提示和首次确认纠偏。
static func adjust(box: SpinBox, next: int, preview: Callable) -> void:
	var target: int = clampi(next, roundi(box.min_value), roundi(box.max_value))
	var dirty: bool = box.has_meta(&"dirty_text")
	reset(box)
	if box.has_meta(&"blur_corrected_frame"):
		box.remove_meta(&"blur_corrected_frame")
	if dirty:
		var edit: LineEdit = box.get_line_edit()
		edit.text = str(target)
		edit.caret_column = edit.text.length()
	preview.call(target)


static func _warn(box: SpinBox, exceeded: bool, invalid: bool = false) -> void:
	# 补给面板只对数值越界显示天数上限，格式错误单独标记。
	box.set_meta(&"invalid_text", invalid)
	box.set_meta(&"outside", exceeded)
	var ink: Color = box.get_meta(&"normal_ink", ParchmentSkin.INK)
	box.get_line_edit().add_theme_color_override(
		&"font_color", Color("892f13") if exceeded or invalid else ink
	)


static func field(low: int, high: int, value: int, size: int, preview: Callable) -> SpinBox:
	var box: SpinBox = SpinBox.new()
	HdNumberInput._hide_spin_buttons(box)
	box.min_value = low
	box.max_value = high
	box.value = value
	box.editable = high > low
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var edit: LineEdit = box.get_line_edit()
	edit.add_theme_font_override(&"font", UiSkinHd.font(true))
	edit.add_theme_font_size_override(&"font_size", size)
	edit.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	edit.add_theme_constant_override(&"minimum_character_width", 1)
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		edit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	attach(box, null, preview)
	box.value_changed.connect(func(v: float) -> void: preview.call(roundi(v)))
	return box


## 绑定成交/议价按钮：若玩家输入空值或越界值后直接点按钮，无论失焦与按下先后顺序，首击均仅展示校正值，二次确认才提交。
static func bind_submit(
	box: SpinBox, slider: HSlider, apply_cb: Callable, buttons: Array[Button]
) -> void:
	if not is_instance_valid(box):
		return
	for button: Button in buttons:
		if not is_instance_valid(button):
			continue
		button.button_down.connect(
			func() -> void:
				if not is_instance_valid(box):
					return
				var same_frame: bool = (
					box.get_meta(&"blur_corrected_frame", -1) == Engine.get_process_frames()
				)
				if same_frame or commit_edit(box, slider, apply_cb):
					box.set_meta(&"blur_submit_block", true)
		)
		# 多个输入框可共用同一确认钮，各自延迟清理。面板可能已销毁，回调只持有实例 ID。
		var box_id: int = box.get_instance_id()
		button.button_up.connect(
			func() -> void: clear_blocked(instance_from_id(box_id) as SpinBox), CONNECT_DEFERRED
		)


static func clear_blocked(box: SpinBox) -> void:
	if is_instance_valid(box):
		box.set_meta(&"blur_submit_block", false)


static func consume_or_commit(box: SpinBox, slider: HSlider, apply_cb: Callable) -> bool:
	if not is_instance_valid(box):
		return false
	if box.get_meta(&"blur_submit_block", false) == true:
		box.set_meta(&"blur_submit_block", false)
		return true
	return commit_edit(box, slider, apply_cb)


static func handle_digit(event: InputEvent, box: SpinBox) -> bool:
	if not is_instance_valid(box) or is_editing(box):
		return false
	var digit: String = digit_char(event)
	var key: InputEventKey = event as InputEventKey
	if (
		key != null
		and key.pressed
		and box.min_value < 0
		and key.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]
	):
		digit = "-"
	if digit.is_empty():
		return false
	if not box.editable:
		return digit == "0"
	var edit: LineEdit = box.get_line_edit()
	NameText.focus(edit, false)
	edit.text = digit
	edit.caret_column = digit.length()
	edit.text_changed.emit(digit)
	return true


static func digit_char(event: InputEvent) -> String:
	if not event is InputEventKey:
		return ""
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return ""
	for code: Key in [key.keycode, key.physical_keycode]:
		if code >= KEY_0 and code <= KEY_9:
			return str(code - KEY_0)
		if code >= KEY_KP_0 and code <= KEY_KP_9:
			return str(code - KEY_KP_0)
	return ""


static func parse_text(raw: String) -> Dictionary:
	var text: String = raw.strip_edges().replace(",", "")
	if text.is_empty() or not text.is_valid_int():
		return {"valid": false, "value": 0}
	return {"valid": true, "value": int(text)}


static func is_enter(event: InputEvent) -> bool:
	var key: InputEventKey = event as InputEventKey
	return (
		key != null
		and key.pressed
		and key.keycode in [KEY_ENTER, KEY_KP_ENTER]
		and not (key.ctrl_pressed or key.alt_pressed or key.meta_pressed)
	)


static func is_editing(box: SpinBox) -> bool:
	return is_instance_valid(box) and box.editable and box.get_line_edit().has_focus()


static func release_focus(box: SpinBox) -> void:
	if is_instance_valid(box) and box.get_line_edit().has_focus():
		box.get_line_edit().release_focus()


static func apply_text(box: SpinBox, slider: HSlider, raw: String, apply_cb: Callable) -> void:
	if not is_instance_valid(box) or not box.editable:
		return
	var text: String = raw.trim_suffix(box.suffix)
	var parsed: Dictionary = parse_text(text)
	# 清空或输入非法文本时，保留上一次有效报价和可用的确认钮。
	if not parsed["valid"]:
		_warn(box, false, not text.strip_edges().is_empty())
		apply_cb.call(roundi(box.value))
		return
	var typed: int = parsed["value"]
	var value: int = clampi(typed, roundi(box.min_value), roundi(box.max_value))
	_warn(box, typed != value)
	var edit: LineEdit = box.get_line_edit()
	var caret: int = edit.caret_column
	box.set_value_no_signal(value)
	# SpinBox 在下一轮消息队列还会重写文本。只恢复这一次尚未提交的输入。
	_restore_input.call_deferred(box.get_instance_id(), raw, caret)
	if is_instance_valid(slider):
		slider.set_value_no_signal(value)
	apply_cb.call(value)


static func _restore_input(box_id: int, raw: String, caret: int) -> void:
	var box: SpinBox = instance_from_id(box_id) as SpinBox
	if not is_editing(box) or not box.has_meta(&"dirty_text") or box.get_meta(&"dirty_text") != raw:
		return
	var edit: LineEdit = box.get_line_edit()
	if edit.text != raw:
		edit.text = raw
		edit.caret_column = caret


static func commit_edit(box: SpinBox, slider: HSlider, apply_cb: Callable) -> bool:
	if not is_instance_valid(box) or not box.editable or not box.has_meta(&"dirty_text"):
		return false
	var edit: LineEdit = box.get_line_edit()
	var minimum: int = roundi(box.min_value)
	var maximum: int = roundi(box.max_value)
	var current: int = roundi(box.value)
	var raw: String = str(box.get_meta(&"dirty_text"))
	reset(box)
	var parsed: Dictionary = parse_text(raw.trim_suffix(box.suffix))
	var corrected: bool = false
	var target: int = current
	if not parsed["valid"]:
		corrected = true
		target = clampi(current, minimum, maximum)
	else:
		var raw_value: int = parsed["value"]
		target = clampi(raw_value, minimum, maximum)
		corrected = target != raw_value
	edit.text = str(target)
	box.apply()
	box.set_value_no_signal(target)
	if is_instance_valid(slider):
		slider.set_value_no_signal(target)
	apply_cb.call(target)
	if corrected:
		release_focus(box)
		return true
	return false
