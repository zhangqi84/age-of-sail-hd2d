# 情报查询的右页。只传名单上已知的身份，正文和说话人只读本次确认产生的面板。
class_name HdLedgerDetail
extends RefCounted

var scroll: ScrollContainer
var _host: GameUi
var _art: ArtResolver
var _k: float
var _parent: Control
var _area: Vector2


func _init(ui: GameUi, parent: Control, k: float) -> void:
	_host = ui
	_art = HdMenuLayout.art
	_k = k
	_parent = parent
	_area = parent.size / k


func discovery(option: MenuOption, panel: InfoPanelSpec, action: String) -> void:
	var id: int = option.value
	var image: Texture2D = HdLandmarkReveal.picture_for(_art, id)
	var wide: bool = image != null
	if image == null:
		image = square(_art, id)
	var height: float = minf(405.0, _area.y - 288.0)
	var title: String = _host.label(option.label)
	var text: String = ""
	if panel != null and panel.discovery_id == id:
		title = _host.label(panel.title)
		text = _body(panel)
	if image == null:
		var missing: String = _host.label(TextRef.ui("world.discovery_image_unbound"))
		text = missing + "\n" + text
		height = 0
	else:
		var box: Rect2 = Rect2(0, 0, _area.x, height)
		var picture: TextureRect = icon(_parent, image, box, _k)
		picture.name = "Discovery"
		# 方图保留全幅，名胜宽图按画框居中裁。
		if wide:
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			picture.clip_contents = true
		var seal: Rect2 = Rect2(_area.x - 122, height - 54, 104, 104)
		icon(_parent, UiSkinHd.texture(_art, "notice.seal.report"), seal, _k)
	var top: float = height + 22
	line(_parent, title, Rect2(0, top, _area.x - 90, 68), 42, _k, true)
	_rule(top + 78)
	if panel != null or image == null:
		_paragraph(text, Rect2(0, top + 98, _area.x, _area.y - top - 98), 28)
	else:
		var button: Button = HdWidgets.button(
			_parent, _art, _host.label(TextRef.ui(action)), &"primary", _k, Vector2(174, 64)
		)
		button.name = "Read"
		button.disabled = not option.enabled
		button.focus_mode = Control.FOCUS_NONE
		button.position = Vector2(0, top + 102) * _k
		button.pressed.connect(_host.submit.bind(Choice.answer(id)))


func advice(name: TextRef, id: int, panel: InfoPanelSpec) -> void:
	var compass: TextureRect = icon(
		_parent,
		UiSkinHd.texture(_art, "chart.compass_rose"),
		Rect2(_area.x - 250, _area.y - 278, 250, 250),
		_k
	)
	compass.modulate.a = 0.13
	var wave: TextureRect = icon(
		_parent,
		UiSkinHd.texture(_art, "chart.decor.wave_long"),
		Rect2(44, _area.y - 93, _area.x * 0.56, 80),
		_k
	)
	wave.modulate.a = 0.4
	var mid: float = _area.y * 0.42
	var goods: Texture2D = UiSkinHd.goods_icon(_art, id)
	_rule(mid)
	if panel == null:
		var edge: float = minf(142, mid * 0.7)
		icon(_parent, goods, Rect2(24, (mid - edge) * 0.5, edge, edge), _k)
		line(
			_parent,
			_host.label(name),
			Rect2(edge + 64, mid * 0.5 - 32, _area.x - edge - 70, 64),
			44,
			_k,
			true
		)
		var tip: String = _host.label(TextRef.ui("ledger.ask"))
		line(
			_parent, tip, Rect2(24, mid + 34, _area.x - 48, 70), 32, _k, false, ParchmentSkin.MUTED
		)
		return
	var speaker: Person = panel.person
	var key: StringName = PortraitIds.person(speaker, PortraitIds.nation(speaker, Callable()))
	var medal: DialogMedallion = DialogMedallion.new()
	_parent.add_child(medal)
	medal.set_art(_art)
	medal.show_face(DialogMedallion.face_for(_art, key))
	var scale: float = minf(mid * 0.94, 252.0) / DialogMedallion.CANVAS.size.x
	var origin: Vector2 = Vector2(12, (mid - DialogMedallion.CANVAS.size.y * scale) * 0.5)
	medal.place((origin - DialogMedallion.CANVAS.position * scale) * _k, scale * _k)
	var left: float = 24.0 + (medal.size.x / _k if medal.visible else 0.0)
	line(
		_parent,
		_host.label(panel.title),
		Rect2(left, mid * 0.5 - 68, _area.x - left, 70),
		42,
		_k,
		true
	)
	var subject: String = _host.label(TextRef.ui("ledger.about", [name]))
	line(
		_parent,
		subject,
		Rect2(left, mid * 0.5 + 8, _area.x - left, 52),
		30,
		_k,
		false,
		ParchmentSkin.MUTED
	)
	var y: float = mid + minf(66, _area.y * 0.08)
	icon(_parent, goods, Rect2(12, y, 108, 108), _k)
	_paragraph(_body(panel), Rect2(154, y, _area.x - 154, _area.y - y - 46), 35)


## 海上随身物。装备状态、等级、禁用及其理由全由流程投影，界面只排版。
func item(bag: ItemMenuSpec, index: int, actions: ItemMenuSpec) -> void:
	var height: float = minf(390, _area.y - 288)
	var box: Rect2 = Rect2((_area.x - height) / 2, 0, height, height)
	var rose: TextureRect = icon(_parent, UiSkinHd.texture(_art, "chart.compass_rose"), box, _k)
	rose.modulate.a = 0.15
	if bag.options.is_empty():
		var message: String = _host.label(
			bag.empty_text if bag.empty_text != null else TextRef.ui("item.none")
		)
		_center(message, height + 24, 38)
		return
	var meta: Dictionary = bag.row_metadata[index] if index < bag.row_metadata.size() else {}
	var picture: Texture2D = ItemBagView.picture_for(_art, meta, true)
	if picture == null:
		picture = ItemBagView.picture_for(_art, meta, false)
	icon(_parent, picture, box.grow(-height * 0.08), _k).name = "BigCard"
	_center(_host.label(bag.options[index].label), height, 40)
	var texts: PackedStringArray = []
	var description: String = _host.item_bag._description(meta)
	if index < bag.cells.size():
		var cells: Array = bag.cells[index]
		for column: int in range(1, cells.size()):
			var cell: TextRef = cells[column]
			if cell != null and not _host.label(cell).is_empty():
				texts.append(_host.label(cell).strip_edges())
	if actions != null:
		for field: Dictionary in actions.fields:
			var key: TextRef = field.get("label")
			var value: TextRef = field.get("value")
			if key == null or value == null:
				continue
			if key.id == &"ui:item.grade":
				texts.append(_host.label(value).strip_edges())
			elif key.id == &"ui:item.description" and description.is_empty():
				description = _host.label(value).strip_edges()
	if not description.is_empty():
		texts.append(description)
	var bottom: float = _area.y - 110 if actions != null else _area.y
	var region: Rect2 = Rect2(0, height + 70, _area.x, bottom - height - 70)
	_paragraph("　".join(texts), region, 28)
	var label: Label = scroll.get_node(^"Description") as Label
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", ParchmentSkin.MUTED)
	if actions == null:
		return
	_rule(_area.y - 98)
	var reasons: PackedStringArray = []
	for option: MenuOption in actions.options:
		if not option.enabled:
			for hint: TextRef in option.hint:
				reasons.append(_host.label(hint).strip_edges())
	if not reasons.is_empty():
		var reason: Label = _center("　".join(reasons), _area.y - 24, 24)
		reason.name = "DisabledReason"
		reason.size.y = 38 * _k


func _center(text: String, y: float, font: int) -> Label:
	var label: Label = line(_parent, text, Rect2(0, y, _area.x, 62), font, _k, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func action_button(option: MenuOption, index: int, count: int) -> Button:
	var button: Button = HdWidgets.button(
		_parent, _art, _host.label(option.label).strip_edges(), &"secondary", _k, Vector2(184, 60)
	)
	button.name = "Action_%d" % option.value
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not option.enabled
	button.position = Vector2((_area.x - (count * 216 - 32)) / 2 + index * 216, _area.y - 86) * _k
	return button


func _rule(y: float) -> void:
	var rule: Control = HdWidgets.rule(_parent, _art, _k)
	rule.position.y = y * _k
	rule.size.x = _area.x * _k


func _body(panel: InfoPanelSpec) -> String:
	var parts: PackedStringArray = []
	for row: Dictionary in panel.fields:
		var value: TextRef = row.get("value")
		if value != null:
			parts.append(_host.label(value).replace("\n", "").strip_edges())
	return "\n".join(parts)


func _paragraph(text: String, box: Rect2, font: int) -> void:
	scroll = ScrollContainer.new()
	scroll.name = "DetailScroll"
	scroll.position = box.position * _k
	scroll.size = box.size * _k
	_parent.add_child(scroll)
	RivetScroll.attach(scroll, _art).outset = 14 * _k
	var label: Label = HdWidgets.line(scroll, text, font, ParchmentSkin.INK, _k)
	label.name = "Description"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_constant_override(&"line_spacing", roundi(6 * _k))
	TextFit.apply(label, TextFit.Mode.WRAP)


static func square(art: ArtResolver, id: int) -> Texture2D:
	var key: StringName = StringName("discovery:%d" % id)
	return art.resolve(key, &"shared") as Texture2D if FacilityView.indexed(art, key) else null


static func icon(parent: Control, texture: Texture2D, rect: Rect2, k: float) -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = texture
	picture.position = rect.position * k
	picture.size = rect.size * k
	parent.add_child(picture)
	return picture


static func line(
	parent: Control,
	text: String,
	rect: Rect2,
	font: int,
	k: float,
	bold: bool = false,
	color: Color = ParchmentSkin.INK
) -> Label:
	var label: Label = HdWidgets.line(parent, text.strip_edges(), font, color, k, bold)
	TextFit.apply(label, TextFit.Mode.SHRINK)
	label.position = rect.position * k
	label.size = rect.size * k
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
