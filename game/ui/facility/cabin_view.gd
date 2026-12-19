# A3 ⑧ 改造舱室一屏（定稿帧 12，分镜 船-07）：工作台左边船名、船型与船图，右边“船员舱”“炮舱”两条
# 数量调节（−／数量／＋、滑条、两端上下限），炮舱改小要拆炮时挂红字纸签；下面即时算载货量，收费时写
# “改造费　付后”。接管 CabinSpec；“确定”交回 Choice(船员舱)，炮舱写在 text 里，
# 由 CabinRelay 按原顺序依次作答；“取消”走取消。预览只读 CabinSpec.preview，不算规则。
class_name CabinView
extends UiScreen

const PANEL: Rect2 = Rect2(24, 138, 1358, 858)
const LEFT: float = 520.0
## 船图显示框（16:9，用户 11-16“船图放大些”：左栏宽 520 内放满）。
const PICTURE: Vector2 = Vector2(496, 279)
const FIELD_WIDTH: float = 500.0
const STEP: float = 52.0
const BUTTON: Vector2 = Vector2(190, 52)
const WARN_INK: Color = Color("a02416")

var _spec: CabinSpec
var _art: ArtResolver
var _crew: HdStepper
var _guns: HdStepper
var _removed: Control
var _cargo: Label
var _fee: Label
var _ok: Button
var _cancel: Button
## 0 船员舱、1 炮舱、2 按钮行。
var _row: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiScale.listen(_rebuild)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is CabinSpec or HdMenuLayout.art == null:
		return false
	_spec = menu as CabinSpec
	_art = HdMenuLayout.art
	_row = 0
	show()
	_rebuild()
	return true


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func steppers() -> Array[HdStepper]:
	return [_crew, _guns]


func cargo_text() -> String:
	return _cargo.text if is_instance_valid(_cargo) else ""


func fee_text() -> String:
	return _fee.text if is_instance_valid(_fee) and _fee.visible else ""


func removed_tag() -> Control:
	return _removed


func ok_button() -> Button:
	return _ok


## ↑↓ 换滑条（再往下到按钮），←→ 调当前滑条或在按钮间换；确认键即“确定”。
func handle_input(event: InputEvent) -> bool:
	if (
		_row < 2
		and is_instance_valid(_crew)
		and HdEditableNumber.handle_digit(event, (_crew if _row == 0 else _guns).box)
	):
		return true
	if HdEditableNumber.digit_char(event) == "0":
		return true
	return _navigation_input(event)


func _navigation_input(event: InputEvent) -> bool:
	if _crew == null:
		return false
	for action: StringName in [&"app_up", &"app_down"]:
		if GameInputActions.pressed(event, action, true):
			_row = clampi(_row + (-1 if action == &"app_up" else 1), 0, 2)
			_mark_row()
			return true
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			var step: int = -1 if action == &"app_left" else 1
			if _row < 2:
				var stepper: HdStepper = _crew if _row == 0 else _guns
				stepper.set_value(stepper.value + step)
			else:
				var focused: Control = get_viewport().gui_get_focus_owner()
				(_cancel if focused == _ok else _ok).grab_focus()
			return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if _row == 2 and get_viewport().gui_get_focus_owner() == _cancel:
			host.cancel()
		else:
			_submit()
		return true
	return false


func _k() -> float:
	return UiScale.factor / 1.5


func _rebuild() -> void:
	if not visible or _spec == null:
		return
	var k: float = _k()
	size = get_viewport_rect().size
	var keep: Vector2i = (
		Vector2i(_crew.value, _guns.value)
		if is_instance_valid(_crew) and is_instance_valid(_guns)
		else Vector2i(_spec.crew, _spec.guns)
	)
	var bench: PanelContainer = HdWorkbench.build(self, _art, host.label(_spec.title), k)
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override(&"separation", roundi(40 * k))
	bench.add_child(body)
	body.add_child(_ship_side(k))
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", roundi(14 * k))
	body.add_child(right)
	_crew = _block(right, "shipyard.cabins.crew", _spec.crew_min, _spec.crew_max, keep.x, k, false)
	_guns = _block(right, "shipyard.cabins.guns", 0, _spec.gun_slots, keep.y, k, true)
	HdWidgets.rule(right, _art, k)
	var cargo_row: HBoxContainer = HBoxContainer.new()
	right.add_child(cargo_row)
	var caption: Label = HdWidgets.line(
		cargo_row, host.label(TextRef.ui("shipyard.detail_cargo")), 28, ParchmentSkin.MUTED, k
	)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cargo = HdWidgets.line(cargo_row, "", 32, ParchmentSkin.INK, k, true)
	_cargo.name = "Cargo"
	_fee = HdWidgets.line(right, "", 26, ParchmentSkin.INK, k, true)
	_fee.name = "Fee"
	_fee.visible = _spec.charge
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(spacer)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override(&"separation", roundi(20 * k))
	right.add_child(buttons)
	_ok = HdWidgets.button(
		buttons, _art, host.label(TextRef.ui("shipyard.cabins.ok")), &"primary", k, BUTTON
	)
	_ok.name = "Ok"
	_ok.pressed.connect(_submit)
	_crew.guard_submit(_ok)
	_guns.guard_submit(_ok)
	_crew.box.get_line_edit().focus_entered.connect(func() -> void: _row = 0)
	_guns.box.get_line_edit().focus_entered.connect(func() -> void: _row = 1)
	_cancel = HdWidgets.button(
		buttons, _art, host.label(TextRef.ui("common.cancel")), &"quiet", k, BUTTON
	)
	_cancel.name = "Cancel"
	_cancel.pressed.connect(func() -> void: host.cancel())
	for button: Button in [_ok, _cancel]:
		MenuFocus.follow_pointer(button)
		button.focus_entered.connect(func() -> void: _row = 2)
	for button: Button in [_crew.minus, _crew.plus, _guns.minus, _guns.plus]:
		MenuFocus.follow_pointer(button)
		var index: int = 0 if button in [_crew.minus, _crew.plus] else 1
		button.focus_entered.connect(func() -> void: _row = index)
	_crew.changed.connect(func(_value: int) -> void: _refresh())
	_guns.changed.connect(func(_value: int) -> void: _refresh())
	HdWorkbench.place(self, PANEL, k)
	_refresh()
	_mark_row()


func _ship_side(k: float) -> VBoxContainer:
	var side: VBoxContainer = VBoxContainer.new()
	side.name = "Ship"
	side.custom_minimum_size.x = LEFT * k
	side.add_theme_constant_override(&"separation", roundi(28 * k))
	var names: String = host.label(_spec.ship_name) if _spec.ship_name != null else ""
	if _spec.type_name != null:
		names += "　" + host.label(_spec.type_name)
	var heading: Label = HdWidgets.line(side, names, 30, ParchmentSkin.INK, k, true)
	heading.name = "ShipName"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	TextFit.apply(heading, TextFit.Mode.SHRINK)
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = ShipArt.picture(_art, _spec.ship_type)
	ShipArt.fit(picture, PICTURE * k)
	side.add_child(picture)
	return side


## 一条数量调节：标题与“下限–上限”，炮舱右端留拆炮纸签；下面 −／数量／＋，再下滑条与两端数字。
func _block(
	parent: VBoxContainer, key: String, low: int, high: int, start: int, k: float, guns: bool
) -> HdStepper:
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override(&"separation", roundi(16 * k))
	parent.add_child(head)
	HdWidgets.line(head, host.label(TextRef.ui(key)), 30, ParchmentSkin.INK, k, true)
	var span: Label = HdWidgets.line(
		head,
		host.label(TextRef.ui("shipyard.cabins.range", [low, high])),
		22,
		ParchmentSkin.MUTED,
		k
	)
	span.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	span.size_flags_vertical = Control.SIZE_SHRINK_END
	if guns:
		var tags: HBoxContainer = HBoxContainer.new()
		tags.name = "Removed"
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(tags)
		_removed = tags
	var stepper: HdStepper = HdStepper.make(_art, k, low, high, start)
	stepper.name = "Guns" if guns else "Crew"
	stepper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 定稿帧 12：−／＋ 是方形木钮，数量框与钮同高、横向撑满。
	for button: Button in [stepper.minus, stepper.plus]:
		HdWidgets.style_button(button, _art, &"secondary", k)
		button.custom_minimum_size = Vector2.ONE * STEP * k
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var field: PanelContainer = stepper.find_child("HdStepperField", true, false) as PanelContainer
	if field != null:
		field.custom_minimum_size = Vector2(FIELD_WIDTH, STEP) * k
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var box: StyleBox = field.get_theme_stylebox(&"panel").duplicate()
		box.content_margin_top = 0.0
		box.content_margin_bottom = 0.0
		field.add_theme_stylebox_override(&"panel", box)
	stepper.slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(stepper)
	# 定稿帧 12：两端刻度紧贴滑条下方（滑条与刻度放进同一列，不吃步进器的行距）。
	var track: VBoxContainer = VBoxContainer.new()
	track.add_theme_constant_override(&"separation", 0)
	stepper.remove_child(stepper.slider)
	track.add_child(stepper.slider)
	stepper.add_child(track)
	var ends: HBoxContainer = HBoxContainer.new()
	track.add_child(ends)
	var left: Label = HdWidgets.line(ends, str(low), 20, ParchmentSkin.MUTED, k)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HdWidgets.line(ends, str(high), 20, ParchmentSkin.MUTED, k)
	return stepper


func _refresh() -> void:
	if not _spec.preview.is_valid():
		return
	var preview: Dictionary = _spec.preview.call(_crew.value, _guns.value)
	if preview.get("valid", false) != true:
		return
	var overload: bool = preview.get("overload", false)
	var cargo: int = preview.get("cargo_capacity", 0)
	_cargo.text = host.label(TextRef.ui("shipyard.detail_number", [cargo]))
	_cargo.add_theme_color_override(&"font_color", WARN_INK if overload else ParchmentSkin.INK)
	for child: Node in _removed.get_children():
		_removed.remove_child(child)
		child.queue_free()
	var removed: int = preview.get("guns_removed", 0)
	if removed > 0:
		var tag: Control = HdWidgets.tag(
			_removed,
			_art,
			host.label(TextRef.ui("shipyard.cabins.guns_removed", [removed])),
			&"warn",
			_k()
		)
		tag.name = "RemovedTag"
	if _spec.charge:
		var fee: int = preview.get("fee", 0)
		var after: int = preview.get("cash_after", 0)
		_fee.text = host.label(
			TextRef.ui(
				"shipyard.cabins.fee",
				[
					host.label(TextRef.ui("trade.coins", [fee])),
					host.label(DisplayFormat.purse(after))
				]
			)
		)


func _mark_row() -> void:
	if _row == 0:
		_crew.plus.grab_focus()
	elif _row == 1:
		_guns.plus.grab_focus()
	elif get_viewport().gui_get_focus_owner() != _cancel:
		_ok.grab_focus()


func _submit() -> void:
	if not visible or _crew == null:
		return
	if _crew.corrected() or _guns.corrected():
		return
	var choice: Choice = Choice.answer(_crew.value)
	choice.text = str(_guns.value)
	host.submit(choice)
