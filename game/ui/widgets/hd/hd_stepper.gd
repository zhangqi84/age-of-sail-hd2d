# A0 数量调节（用户 2026-11-10 选 A）：木色小方钮“−”“＋”夹一个浅色数量框，下接滑条和两端的上下限说明。
# 样板是购买数量框 A（HdNumberInput）与战利品清单中段；只管显示与取值，不提交。
class_name HdStepper
extends VBoxContainer

signal changed(value: int)

const STEP: Vector2 = Vector2(56, 56)
const FIELD: Vector2 = Vector2(96, 56)
const SLIDER: Vector2 = Vector2(260, 40)

var value: int = 0
var minimum: int = 0
var maximum: int = 0
var minus: Button
var plus: Button
var slider: HSlider
## 数量的写法（例如带“%”）；不设时写整数。
var format: Callable
var box: SpinBox
var _amount: LineEdit
var _k: float = 1.0


## inline 为真时排成一行（“−”数量“＋”后接滑条），给行高有限的面板用。
static func make(
	art: ArtResolver, k: float, low: int, high: int, start: int, inline: bool = false
) -> HdStepper:
	var stepper: HdStepper = HdStepper.new()
	stepper._k = k
	stepper.minimum = low
	stepper.maximum = maxi(low, high)
	stepper.alignment = BoxContainer.ALIGNMENT_CENTER
	stepper.add_theme_constant_override(&"separation", roundi(12 * k))
	var steps: HBoxContainer = HBoxContainer.new()
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	steps.add_theme_constant_override(&"separation", roundi(8 * k))
	stepper.add_child(steps)
	stepper.minus = HdWidgets.button(steps, art, "−", &"round", k, STEP)
	var field: PanelContainer = PanelContainer.new()
	field.name = "HdStepperField"
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_theme_stylebox_override(&"panel", ParchmentSkin.box(art, "field"))
	field.custom_minimum_size = FIELD * k
	steps.add_child(field)
	stepper.box = HdEditableNumber.field(
		low, stepper.maximum, start, TextFit.font_size(30, k), stepper._preview
	)
	field.add_child(stepper.box)
	stepper._amount = stepper.box.get_line_edit()
	stepper.plus = HdWidgets.button(steps, art, "+", &"round", k, STEP)
	stepper.slider = HSlider.new()
	stepper.slider.focus_mode = Control.FOCUS_NONE
	stepper.slider.step = 1
	stepper.slider.min_value = low
	stepper.slider.max_value = maxi(high, low + 1)
	stepper.slider.custom_minimum_size = SLIDER * k
	var track: StyleBoxTexture = ParchmentSkin.box(art, "slider.track")
	var fill: StyleBoxTexture = ParchmentSkin.box(art, "slider.fill")
	for style: StyleBoxTexture in [track, fill]:
		style.content_margin_top = 8 * k
		style.content_margin_bottom = 8 * k
	stepper.slider.add_theme_stylebox_override(&"slider", track)
	stepper.slider.add_theme_stylebox_override(&"grabber_area", fill)
	stepper.slider.add_theme_stylebox_override(&"grabber_area_highlight", fill)
	stepper.slider.add_theme_icon_override(
		&"grabber", ParchmentSkin.icon(art, "slider.knob", 36 * k)
	)
	stepper.slider.add_theme_icon_override(
		&"grabber_highlight", ParchmentSkin.icon(art, "slider.knob.hover", 36 * k)
	)
	if inline:
		stepper.slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		steps.add_child(stepper.slider)
	else:
		stepper.add_child(stepper.slider)
	stepper.minus.pressed.connect(func() -> void: stepper.set_value(stepper.value - 1))
	stepper.plus.pressed.connect(func() -> void: stepper.set_value(stepper.value + 1))
	stepper.slider.value_changed.connect(func(raw: float) -> void: stepper.set_value(roundi(raw)))
	stepper.set_value(start)
	return stepper


## 夹在上下限之间；到头时对应的钮变灰（木纹压暗，不是黑块）。
func set_value(next: int) -> void:
	HdEditableNumber.adjust(box, next, _preview)


func _preview(next: int) -> void:
	var clamped: int = clampi(next, minimum, maximum)
	var moved: bool = clamped != value
	value = clamped
	box.set_value_no_signal(value)
	minus.disabled = value <= minimum
	plus.disabled = value >= maximum
	if not is_equal_approx(slider.value, value):
		slider.set_value_no_signal(value)
	if moved:
		changed.emit(value)


## 数量的字色（默认深墨；放在深底面板上时改浅色）。
func set_ink(color: Color) -> void:
	box.set_meta(&"normal_ink", color)
	_amount.add_theme_color_override(&"font_color", color)


## 百分比等单位由 SpinBox 在非编辑态显示，编辑态只保留数字。
func set_format(writer: Callable) -> void:
	format = writer
	var sample: String = format.call(value)
	box.suffix = sample.trim_prefix(str(value)).strip_edges()


func guard_submit(button: Button) -> void:
	HdEditableNumber.bind_submit(box, slider, _preview, [button])


func corrected() -> bool:
	return HdEditableNumber.consume_or_commit(box, slider, _preview)
