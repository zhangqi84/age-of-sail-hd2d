# #209：移动端系统软键盘覆盖层；只用DisplayServer虚拟键盘接口，不依赖原生插件（P1）。
# 覆盖层只负责收集文字，控制字符过滤与空名判断仍由调用方完成。
class_name MobileTextInput
extends CanvasLayer
signal finished(text: String)

const LAYER: int = 64
# 软键盘遮住屏幕下半部，输入框固定放在安全区上部。
const TOP_MARGIN: float = 16.0
const PANEL_WIDTH: float = 560.0
# 依赖可注入，便于无头测试替换真实键盘调用。
var keyboard_show: Callable = DisplayServer.virtual_keyboard_show
var keyboard_hide: Callable = DisplayServer.virtual_keyboard_hide
var edit: LineEdit
var confirm_button: Button
var cancel_button: Button
var _panel: PanelContainer
var _title: Label
var _max_chars: int = 0
var _done: bool = false


func _init() -> void:
	layer = LAYER


## captions依次为[标题, 确认, 取消]，缺项用通用符号，保证只用触屏也能结束输入（P7）。
func open(initial: String, max_chars: int, captions: PackedStringArray) -> void:
	_max_chars = max_chars
	var blocker: ColorRect = ColorRect.new()
	blocker.color = Color(0, 0, 0, 0.5)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(blocker)
	_panel = PanelContainer.new()
	add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	UiScale.control_constant(column, &"separation", 8)
	_panel.add_child(column)
	_title = Label.new()
	_title.text = _caption(captions, 0, "")
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.visible = not _title.text.is_empty()
	column.add_child(_title)
	edit = LineEdit.new()
	edit.text = _limit(initial)
	edit.max_length = maxi(0, max_chars)
	# 由本层显式调用DisplayServer，避免LineEdit聚焦时再弹一次。
	edit.virtual_keyboard_enabled = false
	edit.caret_column = edit.text.length()
	UiScale.touch_minimum(edit)
	edit.text_submitted.connect(func(_value: String) -> void: confirm())
	edit.gui_input.connect(_edit_input)
	column.add_child(edit)
	var row: HBoxContainer = HBoxContainer.new()
	UiScale.control_constant(row, &"separation", 8)
	column.add_child(row)
	confirm_button = _add_button(row, _caption(captions, 1, "OK"), confirm)
	cancel_button = _add_button(row, _caption(captions, 2, "×"), cancel)
	_layout()
	if is_inside_tree():
		get_viewport().size_changed.connect(_layout)
	NameText.focus(edit)
	_show_keyboard()


func confirm() -> void:
	_finish(_limit(edit.text) if is_instance_valid(edit) else "")


func cancel() -> void:
	_finish("")


func is_open() -> bool:
	return not _done


func _add_button(parent: Control, caption: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiScale.touch_minimum(button)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _caption(captions: PackedStringArray, index: int, fallback: String) -> String:
	return (
		captions[index] if index < captions.size() and not captions[index].is_empty() else fallback
	)


func _limit(value: String) -> String:
	return value.left(_max_chars) if _max_chars > 0 else value


func _edit_input(event: InputEvent) -> void:
	# 玩家收起键盘后再点输入框要能重新弹出。
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if (touch != null and touch.pressed) or (mouse != null and mouse.pressed):
		_show_keyboard()


func _show_keyboard() -> void:
	if _done or not keyboard_show.is_valid():
		return
	var limit: int = _max_chars if _max_chars > 0 else -1
	keyboard_show.call(
		edit.text, Rect2(), DisplayServer.KEYBOARD_TYPE_DEFAULT, limit, edit.text.length(), -1
	)


func _layout() -> void:
	if not is_inside_tree() or not is_instance_valid(_panel):
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var width: float = maxf(44.0, minf(safe.size.x - UiScale.px(32), UiScale.px(PANEL_WIDTH)))
	_panel.size = Vector2(width, 0)
	_panel.position = safe.position + Vector2((safe.size.x - width) * 0.5, UiScale.px(TOP_MARGIN))


func _finish(text: String) -> void:
	if _done:
		return
	_done = true
	if keyboard_hide.is_valid():
		keyboard_hide.call()
	finished.emit(text)
	queue_free()
