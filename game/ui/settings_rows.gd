# 设置画面（图 14）纸面行、值区与页签。
# 只管画：行按钮本身仍负责焦点与“按下即下一档”，这里在按钮上叠名称、值区与说明用的元数据。
class_name SettingsRows
extends RefCounted

const SystemPage = preload("res://game/ui/system_page.gd")
const VALUE_FROM: float = 0.49
const VALUE_RIGHT: float = 78.0
## ◁ ▷ 热区占值区宽度的比例。
const ARROW_SHARE: float = 0.34
const ROW_HEIGHT: float = 76.0
const TAB_HEIGHT: float = 76.0
## 进度条：音量 0–100，点哪设到哪（取 10 的倍数）。
## RC-260：刻度条两端写字的宽度（值区比例）。
const SCALE_END: float = 0.1
const TRACK_HEIGHT: float = 14.0


## 1920 像素换算成当前界面像素。
static func px(value: float) -> float:
	return UiScale.px(value / 1.5)


## 把按钮画成设置行：按钮自身的文字（“名称：值”）留作无障碍与测试读取，画面上不显示。
## kind：&"cycle" 写“◁ 值 ▷”，&"volume" 画进度条加数值，&"entry" 右端写“›”。
static func dress(button: Button, name: String, kind: StringName, art: ArtResolver) -> void:
	SystemPage.row(button, art, UiScale.factor / 1.5)
	button.clip_text = true
	button.custom_minimum_size.y = UiScale.target(ROW_HEIGHT / 1.5)
	button.set_meta(&"settings_kind", kind)
	for state: StringName in [
		&"font_color",
		&"font_focus_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_hover_pressed_color",
		&"font_disabled_color"
	]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	var row: Control = Control.new()
	row.name = "SettingsRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(row)
	var title: Label = _text(name, HORIZONTAL_ALIGNMENT_LEFT)
	title.name = "Name"
	title.anchor_right = VALUE_FROM
	title.offset_left = px(60)
	row.add_child(title)
	var value: Control = Control.new()
	value.name = "Value"
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value.anchor_left = VALUE_FROM
	value.anchor_right = 1.0
	value.anchor_bottom = 1.0
	value.offset_right = -px(VALUE_RIGHT)
	row.add_child(value)
	if kind == &"entry":
		var more: Label = _text("›", HORIZONTAL_ALIGNMENT_RIGHT)
		more.name = "More"
		more.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		value.add_child(more)
	elif kind == &"scale":
		# RC-260：两端写字的刻度条（“紧……松”“慢……快”），不显示内部数值。
		for side: int in 2:
			var end: Label = _text("", HORIZONTAL_ALIGNMENT_CENTER)
			end.name = "Low" if side == 0 else "High"
			end.anchor_left = 0.0 if side == 0 else 1.0 - SCALE_END
			end.anchor_right = SCALE_END if side == 0 else 1.0
			end.anchor_bottom = 1.0
			value.add_child(end)
		var bar: Panel = _track(art)
		bar.anchor_left = SCALE_END + 0.02
		bar.anchor_right = 1.0 - SCALE_END - 0.02
		value.add_child(bar)
		value.add_child(_hit(bar))
	elif kind == &"volume":
		var track: Panel = _track(art)
		track.anchor_right = 0.84
		value.add_child(track)
		value.add_child(_hit(track))
		var amount: Label = _text("", HORIZONTAL_ALIGNMENT_RIGHT)
		amount.name = "Amount"
		amount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		value.add_child(amount)
	else:
		var shown: Label = _text("", HORIZONTAL_ALIGNMENT_CENTER)
		shown.name = "Shown"
		shown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		value.add_child(shown)
		for side: int in 2:
			var step: Button = Button.new()
			step.name = "Previous" if side == 0 else "Next"
			step.text = "◀" if side == 0 else "▶"
			step.flat = true
			step.focus_mode = Control.FOCUS_NONE
			# RC-279：热区各占值区三分之一（字形仍贴两端），点偏一点也算箭头，不算整行。
			step.anchor_left = 0.0 if side == 0 else 1.0 - ARROW_SHARE
			step.anchor_right = ARROW_SHARE if side == 0 else 1.0
			step.anchor_bottom = 1.0
			step.custom_minimum_size.x = UiScale.target(32)
			step.alignment = HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
			step.add_theme_font_size_override(
				&"font_size", TextFit.font_size(28, UiScale.factor / 1.5)
			)
			for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
				step.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			step.add_theme_color_override(&"font_color", ParchmentSkin.INK)
			step.add_theme_color_override(&"font_hover_color", ParchmentSkin.LINE)
			step.add_theme_color_override(&"font_pressed_color", ParchmentSkin.MUTED)
			step.add_theme_color_override(&"font_disabled_color", ParchmentSkin.OFF)
			value.add_child(step)
	update_disabled(button)


static func update_disabled(button: Button) -> void:
	var row: Control = button.get_node(^"SettingsRow")
	for label: Label in row.find_children("*", "Label", true, false):
		label.add_theme_color_override(
			&"font_color", ParchmentSkin.OFF if button.disabled else ParchmentSkin.INK
		)
	for step: Button in row.find_children("*", "Button", true, false):
		step.disabled = button.disabled


## 进度条底槽与金色已填段（音量、RC-260 刻度条共用）。
static func _track(art: ArtResolver) -> Panel:
	var track: Panel = Panel.new()
	track.name = "Track"
	track.anchor_top = 0.5
	track.anchor_bottom = 0.5
	track.offset_top = -px(TRACK_HEIGHT) * 0.5
	track.offset_bottom = px(TRACK_HEIGHT) * 0.5
	track.mouse_filter = Control.MOUSE_FILTER_STOP
	track.set_meta(FrameScrollController.OWN_CLICK, true)
	track.add_theme_stylebox_override(&"panel", ParchmentSkin.box(art, "slider.track"))
	var fill: Panel = Panel.new()
	fill.name = "Fill"
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.anchor_bottom = 1.0
	fill.add_theme_stylebox_override(&"panel", ParchmentSkin.box(art, "slider.fill"))
	track.add_child(fill)
	return track


## RC-298：条身只有几像素高，点偏一点就落到整行（按下＝下一档并回绕）。
## 横向与条对齐、纵向占满整行的透明热区，点哪调到哪；排在条后面，先接点击。
static func _hit(track: Control) -> Control:
	var hit: Control = Control.new()
	hit.name = "Hit"
	hit.anchor_left = track.anchor_left
	hit.anchor_right = track.anchor_right
	hit.anchor_bottom = 1.0
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	hit.set_meta(FrameScrollController.OWN_CLICK, true)
	return hit


## RC-260：刻度条两端的字。
static func set_ends(button: Button, low: String, high: String) -> void:
	var value: Control = button.get_node_or_null(^"SettingsRow/Value") as Control
	if value == null:
		return
	var low_end: Label = value.get_node_or_null(^"Low") as Label
	var high_end: Label = value.get_node_or_null(^"High") as Label
	if low_end != null:
		low_end.text = low
	if high_end != null:
		high_end.text = high


## 更新值区：cycle 写值文字，volume 设进度条与数值。
static func show_value(button: Button, shown: String, fraction: float = -1.0) -> void:
	var value: Control = button.get_node_or_null(^"SettingsRow/Value") as Control
	if value == null:
		return
	var text: Label = value.get_node_or_null(^"Shown") as Label
	if text != null:
		text.text = shown
	var amount: Label = value.get_node_or_null(^"Amount") as Label
	if amount != null:
		amount.text = shown
	var fill: Control = value.get_node_or_null(^"Track/Fill") as Control
	if fill != null and fraction >= 0.0:
		fill.anchor_right = clampf(fraction, 0.0, 1.0)


## 页签沿用 A0 黄铜与纸面两态，悬停预示可切换。
static func dress_tab(tab: Button, current: bool, art: ArtResolver) -> void:
	var k: float = UiScale.factor / 1.5
	tab.custom_minimum_size = Vector2(UiScale.target(32), UiScale.target(TAB_HEIGHT / 1.5))
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.focus_mode = Control.FOCUS_NONE
	var chosen: StyleBoxTexture = HdPaper.nine(art, "tab.selected", 0.7, k)
	var idle: StyleBoxTexture = HdPaper.nine(art, "tab.idle", 0.7, k)
	chosen.set_content_margin_all(0)
	idle.set_content_margin_all(0)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		tab.add_theme_stylebox_override(state, chosen if current or state != &"normal" else idle)
		tab.add_theme_color_override(
			StringName("font_" + ("" if state == &"normal" else String(state) + "_") + "color"),
			ParchmentSkin.INK
		)
	tab.add_theme_font_override(&"font", UiSkinHd.font(true))
	tab.add_theme_font_size_override(&"font_size", TextFit.font_size(30, k))


static func _text(text: String, alignment: HorizontalAlignment) -> Label:
	var label: Label = Label.new()
	ParchmentSkin.text(label, ParchmentSkin.INK, TextFit.font_size(32, UiScale.factor / 1.5), true)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.text = text
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.anchor_bottom = 1.0
	return label
