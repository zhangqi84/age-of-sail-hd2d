# A3 ⑧ 造新船选材一屏（定稿帧 11，分镜 船-04）：工作台左边船图卡（船型、船图、载货、船员、炮门），
# 右边“选材”材料卡（色块、材料名、造价、耐久），选中的金框，下面“比第一种：造价 ▲／▼　耐久 ▲／▼”；
# 底部“选定／返回”。接管 MaterialPickSpec；选定交回材质号，返回走取消。
# 材料小图是 D3 切图 shipyard.material.<键>（#1264，160×120 不带框），缺图时用纯色块占位。
class_name MaterialPickerView
extends UiScreen

## 面板下沿停在提示条上方（定稿帧 11：提示条压在面板外）。
const PANEL: Rect2 = Rect2(24, 138, 1869, 858)
const SHIP_CARD: Vector2 = Vector2(645, 0)
## 船图显示框（16:9，用户 11-16“船图放大些”：接近定稿帧 11 船卡的占比）。
const PICTURE: Vector2 = Vector2(576, 324)
const MATERIAL_CARD: Vector2 = Vector2(327, 237)
## 材料小图（160×120 原图）按定稿帧 11 的高度缩放。
const SWATCH: Vector2 = Vector2(128, 96)
## 材质号 0..5 对应的切图键（与 ShipyardNewFlow.HULL_MATERIALS 同序）。
const MATERIAL_KEYS: Array[String] = ["teak", "cedar", "beech", "oak", "copper", "iron"]
const COLUMNS: int = 3
const BUTTON: Vector2 = Vector2(190, 52)
## 定稿帧 11 的占位色：柚木、杉木、山毛榉、橡木、铜皮、铁皮。
const SWATCHES: Array[Color] = [
	Color("9a6036"),
	Color("c8925f"),
	Color("c08a5c"),
	Color("6b4a2a"),
	Color("c06e42"),
	Color("6e7078")
]
## 卡片与外框同系的羊皮纸色，只比外框亮一档、靠细边与阴影分层（主导 11-16；取样定稿帧 11：外框 #c3a574、卡 #ccaf7e）。
const CARD_FILL: Color = Color("d4b98b")
const CARD_EDGE: Color = Color("9a7a4c")
const GOLD: Color = Color("d4a531")
const SWATCH_EDGE: Color = Color("4a3320")

var _spec: MaterialPickSpec
var _art: ArtResolver
var _cards: Array[Button] = []
var _pick: Button
var _back: Button
var _compare: Label
var _current: int = 0
var _armed: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiScale.listen(_rebuild)
	hide()


func present(menu: MenuSpec) -> bool:
	if not menu is MaterialPickSpec or HdMenuLayout.art == null:
		return false
	_spec = menu as MaterialPickSpec
	_art = HdMenuLayout.art
	_current = 0
	for index: int in menu.options.size():
		if menu.options[index].value == menu.initial_focus and menu.options[index].enabled:
			_current = index
			break
	show()
	_rebuild()
	return true


func covers_dialogue() -> bool:
	return true


func hides_dialogue() -> bool:
	return true


func spec() -> MaterialPickSpec:
	return _spec


func cards() -> Array[Button]:
	return _cards


func current() -> int:
	return _current


func pick_button() -> Button:
	return _pick


func back_button() -> Button:
	return _back


func compare_text() -> String:
	return _compare.text if is_instance_valid(_compare) else ""


## ←→ 换材料（到头绕回），↑↓ 按行换、最后一行再往下到按钮；确认键在卡上即选定。
func handle_input(event: InputEvent) -> bool:
	if _cards.is_empty():
		return false
	var focused: Control = get_viewport().gui_get_focus_owner()
	var on_buttons: bool = focused == _pick or focused == _back
	for action: StringName in [&"app_left", &"app_right"]:
		if GameInputActions.pressed(event, action, true):
			var step: int = -1 if action == &"app_left" else 1
			if on_buttons:
				(_back if focused == _pick else _pick).grab_focus()
			else:
				_focus(posmod(_current + step, _cards.size()))
			return true
	if GameInputActions.pressed(event, &"app_down", true):
		if not on_buttons:
			if _current + COLUMNS < _cards.size():
				_focus(_current + COLUMNS)
			else:
				_pick.grab_focus()
		return true
	if GameInputActions.pressed(event, &"app_up", true):
		if on_buttons:
			_focus(_current)
		elif _current >= COLUMNS:
			_focus(_current - COLUMNS)
		return true
	if GameInputActions.pressed(event, &"app_confirm") and not event is InputEventMouseButton:
		if focused == _back:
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
	_cards.clear()
	var bench: PanelContainer = HdWorkbench.build(self, _art, host.label(_spec.title), k)
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override(&"separation", roundi(36 * k))
	bench.add_child(body)
	body.add_child(_ship_card(k))
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", roundi(20 * k))
	body.add_child(right)
	var heading: Label = HdWidgets.line(
		right, host.label(TextRef.ui("shipyard.material.heading")), 30, ParchmentSkin.INK, k, true
	)
	heading.name = "Heading"
	var grid: GridContainer = GridContainer.new()
	grid.name = "Materials"
	grid.columns = COLUMNS
	grid.add_theme_constant_override(&"h_separation", roundi(24 * k))
	grid.add_theme_constant_override(&"v_separation", roundi(24 * k))
	right.add_child(grid)
	for index: int in _spec.options.size():
		var card: Button = _material_card(index, k)
		grid.add_child(card)
		_cards.append(card)
	_compare = HdWidgets.line(right, "", 28, ParchmentSkin.INK, k, true)
	_compare.name = "Compare"
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(spacer)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override(&"separation", roundi(20 * k))
	right.add_child(buttons)
	_pick = HdWidgets.button(
		buttons, _art, host.label(TextRef.ui("shipyard.material.pick")), &"primary", k, BUTTON
	)
	_pick.name = "Pick"
	MenuFocus.follow_pointer(_pick)
	_pick.pressed.connect(_submit)
	_back = HdWidgets.button(
		buttons, _art, host.label(TextRef.ui("common.back")), &"quiet", k, BUTTON
	)
	_back.name = "Back"
	MenuFocus.follow_pointer(_back)
	_back.pressed.connect(func() -> void: host.cancel())
	HdWorkbench.place(self, PANEL, k)
	_focus(clampi(_current, 0, maxi(0, _cards.size() - 1)))


func _ship_card(k: float) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.name = "ShipCard"
	card.custom_minimum_size = SHIP_CARD * k
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override(&"panel", _card_box(false, k))
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", roundi(18 * k))
	card.add_child(column)
	var name_label: Label = HdWidgets.line(
		column,
		host.label(_spec.ship_name) if _spec.ship_name != null else "",
		36,
		ParchmentSkin.INK,
		k,
		true
	)
	name_label.name = "ShipName"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var picture: TextureRect = TextureRect.new()
	picture.name = "Picture"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = ShipArt.picture(_art, _spec.ship_type)
	ShipArt.fit(picture, PICTURE * k)
	column.add_child(picture)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)
	var grid: GridContainer = GridContainer.new()
	grid.name = "Stats"
	grid.columns = 2
	grid.add_theme_constant_override(&"v_separation", roundi(14 * k))
	column.add_child(grid)
	var stats: Array[Array] = [
		["shipyard.detail_cargo", TextRef.ui("shipyard.detail_number", [_spec.cargo])],
		[
			"shipyard.detail_crew",
			TextRef.ui("shipyard.detail_crew_range", [_spec.crew_min, _spec.crew_max])
		],
		["shipyard.detail_cannons", TextRef.ui("shipyard.detail_number", [_spec.cannons])],
	]
	for stat: Array in stats:
		var caption: Label = HdWidgets.line(
			grid, host.label(TextRef.ui(str(stat[0]))), 26, ParchmentSkin.MUTED, k
		)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value_ref: TextRef = stat[1]
		var value: Label = HdWidgets.line(
			grid, host.label(value_ref), 28, ParchmentSkin.INK, k, true
		)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return card


func _material_card(index: int, k: float) -> Button:
	var card: Button = Button.new()
	card.name = "Material%d" % index
	card.focus_mode = Control.FOCUS_ALL
	card.custom_minimum_size = MATERIAL_CARD * k
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_card(card, index == _current, k)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override(&"separation", roundi(4 * k))
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(column)
	var holder: CenterContainer = CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(holder)
	holder.add_child(_swatch(_spec.options[index].value, k))
	var title: Label = HdWidgets.line(
		column, host.label(_spec.options[index].label), 28, ParchmentSkin.INK, k, true
	)
	title.name = "Name"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var price: int = _spec.prices[index] if index < _spec.prices.size() else 0
	var durability: int = _spec.durabilities[index] if index < _spec.durabilities.size() else 0
	var cost: Label = HdWidgets.line(
		column, host.label(TextRef.ui("shipyard.material.price", [price])), 22, ParchmentSkin.INK, k
	)
	cost.name = "Price"
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sturdy: Label = HdWidgets.line(
		column,
		host.label(TextRef.ui("shipyard.material.durability", [durability])),
		22,
		ParchmentSkin.MUTED,
		k
	)
	sturdy.name = "Durability"
	sturdy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.focus_entered.connect(_on_card_focus.bind(index))
	# 点击先锁定并展示比较结果，再点同一张卡或点“选定”按钮才提交。
	card.pressed.connect(
		func() -> void:
			if _armed == index:
				_submit()
			else:
				_focus(index)
	)
	return card


func _swatch(material: int, k: float) -> Control:
	var key: String = (
		"shipyard.material." + MATERIAL_KEYS[material]
		if material >= 0 and material < MATERIAL_KEYS.size()
		else ""
	)
	if not key.is_empty() and HdWidgets.has_cut(_art, key):
		var picture: TextureRect = TextureRect.new()
		picture.name = "Swatch"
		picture.texture = UiSkinHd.texture(_art, key)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = SWATCH * k
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_outline(picture, k)
		return picture
	var block: ColorRect = ColorRect.new()
	block.name = "Swatch"
	block.color = SWATCHES[posmod(material, SWATCHES.size())]
	block.custom_minimum_size = SWATCH * k
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outline(block, k)
	return block


## 主导 11-16：浅色材料（山毛榉、杉木）会融进卡面，小图一律描深褐细边、内压一圈淡阴影。
static func _outline(target: Control, k: float) -> void:
	var edge: Panel = Panel.new()
	edge.name = "Outline"
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = SWATCH_EDGE
	box.set_border_width_all(maxi(1, roundi(2 * k)))
	edge.add_theme_stylebox_override(&"panel", box)
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	target.add_child(edge)
	var inner: Panel = Panel.new()
	inner.name = "InnerShade"
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade: StyleBoxFlat = StyleBoxFlat.new()
	shade.draw_center = false
	shade.border_color = Color(SWATCH_EDGE, 0.35)
	shade.set_border_width_all(maxi(1, roundi(4 * k)))
	inner.add_theme_stylebox_override(&"panel", shade)
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	var inset: float = maxf(1.0, roundf(2 * k))
	inner.offset_left = inset
	inner.offset_top = inset
	inner.offset_right = -inset
	inner.offset_bottom = -inset
	target.add_child(inner)


func _card_box(chosen: bool, k: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = CARD_FILL
	box.border_color = GOLD if chosen else CARD_EDGE
	box.set_border_width_all(maxi(1, roundi((4 if chosen else 2) * k)))
	box.shadow_color = Color(0, 0, 0, 0.25)
	box.shadow_size = maxi(1, roundi(4 * k))
	box.shadow_offset = Vector2(2, 3) * k
	box.set_content_margin_all(24 * k)
	return box


func _card_hover_box(k: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = _card_box(false, k)
	box.bg_color = CARD_FILL.lightened(0.06)
	box.border_color = Color(GOLD, 0.65)
	return box


func _style_card(card: Button, chosen: bool, k: float) -> void:
	var base: StyleBoxFlat = _card_box(chosen, k)
	for state: StringName in [&"normal", &"pressed", &"disabled"]:
		card.add_theme_stylebox_override(state, base)
	card.add_theme_stylebox_override(&"hover", base if chosen else _card_hover_box(k))
	for state: StringName in [&"focus", &"hover_pressed"]:
		card.add_theme_stylebox_override(state, _card_box(true, k))


func _paint_cards() -> void:
	var k: float = _k()
	for index: int in _cards.size():
		if is_instance_valid(_cards[index]):
			_style_card(_cards[index], index == _current, k)


func _focus(index: int) -> void:
	if index < 0 or index >= _cards.size():
		return
	_armed = index
	_cards[index].grab_focus()
	_on_card_focus(index)


func _on_card_focus(index: int) -> void:
	_current = index
	_paint_cards()
	_compare.text = _comparison(index)


## “比柚木：造价 ▲ 2,400　耐久 ▲ 15”；第一种自己不比。
func _comparison(index: int) -> String:
	if index <= 0 or index >= _spec.prices.size() or _spec.durabilities.size() <= index:
		return ""
	var price: int = _spec.prices[index] - _spec.prices[0]
	var durability: int = _spec.durabilities[index] - _spec.durabilities[0]
	return host.label(
		TextRef.ui(
			"shipyard.material.compare",
			[host.label(_spec.options[0].label), _delta(price), _delta(durability)]
		)
	)


static func _delta(amount: int) -> String:
	if amount == 0:
		return "±0"
	return ("▲ " if amount > 0 else "▼ ") + FacilityView.money_caption(absi(amount))


func _submit() -> void:
	if visible and _current >= 0 and _current < _spec.options.size():
		host.submit(Choice.answer(_spec.options[_current].value))
