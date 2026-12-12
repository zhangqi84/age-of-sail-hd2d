# A4 结-12 跳过确认（用户 11-14 定）：系统确认框款（深底金线），只有问句和按钮。
# 第一次看某个结局只有“跳过这一段／继续观看”，看过一次后加“跳过全部”；默认焦点“继续观看”（主导定，防误跳）。
# 焦点所在的钮画成金色主钮，其余为深底金线次钮（定稿帧）。取消键等于“继续观看”。
# 盖在文字框（层 11）之上，开着时整屏挡住鼠标，下面的画面与文字框都收不到输入。
class_name EndingSkipPrompt
extends CanvasLayer

signal answered(choice: StringName)

const LAYER: int = 12
const SEGMENT: StringName = &"segment"
const ALL: StringName = &"all"
const CONTINUE: StringName = &"continue"
## 1920 设计值：框宽（三钮／两钮）、钮大小、钮距、留白。
## 门槛实拍（11-23）按定稿逐像素量：三钮框宽 896，两钮 636；问句上沿离框顶约 72，钮下沿离框底约 37。
const WIDTH: float = 896.0
const WIDTH_TWO: float = 636.0
const BUTTON: Vector2 = Vector2(240, 62)
const GAP: float = 30.0
const ASK_SIZE: int = 30
const TOP_PAD: float = 20.0
const ASK_GAP: float = 36.0

var buttons: Array[Button] = []
var choices: Array[StringName] = []
var hints: HdKeyHints
var _dim: Control
var _panel: PanelContainer
var _k: float = 1.0


func _init() -> void:
	layer = LAYER
	visible = false
	_dim = Control.new()
	_dim.name = "SkipPromptBlocker"
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	hints = HdKeyHints.new()
	hints.steady = true
	hints.min_width = 0.0
	add_child(hints)


func is_open() -> bool:
	return visible


## 打开：labels 为 TextRef → 文字；allow_all 为是否给“跳过全部”；hint_sets 为提示条内容（HdKeyHints 格式）。
func open(
	art: ArtResolver, labels: Callable, allow_all: bool, hint_sets: Dictionary, device: StringName
) -> void:
	_close_panel()
	var viewport: Vector2 = _dim.get_viewport_rect().size
	_k = minf(viewport.x / 1920.0, viewport.y / 1080.0)
	_panel = PanelContainer.new()
	_panel.name = "EndingSkipPrompt"
	if art != null:
		var style: StyleBox = UiSkinHd.panel(art)
		_panel.add_theme_stylebox_override(&"panel", style)
	_panel.custom_minimum_size.x = (WIDTH if allow_all else WIDTH_TWO) * _k
	add_child(_panel)
	var body: VBoxContainer = VBoxContainer.new()
	# 不用统一间距：上下各多出一截空隔，卡比内容高一大截（实拍下沿空 88，定稿 37）。
	body.add_theme_constant_override(&"separation", 0)
	_panel.add_child(body)
	var top: Control = Control.new()
	top.custom_minimum_size.y = TOP_PAD * _k
	body.add_child(top)
	var ask: Label = HdWidgets.line(
		body, _text(labels, "ending.skip.ask"), ASK_SIZE, UiSkinHd.CREAM, _k, true
	)
	ask.name = "Ask"
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = ASK_GAP * _k
	body.add_child(gap)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", roundi(GAP * _k))
	body.add_child(row)
	buttons.clear()
	choices.clear()
	var entries: Array[StringName] = [SEGMENT]
	if allow_all:
		entries.append(ALL)
	entries.append(CONTINUE)
	for choice: StringName in entries:
		var button: Button = Button.new()
		button.name = "Skip_" + String(choice)
		button.text = _text(labels, "ending.skip." + String(choice))
		button.focus_mode = Control.FOCUS_ALL
		# 门槛实拍（11-23）：原来先设 240×62 再调 touch_minimum，后者把最小尺寸覆盖成 44pt，
		# 钮缩到只包住文字、贴边。改为两者取大：设计尺寸为主，触控下限兜底。
		var touch: float = UiScale.target(44.0)
		button.custom_minimum_size = Vector2(maxf(BUTTON.x * _k, touch), maxf(BUTTON.y * _k, touch))
		button.add_theme_font_override(&"font", UiSkinHd.font(true))
		button.add_theme_font_size_override(&"font_size", TextFit.font_size(28, _k))
		button.pressed.connect(_answer.bind(choice))
		button.focus_entered.connect(_restyle)
		button.mouse_entered.connect(button.grab_focus)
		row.add_child(button)
		buttons.append(button)
		choices.append(choice)
	_panel.reset_size()
	_panel.position = ((viewport - _panel.size) * 0.5).round()
	hints.set_art(art)
	hints.set_device(device)
	hints.show_hints(hint_sets)
	visible = true
	buttons[buttons.size() - 1].grab_focus()
	_restyle()
	_place_hints()


func close() -> void:
	_close_panel()
	hints.clear()
	visible = false


func set_device(device: StringName) -> void:
	hints.set_device(device)
	_place_hints()


## 现在焦点所在的选项；没有焦点返回空。
func focused() -> StringName:
	for index: int in buttons.size():
		if buttons[index].has_focus():
			return choices[index]
	return &""


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if (
		GameInputActions.pressed(event, &"app_cancel")
		or GameInputActions.pressed(event, &"app_menu")
	):
		get_viewport().set_input_as_handled()
		_answer(CONTINUE)


func _answer(choice: StringName) -> void:
	if not visible:
		return
	close()
	answered.emit(choice)


func _restyle() -> void:
	for button: Button in buttons:
		UiSkinHd.style_choice(button, button.has_focus(), _k * 1.5)
		button.add_theme_font_size_override(&"font_size", TextFit.font_size(28, _k))


func _place_hints() -> void:
	if hints.items().is_empty():
		return
	var viewport: Vector2 = _dim.get_viewport_rect().size
	hints.fit(Rect2(Vector2.ZERO, viewport), _k)
	hints.position = Vector2(roundf(viewport.x - hints.size.x - 76.0 * _k), roundf(32.0 * _k))


func _close_panel() -> void:
	if is_instance_valid(_panel):
		remove_child(_panel)
		_panel.queue_free()
	_panel = null
	buttons.clear()
	choices.clear()


func _text(labels: Callable, key: String) -> String:
	var ref: TextRef = TextRef.ui(key)
	if labels.is_valid():
		var value: String = labels.call(ref)
		return value
	return String(ref.id)
