# 单货柜台数量与讲价出价输入框（UX-016）：复用与码头一键补给同款的可见可编辑 SpinBox，
# 支持点击与裸按数字键 0–9 直接输入，拦截裸按 0 避免穿透为 app_cancel 关闭整页。
class_name TradeDeskNumber
extends RefCounted


static func build(
	board: Control,
	art: ArtResolver,
	k: float,
	low: int,
	high: int,
	value: int,
	on_changed: Callable,
	apply_cb: Callable
) -> Array[Range]:
	var upper: int = maxi(low, high)
	var box: SpinBox = SpinBox.new()
	box.name = "TradeNumber"
	HdNumberInput._hide_spin_buttons(box)
	box.min_value = low
	box.max_value = upper
	box.step = 1
	box.value = clampi(value, low, upper)
	box.editable = upper > low
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var edit: LineEdit = box.get_line_edit()
	edit.add_theme_constant_override(&"minimum_character_width", 1)
	edit.add_theme_font_override(&"font", UiSkinHd.font(true))
	edit.add_theme_font_size_override(&"font_size", TextFit.font_size(40, k))
	edit.add_theme_color_override(&"font_color", ParchmentSkin.INK)
	edit.add_theme_color_override(&"font_uneditable_color", ParchmentSkin.MUTED)
	var field_box: StyleBox = ParchmentSkin.box(art, "field").duplicate() as StyleBox
	field_box.content_margin_left = 8.0 * k
	field_box.content_margin_right = 8.0 * k
	field_box.content_margin_top = 4.0 * k
	field_box.content_margin_bottom = 4.0 * k
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		edit.add_theme_stylebox_override(state, field_box)
	# 按控件真实最小宽动态排开减号、输入框、加号与滑条，保证任意分辨率与倍率下热区严格互斥。
	var box_w: float = maxf(160.0 * k, box.get_combined_minimum_size().x)
	var box_x: float = 710.0 * k
	var plus_x: float = maxf(884.0 * k, box_x + box_w + 10.0 * k)
	var slider_x: float = maxf(984.0 * k, plus_x + 78.0 * k + 18.0 * k)
	box.position = Vector2(box_x, 565.0 * k)
	box.size = Vector2(box_w, 78.0 * k)
	board.add_child(box)
	var slider: HSlider = HdNumberInput.slider(box, art, k)
	slider.name = "TradeSlider"
	slider.custom_minimum_size = Vector2.ZERO
	slider.size_flags_horizontal = Control.SIZE_FILL
	slider.position = Vector2(slider_x, 576.0 * k)
	slider.size = Vector2(maxf(120.0 * k, 1242.0 * k - slider_x), 46.0 * k)
	board.add_child(slider)
	box.value_changed.connect(on_changed)
	HdEditableNumber.attach(box, slider, apply_cb)
	var minus: BaseButton = HdNumberInput.step_button(art, "minus", box, -1, k)
	var plus: BaseButton = HdNumberInput.step_button(art, "plus", box, 1, k)
	minus.custom_minimum_size = Vector2.ZERO
	plus.custom_minimum_size = Vector2.ZERO
	minus.position = Vector2(622.0 * k, 571.0 * k)
	minus.size = Vector2(78.0 * k, 66.0 * k)
	plus.position = Vector2(plus_x, 571.0 * k)
	plus.size = Vector2(78.0 * k, 66.0 * k)
	for step: BaseButton in [minus, plus]:
		board.add_child(step)
		step.button_down.connect(
			func() -> void:
				HdEditableNumber.clear_blocked(box)
				HdEditableNumber.commit_edit(box, slider, apply_cb)
		)
		var glyph: Control = step.get_child(0) as Control
		glyph.offset_left = 22 * k
		glyph.offset_right = -22 * k
		glyph.offset_top = 16 * k
		glyph.offset_bottom = -16 * k
	return [box, slider]
