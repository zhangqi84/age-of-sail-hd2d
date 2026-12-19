# 码头全舰队补给。界面只在快照上选模式、天数，确认才把选择交回流程层。
class_name FleetSupplyView
extends UiScreen

const PANEL: Rect2 = Rect2(28, 140, 1350, 855)
const INK: Color = ParchmentSkin.INK
const MUTED: Color = ParchmentSkin.MUTED
const GREEN: Color = Color("20553b")
const RED: Color = Color("892f13")
const MODES: Array[String] = ["both", "water", "food"]
const GOALS: Array[String] = ["goal", "water_goal", "food_goal"]
const STEPS: Array[int] = [10, 30, 60, 90, 0]

var _plan: FleetSupplyPlan
var _mode: int
var _days: int
var _requested: int
var _pages: RivetScroll
var _max_days: int
var _detail: bool
var _art: ArtResolver
var _k: float
var _body: Control
var _days_box: SpinBox
var _slider: HSlider
var _ok: Button
var _note: Label
var _cost: Label
var _balance: Label
var _space: Label
var _bar: Control
var _presets: Array[Button] = []
var _values: Array[Label] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScale.listen(_build)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is FleetSupplySpec or HdMenuLayout.art == null:
		return false
	_plan = (menu as FleetSupplySpec).plan
	_art = HdMenuLayout.art
	_mode = FleetSupplyPlan.Mode.BOTH
	_requested = FleetSupplySpec.DEFAULT_DAYS
	_detail = false
	show()
	_build()
	return true


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func hints_right() -> bool:
	return true


func _word(key: String, args: Array = []) -> String:
	return host.label(TextRef.ui("harbor.quick." + key, args))


func _put(node: Control, rect: Rect2) -> void:
	node.position = rect.position * _k
	node.size = rect.size * _k


func _line(
	text: String,
	rect: Rect2,
	font_size: int = 28,
	color: Color = INK,
	bold: bool = false,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label: Label = HdWidgets.line(_body, text, font_size, color, _k, bold)
	label.horizontal_alignment = align
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_put(label, rect)
	return label


func _button(text: String, rect: Rect2, callback: Callable, kind: StringName = &"quiet") -> Button:
	var button: Button = HdWidgets.button(_body, _art, text, kind, _k, rect.size)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	_put(button, rect)
	return button


func _icon(key: String, x: int, y: int, side: int = 42) -> void:
	var icon: TextureRect = TextureRect.new()
	icon.texture = UiSkinHd.icon(_art, key)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(icon)
	_put(icon, Rect2(x, y, side, side))


func _rule(y: int) -> void:
	var rule: Control = HdWidgets.rule(_body, _art, _k)
	_put(rule, Rect2(12, y, 1228, 3))


func _build() -> void:
	if not visible or _plan == null:
		return
	_k = UiScale.factor / 1.5
	size = get_viewport_rect().size
	_max_days = _plan.maximum(_mode)
	_days = mini(_requested, _max_days)
	_values.clear()
	_presets.clear()
	var bench: PanelContainer = HdWorkbench.build(
		self, _art, _word("detail" if _detail else "title"), _k
	)
	_body = Control.new()
	bench.add_child(_body)
	if _detail:
		_details()
	else:
		_controls()
		_summary()
	_rule(614)
	_icon("status.gold", 14, 631)
	_line(_word("cost"), Rect2(70, 623, 138, 57), 28, INK, true)
	_cost = _line("", Rect2(210, 623, 423, 57), 35, RED, true)
	_balance = _line("", Rect2(636, 623, 600, 57), 28, INK, false, HORIZONTAL_ALIGNMENT_RIGHT)
	_note = _line("", Rect2(14, 688, 745, 62), 26, GREEN, true)
	var back: String = _word("return") if _detail else host.label(TextRef.ui("common.cancel"))
	_button(back, Rect2(788, 685, 196, 65), _back).name = "Back"
	_ok = _button(_word("ok"), Rect2(1004, 677, 238, 80), _submit, &"primary")
	_ok.name = "ConfirmSupply"
	if not _detail:
		HdEditableNumber.bind_submit(_days_box, _slider, _change, [_ok])
	_refresh()
	HdWorkbench.place(self, PANEL, _k)
	_sync_hints()


func _controls() -> void:
	_icon("info.ships", 12, 8)
	_line(_word("fleet", [_plan.ships.size()]), Rect2(66, 0, 211, 56), 28, INK, true)
	_icon("status.crew", 277, 8)
	_line(_word("crew", [_plan.crew]), Rect2(330, 0, 385, 56), 28, INK, true)
	_button(_word("view"), Rect2(972, 0, 268, 55), _toggle_detail).name = "Details"
	for i: int in MODES.size():
		var kind: StringName = &"secondary" if i == _mode else &"quiet"
		var tab: Button = _button(
			_word(MODES[i]), Rect2(12 + i * 413, 71, 400, 72), _switch.bind(i), kind
		)
		tab.name = "Mode%d" % i
		var symbol: String = ["verb.supply", "status.water", "status.food"][i]
		_icon(symbol, 96 + i * 413, 87, 39)
	_line(_word(GOALS[_mode]), Rect2(12, 166, 154, 63), 30, INK, true)
	_days_box = SpinBox.new()
	_days_box.name = "Days"
	HdNumberInput._hide_spin_buttons(_days_box)
	_days_box.min_value = 1 if _max_days > 0 else 0
	_days_box.max_value = _max_days
	_days_box.value = _days
	_days_box.editable = _max_days > 0
	_days_box.suffix = _word("day")
	_days_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var edit: LineEdit = _days_box.get_line_edit()
	edit.add_theme_font_override(&"font", UiSkinHd.font(true))
	edit.add_theme_font_size_override(&"font_size", TextFit.font_size(32, _k))
	edit.add_theme_color_override(&"font_color", INK)
	edit.add_theme_color_override(&"font_uneditable_color", MUTED)
	edit.add_theme_stylebox_override(&"normal", ParchmentSkin.box(_art, "field"))
	_body.add_child(_days_box)
	_put(_days_box, Rect2(166, 164, 213, 67))
	for delta: int in [-1, 1]:
		var step: BaseButton = HdNumberInput.step_button(
			_art, "minus" if delta < 0 else "plus", _days_box, delta, _k
		)
		step.disabled = _max_days < 2
		step.name = "Less" if delta < 0 else "More"
		step.custom_minimum_size = Vector2(76, 76) * _k
		var glyph: Control = step.get_child(0) as Control
		glyph.offset_left = 20 * _k
		glyph.offset_top = 20 * _k
		glyph.offset_right = -20 * _k
		glyph.offset_bottom = -20 * _k
		_body.add_child(step)
		step.button_down.connect(_commit_days_edit)
		_put(step, Rect2(403 if delta < 0 else 1163, 159, 76, 76))
	_slider = HdNumberInput.slider(_days_box, _art, _k)
	_slider.name = "DaySlider"
	_slider.editable = _max_days > 1
	_body.add_child(_slider)
	_put(_slider, Rect2(498, 164, 646, 66))
	_days_box.value_changed.connect(_change)
	HdEditableNumber.attach(_days_box, _slider, _change)
	for i: int in STEPS.size():
		var days: int = STEPS[i]
		var text: String = _word("days", [days]) if days > 0 else _word("max")
		var button: Button = _button(text, Rect2(12 + i * 183, 249, 171, 55), _preset.bind(days))
		button.name = "Days%d" % days
		button.disabled = days > _max_days or _max_days == 0
		_presets.append(button)
	_line(
		_word("bound", [_max_days]),
		Rect2(925, 249, 311, 55),
		25,
		INK,
		true,
		HORIZONTAL_ALIGNMENT_RIGHT
	)


func _skipped(index: int) -> bool:
	return _mode == (FleetSupplyPlan.Mode.FOOD if index == 0 else FleetSupplyPlan.Mode.WATER)


func _summary() -> void:
	var heads: Array[String] = ["item", "current", "after", "added", "fee"]
	var columns: Array[int] = [32, 264, 500, 760, 1000]
	var strip: Panel = Panel.new()
	strip.add_theme_stylebox_override(&"panel", HdPaper.nine(_art, "table.header", 0.7, _k))
	_body.add_child(strip)
	_put(strip, Rect2(12, 324, 1228, 52))
	for i: int in heads.size():
		var align: HorizontalAlignment = (
			HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_CENTER
		)
		if i == 4:
			align = HORIZONTAL_ALIGNMENT_RIGHT
		_line(_word(heads[i]), Rect2(columns[i], 324, 214, 52), 24, INK, true, align)
	for i: int in 2:
		var y: int = 378 + i * 83
		var skip: bool = _skipped(i)
		var color: Color = MUTED if skip else INK
		_icon("status.water" if i == 0 else "status.food", 32, y + 12, 54)
		_line(_word("fresh" if i == 0 else "grain"), Rect2(98, y, 161, 44), 29, color, true)
		var unit: String = _word("free") if i == 0 else _word("unit", [_plan.price])
		_line(unit, Rect2(98, y + 41, 185, 35), 21, MUTED)
		var days: int = (
			FleetSupplyPlan.endurance(_plan.water, _plan.daily_water)
			if i == 0
			else FleetSupplyPlan.endurance(_plan.food, _plan.daily_food)
		)
		_line(
			_word("days", [days]),
			Rect2(264, y, 214, 80),
			28,
			color,
			false,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		_values.append(
			_line("", Rect2(500, y, 214, 80), 31, color, true, HORIZONTAL_ALIGNMENT_CENTER)
		)
		_values.append(
			_line(
				"",
				Rect2(748, y, 238, 80),
				29,
				MUTED if skip else GREEN,
				true,
				HORIZONTAL_ALIGNMENT_CENTER
			)
		)
		_values.append(
			_line("", Rect2(986, y, 228, 80), 27, color, false, HORIZONTAL_ALIGNMENT_RIGHT)
		)
		_rule(y + 82)
	_icon("info.cargo", 16, 558)
	_line(_word("hold"), Rect2(67, 550, 141, 58), 26)
	_bar = Control.new()
	_body.add_child(_bar)
	_put(_bar, Rect2(210, 568, 184, 21))
	_bar.draw.connect(_draw_bar)
	_space = _line("", Rect2(415, 550, 360, 58), 27, INK, true)
	_line(_word("estimate"), Rect2(780, 550, 457, 58), 24, MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_bar() -> void:
	var q: Dictionary = _quote()
	var width: float = _bar.size.x * q.free / maxi(1, _plan.free)
	_bar.draw_rect(Rect2(Vector2.ZERO, _bar.size), Color("68411f"))
	_bar.draw_rect(Rect2(0, 0, width, _bar.size.y), Color("dda845"))
	_bar.draw_rect(Rect2(Vector2.ZERO, _bar.size), Color("83572d"), false, 1)


func _quote() -> Dictionary:
	if _max_days == 0:
		# 没有可选天数时，显示现有值，不能把第 0 天当成要购买的离港口粮。
		return {
			"water": 0,
			"food": 0,
			"free": _plan.free,
			"cost": 0,
			"can_load": false,
			"water_days": FleetSupplyPlan.endurance(_plan.water, _plan.daily_water),
			"food_days": FleetSupplyPlan.endurance(_plan.food, _plan.daily_food)
		}
	return _plan.quote(_mode, _days)


func _refresh() -> void:
	var q: Dictionary = _quote()
	_cost.text = _word("gold", [q.cost])
	var balance: int = _plan.money - q.cost
	_balance.text = _word("balance", [DisplayFormat.purse(balance)])
	_ok.disabled = not q.can_load
	var wd: int = q.water_days
	var fd: int = q.food_days
	var end: int = mini(wd, fd)
	var note: String = _word("sail", [end])
	if _mode != FleetSupplyPlan.Mode.BOTH:
		var water_only: bool = _mode == FleetSupplyPlan.Mode.WATER
		note = _word(
			"same",
			[
				_word("grain" if water_only else "fresh"),
				q.food_days if water_only else q.water_days,
				end
			]
		)
	if not _detail and _days_box.get_meta(&"outside", false) and _days == _max_days:
		note = _word("overflow", [_max_days])
		_note.add_theme_color_override(&"font_color", RED)
	elif _days == _max_days and q.can_load:
		note = _word("reached", [_max_days])
		_note.add_theme_color_override(&"font_color", INK)
	elif _max_days == 0:
		var problem: String = _plan.quote(_mode, 1).problem
		note = _word(problem, [_max_days] if problem in ["space", "funds"] else [])
		_note.add_theme_color_override(&"font_color", RED)
	else:
		_note.add_theme_color_override(&"font_color", GREEN)
		if not q.can_load:
			note = _word("none")
	_note.text = note
	if _detail:
		return
	_space.text = _word("space_left", [_plan.free, q.free])
	_bar.queue_redraw()
	for i: int in 2:
		var skip: bool = _skipped(i)
		var added: int = q.water if i == 0 else q.food
		_values[i * 3].text = _word("days", [q.water_days if i == 0 else q.food_days])
		var amount: String = _word("plus", [added]) if added > 0 else _word("enough")
		_values[i * 3 + 1].text = _word("skip") if skip else amount
		var cost: String = _word("free") if i == 0 else _word("gold", [q.cost])
		_values[i * 3 + 2].text = "—" if skip else cost
	for i: int in STEPS.size():
		var selected: bool = (
			STEPS[i] == _days or (STEPS[i] == 0 and _days == _max_days and not _days in STEPS)
		)
		HdWidgets.style_button(_presets[i], _art, &"primary" if selected else &"quiet", _k)


func _details() -> void:
	_line(
		_word("detail_goal", [_word(MODES[_mode]), mini(_days, _max_days)]),
		Rect2(14, 0, 780, 57),
		30,
		INK,
		true
	)
	_line(_word("estimate"), Rect2(785, 0, 450, 57), 24, MUTED, false, HORIZONTAL_ALIGNMENT_RIGHT)
	var titles: Array[String] = ["ship", "sailors", "water_units", "food_units", "hold"]
	for i: int in titles.size():
		_line(
			_word(titles[i]),
			Rect2(20 if i == 0 else 210 + i * 210, 66, 180, 46),
			25,
			INK,
			true,
			HORIZONTAL_ALIGNMENT_CENTER
		)
	_rule(114)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "AllocationScroll"
	_body.add_child(scroll)
	var pitch: int = roundi(84 * _k)
	_put(scroll, Rect2(12, 119, 1226, 420))
	scroll.size.y = pitch * 5
	_pages = RivetScroll.attach(scroll, _art, false, pitch * 5)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 0)
	scroll.add_child(list)
	var rows: Array[Dictionary] = _plan.distribute(_mode, _days) if _max_days > 0 else []
	for i: int in _plan.ships.size():
		var ship: Dictionary = _plan.ships[i]
		var row: Dictionary = (
			rows[i] if not rows.is_empty() else {"water": 0, "food": 0, "free": ship.free}
		)
		var slot: Control = Control.new()
		slot.custom_minimum_size.y = pitch
		list.add_child(slot)
		var picture: TextureRect = TextureRect.new()
		var type_id: int = ship.type
		picture.texture = ShipArt.thumbnail(_art, type_id)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.add_child(picture)
		_put(picture, Rect2(0, 2, 135, 78))
		var label: Label = HdWidgets.line(
			slot, host.label(TextRef.ui("ship.name", [ship.uid])), 26, INK, _k, true
		)
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.tooltip_text = label.text
		_put(label, Rect2(140, 0, 254, 84))
		var crew: int = ship.crew
		_figures(slot, crew, row, 0)
	_rule(545)
	_line(_word("all"), Rect2(26, 548, 234, 62), 27, INK, true)
	_figures(_body, _plan.crew, _quote(), 536)


func _figures(parent: Control, crew: int, row: Dictionary, y: int) -> void:
	var amounts: Array[int] = [crew, row.water, row.food, row.free]
	for i: int in amounts.size():
		var added: bool = i in [1, 2]
		var text: String = DisplayFormat.money(amounts[i])
		if added:
			text = "＋" + text if amounts[i] > 0 else "—"
		var label: Label = HdWidgets.line(parent, text, 28, GREEN if added else INK, _k, true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_put(label, Rect2(408 + i * 210, y, 180, 84))


func _sync_hints() -> void:
	if (
		is_instance_valid(host)
		and is_instance_valid(host.facility_view)
		and host.facility_view.visible
	):
		FacilityChrome.show_hints(host.facility_view, FacilityChrome.hints(host))


func _commit_days_edit() -> bool:
	return not _detail and HdEditableNumber.consume_or_commit(_days_box, _slider, _change)


func _switch(mode: int) -> void:
	_commit_days_edit()
	_mode = mode
	_build()


func _change(value: float) -> void:
	_days = roundi(value)
	_requested = _days
	_refresh()


func _preset(days: int) -> void:
	var target: int = days if days > 0 else _max_days
	if is_instance_valid(_days_box):
		var edit: LineEdit = _days_box.get_line_edit()
		if edit.has_focus():
			edit.release_focus()
		HdEditableNumber.reset(_days_box)
		edit.text = str(target)
		_days_box.apply()
	_change(target)


func _toggle_detail() -> void:
	_commit_days_edit()
	_detail = not _detail
	_build()


func _back() -> void:
	if _detail:
		_toggle_detail()
	else:
		host.cancel()


func _submit() -> void:
	if _commit_days_edit():
		return
	if host.active and not _ok.disabled:
		host.submit(Choice.answer(FleetSupplySpec.answer(_mode, _days)))


func handle_input(event: InputEvent) -> bool:
	if not _detail and HdEditableNumber.handle_digit(event, _days_box):
		return true
	if HdEditableNumber.digit_char(event) == "0":
		return true
	return _navigation_input(event)


func _navigation_input(event: InputEvent) -> bool:
	if GameInputActions.pressed(event, &"app_cancel"):
		_back()
		return true
	if event is InputEventMouseButton:
		return false
	if GameInputActions.pressed(event, &"app_confirm"):
		_submit()
		return true
	if (
		GameInputActions.pressed(event, &"app_page_down")
		or GameInputActions.pressed(event, &"app_page_up")
	):
		_toggle_detail()
		return true
	return _adjust(event)


func _adjust(event: InputEvent) -> bool:
	for direction: int in [-1, 1]:
		if _detail:
			if GameInputActions.pressed(event, &"app_up" if direction < 0 else &"app_down", true):
				_pages.turn(direction)
				return true
			continue
		if GameInputActions.pressed(event, &"app_left" if direction < 0 else &"app_right", true):
			_commit_days_edit()
			_days_box.value += direction
			return true
		if GameInputActions.pressed(event, &"app_up" if direction < 0 else &"app_down", true):
			_switch(posmod(_mode + direction, MODES.size()))
			return true
	return false
