# 验收：无（A2 海上定稿帧 19：无人陆地补水并成一张表；只换表现，补多少仍按规则层的空位上限）
# 补水表：每船一行——船名、现有淡水、空位、“−数量＋”；底下“装满”“确定”“返回”。
# 只管显示与取值：定好的数量由 SeaLandingView 逐船交回规则层（选船时把数量放在 Choice.text 里）。
# 键盘、手柄：↑↓ 选船，←→ 加减，确认键＝确定，取消键＝返回；↓ 过最后一船落到底下三钮，←→ 换钮。
class_name SeaWaterTable
extends PanelContainer

signal confirmed
signal cancelled

## 1920 设计值（定稿帧 19；主导 11-21：整表宽不超过 660、两行时高不超过 320）。
const WIDTH: float = 640.0
const PAD: Vector2 = Vector2(22, 16)
const ROW_HEIGHT: float = 60.0
const COLUMN: float = 90.0
const HEAD_SIZE: int = 22
const CELL_SIZE: int = 24
const BUTTON: Vector2 = Vector2(118, 44)
const BUTTON_SIZE: int = 24
## 标题卷轴骑在面板上沿（同登陆菜单的“泉水”卷轴）。
const TITLE_HEIGHT: float = 56.0
const TITLE_SIZE: int = 28
## 表头深色底带（定稿：四边深褐细框、底色比纸面深一档；实拍对照后加深）。
const BAND: Color = Color8(182, 148, 92)
const BAND_EDGE: Color = Color8(90, 62, 40)
const BAND_HEIGHT: float = 42.0
## 紧凑“−数量＋”：方钮边长、数量框。
const STEP: float = 36.0
const FIELD: Vector2 = Vector2(64, 40)
const AMOUNT_SIZE: int = 24
## 选中行：金色选中条加条内左侧小三角（同登陆竖排菜单）。
const CARET_SIZE: Vector2 = Vector2(16, 22)
const CARET_INSET: float = 10.0
const CARET_FILL: Color = Color("ffdf5d")
const CARET_EDGE: Color = Color("6e3f12")
## 禁用的“确认”：木钮整体降到这个不透明度，字同样变淡，一眼看出是灰的而不是糊掉。
const OFF_ALPHA: float = 0.45

## 每行 {"uid", "space", "stepper": HdStepper, "box": PanelContainer}。
var rows: Array[Dictionary] = []
var fill_button: Button
var confirm_button: Button
var back_button: Button
## 骑在上沿的标题卷轴（top_level，跟着面板摆）。
var title: Label
## 当前行；等于 rows.size() 时焦点在底下三钮上。
var at: int = 0
var _foot: int = 1
var _column: VBoxContainer
var _art: ArtResolver
var _k: float = 1.0


## entries：每船 {"uid", "name", "water", "space"}；texts：title、ship、have、space、fill、confirm、back。
func build(art: ArtResolver, k: float, entries: Array[Dictionary], texts: Dictionary) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	rows.clear()
	_art = art
	_k = k
	mouse_filter = Control.MOUSE_FILTER_STOP
	var paper: StyleBoxTexture = HdPaper.panel(art, k, PAD)
	# 顶上骑着卷轴标题：内容让到卷轴下面。
	paper.content_margin_top = (TITLE_HEIGHT * 0.5 + 8) * k
	add_theme_stylebox_override(&"panel", paper)
	custom_minimum_size.x = WIDTH * k
	_column = VBoxContainer.new()
	_column.add_theme_constant_override(&"separation", roundi(4 * k))
	add_child(_column)
	title = Label.new()
	title.name = "Title"
	title.top_level = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.text = str(texts.get("title", ""))
	ParchmentSkin.text(title, ParchmentSkin.INK, TextFit.font_size(TITLE_SIZE, k), true)
	if HdWidgets.has_cut(art, "panel.title_scroll"):
		title.add_theme_stylebox_override(&"normal", HdPaper.scroll(art, k))
	add_child(title)
	if not item_rect_changed.is_connected(_place_title):
		item_rect_changed.connect(_place_title)
	var band: PanelContainer = PanelContainer.new()
	band.name = "Head"
	band.add_theme_stylebox_override(&"panel", _band_style(k))
	band.custom_minimum_size.y = BAND_HEIGHT * k
	var head: HBoxContainer = _line(k)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	_cell(head, str(texts.get("ship", "")), HEAD_SIZE, ParchmentSkin.INK, k, true)
	_cell(head, str(texts.get("have", "")), HEAD_SIZE, ParchmentSkin.INK, k, false)
	_cell(head, str(texts.get("space", "")), HEAD_SIZE, ParchmentSkin.INK, k, false)
	var spacer: Control = Control.new()
	spacer.custom_minimum_size.x = _stepper_width(k)
	head.add_child(spacer)
	band.add_child(head)
	_column.add_child(band)
	for index: int in entries.size():
		_add_row(art, k, entries[index], index)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override(&"separation", roundi(12 * k))
	_column.add_child(foot)
	fill_button = HdWidgets.button(foot, art, str(texts.get("fill", "")), &"secondary", k, BUTTON)
	confirm_button = HdWidgets.button(
		foot, art, str(texts.get("confirm", "")), &"primary", k, BUTTON
	)
	back_button = HdWidgets.button(foot, art, str(texts.get("back", "")), &"secondary", k, BUTTON)
	for button: Button in [fill_button, confirm_button, back_button]:
		button.focus_mode = Control.FOCUS_NONE
	fill_button.pressed.connect(fill)
	for row: Dictionary in rows:
		var stepper: HdStepper = row["stepper"]
		stepper.guard_submit(confirm_button)
	confirm_button.pressed.connect(_confirm_amounts)
	back_button.pressed.connect(func() -> void: cancelled.emit())
	at = 0
	_foot = 1
	_mark()
	_place_title.call_deferred()


## 标题卷轴骑在面板上沿、水平居中。
func _place_title() -> void:
	if not is_instance_valid(title):
		return
	title.reset_size()
	var width: float = title.get_combined_minimum_size().x
	title.size = Vector2(width, TITLE_HEIGHT * _k)
	title.global_position = (
		global_position + Vector2((size.x - width) * 0.5, -TITLE_HEIGHT * _k * 0.5)
	)


## 各船定好的数量：[[uid, 数量], …]，只列大于 0 的。
func amounts() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for row: Dictionary in rows:
		var stepper: HdStepper = row["stepper"]
		if stepper.value > 0:
			var uid: int = row["uid"]
			result.append(Vector2i(uid, stepper.value))
	return result


## “装满”：每船补到空位上限。
func fill() -> void:
	for row: Dictionary in rows:
		var stepper: HdStepper = row["stepper"]
		stepper.set_value(stepper.maximum)


func handle_input(event: InputEvent) -> bool:
	if at < rows.size():
		var stepper: HdStepper = rows[at]["stepper"]
		if HdEditableNumber.handle_digit(event, stepper.box):
			return true
	if HdEditableNumber.digit_char(event) == "0":
		return true
	return _navigation_input(event)


func _navigation_input(event: InputEvent) -> bool:
	if GameInputActions.pressed(event, &"app_up", true):
		at = posmod(at - 1, rows.size() + 1)
	elif GameInputActions.pressed(event, &"app_down", true):
		at = posmod(at + 1, rows.size() + 1)
	elif GameInputActions.pressed(event, &"app_left", true):
		_side(-1)
	elif GameInputActions.pressed(event, &"app_right", true):
		_side(1)
	elif GameInputActions.pressed(event, &"app_cancel"):
		if not event is InputEventMouseButton:
			cancelled.emit()
		return not event is InputEventMouseButton
	elif GameInputActions.pressed(event, &"app_confirm"):
		if event is InputEventMouseButton:
			return false
		var foot: Array[Button] = [fill_button, confirm_button, back_button]
		var chosen: Button = confirm_button if at < rows.size() else foot[_foot]
		# 一桶都没定时“确认”是灰的：确认键不作答，留在表里。
		if not chosen.disabled:
			chosen.pressed.emit()
		return true
	else:
		return false
	_mark()
	return true


func _side(delta: int) -> void:
	if at >= rows.size():
		_foot = clampi(_foot + delta, 0, 2)
		return
	var stepper: HdStepper = rows[at]["stepper"]
	stepper.set_value(stepper.value + delta)


func _add_row(art: ArtResolver, k: float, entry: Dictionary, index: int) -> void:
	var box: PanelContainer = PanelContainer.new()
	box.name = "Row%d" % index
	box.custom_minimum_size.y = ROW_HEIGHT * k
	var line: HBoxContainer = _line(k)
	box.add_child(line)
	var space: int = entry.get("space", 0)
	_cell(line, str(entry.get("name", "")), CELL_SIZE, ParchmentSkin.INK, k, true)
	_cell(line, str(entry.get("water", 0)), CELL_SIZE, ParchmentSkin.INK, k, false)
	_cell(line, str(space), CELL_SIZE, ParchmentSkin.INK, k, false)
	var stepper: HdStepper = HdStepper.make(art, k, 0, space, 0)
	stepper.name = "Amount"
	stepper.box.get_line_edit().focus_entered.connect(_pick.bind(index))
	stepper.slider.hide()
	# 加减钮用深色小方钮（与港内配给面板同一套切图），不用圆钮；收成定稿那样紧凑的一组。
	HdRationRow.square_steps(stepper, art, k)
	_compact(stepper, k)
	stepper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stepper.custom_minimum_size.x = _stepper_width(k)
	stepper.changed.connect(func(_value: int) -> void: _mark())
	for button: Button in [stepper.minus, stepper.plus]:
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_pick.bind(index))
	line.add_child(stepper)
	box.mouse_entered.connect(_pick.bind(index))
	_column.add_child(box)
	rows.append({"uid": entry.get("uid", -1), "space": space, "stepper": stepper, "box": box})


func _pick(index: int) -> void:
	at = index
	_mark()


## 当前行金色选中条加条内左侧小三角（同登陆竖排菜单）；底下三钮里当前那个用金钮，其余木钮。
func _mark() -> void:
	for index: int in rows.size():
		var box: PanelContainer = rows[index]["box"]
		box.add_theme_stylebox_override(&"panel", _row_style(index == at))
	# 焦点在表里时“确定”是金钮（确认键就是它）；落到底下时当前那个是金钮。
	var gold: int = _foot if at >= rows.size() else 1
	var buttons: Array[Button] = [fill_button, confirm_button, back_button]
	for index: int in buttons.size():
		var kind: StringName = &"primary" if index == gold else &"secondary"
		HdWidgets.style_button(buttons[index], _art, kind, _k)
		buttons[index].add_theme_font_size_override(
			&"font_size", TextFit.font_size(BUTTON_SIZE, _k)
		)
	# 一桶都没定时没有可确认的：“确认”灰掉，只能加数量、装满或返回。
	confirm_button.disabled = amounts().is_empty()
	if confirm_button.disabled:
		_dim(confirm_button)


## 禁用钮：用木钮常态整体降透明度，字同色变淡（原禁用切图缩小后像糊掉）。
static func _dim(button: Button) -> void:
	var off: StyleBox = button.get_theme_stylebox(&"normal").duplicate()
	if off is StyleBoxTexture:
		(off as StyleBoxTexture).modulate_color = Color(1, 1, 1, OFF_ALPHA)
	button.add_theme_stylebox_override(&"disabled", off)
	var ink: Color = button.get_theme_color(&"font_color")
	ink.a = OFF_ALPHA
	button.add_theme_color_override(&"font_disabled_color", ink)


func _row_style(chosen: bool) -> StyleBox:
	var left: float = (CARET_INSET + CARET_SIZE.x + 10) * _k
	if not chosen:
		var plain: StyleBoxEmpty = StyleBoxEmpty.new()
		plain.content_margin_left = left
		plain.content_margin_right = 10 * _k
		return plain
	var bar: MenuSelectionStyle = MenuSelectionStyle.new(UiSkin.box(_art, &"hd2d.select.bar"))
	bar.arrow_inside = true
	bar.arrow_inset = CARET_INSET * _k
	bar.arrow_size = CARET_SIZE * _k
	bar.triangle_outward = true
	bar.triangle_fill = CARET_FILL
	bar.triangle_edge = CARET_EDGE
	bar.set_content_margin(SIDE_LEFT, left)
	bar.set_content_margin(SIDE_RIGHT, 10 * _k)
	bar.set_content_margin(SIDE_TOP, 0)
	bar.set_content_margin(SIDE_BOTTOM, 0)
	return bar


static func _band_style(k: float) -> StyleBoxFlat:
	var band: StyleBoxFlat = StyleBoxFlat.new()
	band.bg_color = BAND
	band.border_color = BAND_EDGE
	band.set_border_width_all(maxi(1, roundi(2 * k)))
	band.set_corner_radius_all(roundi(3 * k))
	band.content_margin_left = (CARET_INSET + CARET_SIZE.x + 10) * k
	band.content_margin_right = 10 * k
	return band


## 数量控件收成定稿尺度：方钮 STEP 见方、数量框 FIELD、字 AMOUNT_SIZE。
static func _compact(stepper: HdStepper, k: float) -> void:
	for button: Button in [stepper.minus, stepper.plus]:
		button.custom_minimum_size = Vector2.ONE * STEP * k
	var field: Control = stepper.find_child("HdStepperField", true, false) as Control
	if field == null:
		return
	field.custom_minimum_size = FIELD * k
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# 纸面框切图自带的内容边距比 FIELD 高，不压小会把框撑到整行高（实拍 11-21）。
	var box: StyleBox = field.get_theme_stylebox(&"panel").duplicate()
	box.content_margin_top = 2 * k
	box.content_margin_bottom = 2 * k
	box.content_margin_left = 6 * k
	box.content_margin_right = 6 * k
	field.add_theme_stylebox_override(&"panel", box)
	stepper._amount.add_theme_font_size_override(&"font_size", TextFit.font_size(AMOUNT_SIZE, k))


static func _stepper_width(k: float) -> float:
	return (STEP * 2 + FIELD.x + 16) * k


static func _line(k: float) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", roundi(12 * k))
	return line


static func _cell(
	parent: Control, text: String, size: int, color: Color, k: float, wide: bool
) -> Label:
	var label: Label = HdWidgets.line(parent, text, size, color, k, wide)
	if wide:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
	else:
		label.custom_minimum_size.x = COLUMN * k
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return label


func _confirm_amounts() -> void:
	for row: Dictionary in rows:
		var stepper: HdStepper = row["stepper"]
		if stepper.corrected():
			return
	confirmed.emit()
