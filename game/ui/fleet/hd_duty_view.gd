# 水手比例与粮食分配共用两种操作：选行和调节。每次交回原选项，下一张纸沿用刚才的行。
class_name HdDutyView
extends UiScreen

const CREW: StringName = &"fleet.crew.ratio"
const RATIONS: StringName = &"city.sidebar.rations"
var sheet: HdArchiveSheet
var _spec: InfoPanelSpec
var _row: int = 0
var _again: bool = false
var _selected: TextureRect
var _areas: Array[Rect2] = []
var _crew_sliders: Array[HdStepper] = []
var _crew_percents: Array[Label] = []
var _crew_counts: Array[Label] = []
var _crew_ratios: Array[int] = []
var _crew_drag_base: Array[int] = []
var _crew_drag_row: int = -1
var _crew_syncing: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiScale.listen(_build)
	hide()


func owns_hints() -> bool:
	return visible


func present(menu: MenuSpec) -> bool:
	if HdMenuLayout.art == null or not menu is InfoPanelSpec or menu.id not in [CREW, RATIONS]:
		_again = false
		return false
	var spec: InfoPanelSpec = menu as InfoPanelSpec
	if spec.fields.is_empty():
		return false
	for field: Dictionary in spec.fields:
		if not field.has("minus") or not field.has("plus"):
			return false
		if menu.id == RATIONS and not field.has("set"):
			return false
	if not _again or _spec == null or menu.id != _spec.id:
		_row = 0
	_spec = spec
	show()
	_build()
	return true


func _build() -> void:
	if not visible or _spec == null:
		return
	if is_instance_valid(sheet):
		remove_child(sheet)
		sheet.queue_free()
	sheet = HdArchiveSheet.new()
	add_child(sheet)
	var crew: bool = _spec.id == CREW
	var select: String = host.label(TextRef.ui("archive.choose"))
	var adjust: String = host.label(TextRef.ui("archive.adjust"))
	var actions: Array = [["", "↑ ↓", select], ["", "← →", adjust]]
	var title: String = host.label(TextRef.ui("archive.ratio" if crew else "archive.rations"))
	sheet.setup(host, Vector2(1220, 716), title, {&"keyboard": actions, &"controller": actions})
	_areas.clear()
	_crew_sliders.clear()
	_crew_percents.clear()
	_crew_counts.clear()
	_crew_ratios.clear()
	_crew_drag_base.clear()
	_crew_drag_row = -1
	_crew_syncing = false
	_selected = sheet.badge("list.row.selected", Rect2())
	_selected.stretch_mode = TextureRect.STRETCH_SCALE
	if crew:
		_ship()
		for field: Dictionary in _spec.fields:
			var initial: int = field.get("current", 0)
			_crew_ratios.append(initial)
	for i: int in _spec.fields.size():
		if crew:
			_crew(i, _spec.fields[i])
		else:
			_rations(i, _spec.fields[i])
	_focus(_row)
	_again = false


func _ship() -> void:
	sheet.picture(sheet.resolved(_spec.picture), Rect2(68, 129, 458, 258), true)
	var name_ref: Variant = _spec.context.get("ship_name", _spec.title)
	var title: String = ""
	if name_ref is TextRef:
		var ref: TextRef = name_ref
		title = host.label(ref)
	elif name_ref is String:
		title = str(name_ref)
	sheet.line(title, Rect2(64, 399, 462, 72), 38, true, HORIZONTAL_ALIGNMENT_CENTER)
	if _spec.context.has("crew"):
		sheet.line(
			sheet.word("archive.total", [_spec.context["crew"]]),
			Rect2(64, 469, 462, 62),
			29,
			false,
			HORIZONTAL_ALIGNMENT_CENTER,
			ParchmentSkin.MUTED
		)


func _crew(i: int, field: Dictionary) -> void:
	var has_slider: bool = field.has("ratio_set")
	var y: int = (98 + i * 160) if has_slider else (130 + i * 143)
	var area_h: float = 148.0 if has_slider else 108.0
	var row_h: float = 64.0 if has_slider else 83.0
	var btn_y: float = float(y + 4) if has_slider else float(y + 11)
	var btn_h: float = 56.0 if has_slider else 61.0
	_areas.append(Rect2(534, y - 6 if has_slider else y - 10, 642, area_h))
	var icons: Array[String] = ["command.sail", "sail.delegate", "personnel.crew"]
	sheet.badge("icon." + icons[i], Rect2(593, y + (7 if has_slider else 17), 50, 50))
	var label: TextRef = field["label"]
	sheet.line(host.label(label), Rect2(652, y, 136, row_h), 29, true).name = "DutyLabel%d" % i
	var value: TextRef = field["value"]
	var percent_label: Label = null
	var count_label: Label = null
	if value.args.size() == 2:
		percent_label = sheet.line(
			"%s%%" % str(value.args[0]),
			Rect2(866, y, 102, row_h),
			32,
			true,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		percent_label.name = "DutyPercent%d" % i
		count_label = sheet.line(
			sheet.word("archive.people", [value.args[1]]),
			Rect2(1046, y, 118, row_h),
			30,
			true,
			HORIZONTAL_ALIGNMENT_RIGHT
		)
		count_label.name = "DutyCount%d" % i
	else:
		var box: Rect2 = Rect2(868, y, 206, row_h)
		sheet.line(host.label(value), box, 28, true, HORIZONTAL_ALIGNMENT_CENTER).name = (
			"DutyValue%d" % i
		)
	_crew_percents.append(percent_label)
	_crew_counts.append(count_label)
	_step(i, field, false, Rect2(792, btn_y, 67, btn_h))
	_step(i, field, true, Rect2(974 if value.args.size() == 2 else 1090, btn_y, 67, btn_h))
	if not has_slider:
		_crew_sliders.append(null)
		return
	var base: int = field["ratio_set"]
	var current: int = field.get("current", 0)
	var stepper: HdStepper = HdStepper.make(sheet.art, sheet.k, 0, 100, current)
	stepper.name = "RatioStepper_%d" % i
	stepper.slider.scrollable = false
	(stepper.get_child(0) as Control).hide()
	sheet.put(stepper, Rect2(593, y + 76, 571, 48))
	stepper.slider.custom_minimum_size = Vector2(571, 48) * sheet.k
	stepper.slider.drag_started.connect(_begin_crew_drag.bind(i))
	stepper.changed.connect(_preview_crew_drag.bind(i))
	stepper.slider.drag_ended.connect(_commit_crew_drag.bind(i, base, current, stepper))
	_crew_sliders.append(stepper)


func _begin_crew_drag(index: int) -> void:
	_crew_drag_row = index
	_crew_drag_base = _crew_ratios.duplicate()
	_focus(index)


func _preview_crew_drag(amount: int, index: int) -> void:
	if _crew_syncing or _crew_ratios.size() != 3:
		return
	var origin: Array[int] = _crew_drag_base if _crew_drag_row == index else _crew_ratios
	var preview: Array[int] = CrewRules.preview_set_ratio(origin, index, amount)
	_apply_crew_preview(preview)


func _commit_crew_drag(
	_moved: bool, index: int, base: int, original: int, stepper: HdStepper
) -> void:
	_crew_drag_row = -1
	_crew_drag_base.clear()
	if stepper.value != original:
		_send(index, base + stepper.value)
	else:
		_apply_crew_preview(_crew_ratios)


func _apply_crew_preview(ratios: Array[int]) -> void:
	if ratios.size() != 3:
		return
	var crew_total: int = _spec.context.get("crew", 0)
	var counts: Array[int] = CrewRules.split(crew_total, ratios[0], ratios[1])
	_crew_syncing = true
	for j: int in 3:
		if j < _crew_sliders.size() and is_instance_valid(_crew_sliders[j]):
			_crew_sliders[j].set_value(ratios[j])
		if j < _crew_percents.size() and is_instance_valid(_crew_percents[j]):
			_crew_percents[j].text = "%d%%" % ratios[j]
		if j < _crew_counts.size() and is_instance_valid(_crew_counts[j]):
			_crew_counts[j].text = sheet.word("archive.people", [counts[j]])
	_crew_syncing = false


func _rations(i: int, field: Dictionary) -> void:
	var y: int = 114 + i * 220
	var base: int = field["set"]
	var current: int = field["current"]
	var area: Rect2 = Rect2(54, y - 9, 1114, 198)
	_areas.append(area)
	var row: Control = Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.put(row, area)
	if _again and i == _row:
		HdRationRow.flash(row, sheet.k)
	var stamp: TextureRect = sheet.badge(
		"notice.seal.water" if base == RationFlow.SET_WATER else "notice.seal.food",
		Rect2(108, y + 14, 94, 94)
	)
	stamp.name = "RowIcon%d" % i
	var caption: TextRef = field["label"]
	sheet.line(host.label(caption), Rect2(228, y + 12, 147, 94), 37, true)
	var percent: Label = sheet.line(
		"%d%%" % current, Rect2(378, y + 12, 155, 94), 41, true, HORIZONTAL_ALIGNMENT_RIGHT
	)
	var stepper: HdStepper = HdStepper.make(sheet.art, sheet.k, 0, 100, current)
	stepper.name = "Stepper_%d" % base
	# 只用 A0 滑条，数值在刻度左面，微调和预设在下面。
	(stepper.get_child(0) as Control).hide()
	row.add_child(stepper)
	stepper.position = Vector2(529, 46) * sheet.k
	stepper.size = Vector2(578, 50) * sheet.k
	stepper.changed.connect(func(amount: int) -> void: percent.text = "%d%%" % amount)
	stepper.slider.drag_ended.connect(func(_moved: bool) -> void: _send(i, base + stepper.value))
	var presets: Array = field.get("presets", [])
	for n: int in presets.size():
		var value: int = presets[n]
		var key: String = HdRationRow.NAMES.get(value, "")
		var text: String = sheet.word(key) if not key.is_empty() else "%d%%" % value
		var preset: Button = sheet.button(
			text, Rect2(596 + n * 194, y + 111, 181, 64), value == current
		)
		preset.name = "preset_%d" % (base + value)
		preset.pressed.connect(_send.bind(i, base + value))
	_step(i, field, false, Rect2(989, y + 111, 75, 64))
	_step(i, field, true, Rect2(1081, y + 111, 75, 64))


func _step(i: int, field: Dictionary, positive: bool, rect: Rect2) -> void:
	var key: String = "plus" if positive else "minus"
	var value: int = field[key]
	var button: Button = sheet.button("+" if positive else "−", rect)
	button.name = "%s_%d" % [key, value]
	for option: MenuOption in _spec.options:
		if option.value == value:
			button.tooltip_text = host.label(option.label)
			break
	button.pressed.connect(_send.bind(i, value))
	HdHoldRepeat.watch(button, _send.bind(i, value))


func _send(index: int, value: int) -> void:
	if not visible or not host.active:
		return
	_row = index
	_again = true
	host.submit(Choice.answer(value))


func _focus(index: int) -> void:
	_row = wrapi(index, 0, _areas.size())
	sheet.put(_selected, _areas[_row])


func _input(event: InputEvent) -> void:
	if (
		not visible
		or _crew_drag_row >= 0
		or not event is InputEventMouseMotion
		or not is_instance_valid(sheet)
	):
		return
	var point: Vector2 = (get_local_mouse_position() - sheet.origin) / sheet.k
	for i: int in _areas.size():
		if _areas[i].has_point(point):
			_focus(i)


func handle_input(event: InputEvent) -> bool:
	if HdEditableNumber.digit_char(event) == "0":
		return true
	for key: StringName in [&"app_up", &"app_down", &"app_left", &"app_right"]:
		if not GameInputActions.pressed(event, key, true):
			continue
		if key in [&"app_up", &"app_down"]:
			_focus(_row + (-1 if key == &"app_up" else 1))
		else:
			var value: int = _spec.fields[_row]["minus" if key == &"app_left" else "plus"]
			_send(_row, value)
		return true
	return false
