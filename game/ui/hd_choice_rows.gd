# 选择菜单的版式、图像和分列文字。
class_name HdChoiceRows
extends RefCounted

const SHIPS: Array[StringName] = [
	&"fleet.information.ships",
	&"combat.information.ships",
	&"world.repair.ship",
	&"city.sidebar.crew_ratio.ship"
]
const PEOPLE: Array[StringName] = [
	&"fleet.information.people", &"combat.information.people", &"item.measure.person"
]
const TARGETS: Array[StringName] = [
	&"sea.attack.target", &"voyage.negotiate.target", &"voyage.scout.fleet"
]
const FLAGS: Array[StringName] = [&"guild.country", &"pub.investigation.nation"]
const SCRAP: StringName = &"city.sidebar.scrap.ship"
const EQUIP: StringName = &"fleet.cannon"
const REST: StringName = &"lodge.rest_until"
const REPAIR: StringName = &"world.repair.component"
const ICONS: Dictionary[StringName, Array] = {
	&"app.sea_options": ["verb.settings", "verb.save", "verb.load", "verb.quit"],
	&"combat.information":
	[
		"info.fleet",
		"info.people",
		"info.ships",
		"sea.formation",
		"personnel.captain",
		"sea.scout",
		"battle.orders"
	],
	&"pub.person.action": ["verb.treat", "verb.gossip", "verb.hire"],
	&"lodge.person.action": ["verb.meet", "verb.hire"],
	&"world.collector": ["verb.job", "info.discoveries", "verb.gossip"],
	&"world.cartographer": ["verb.job", "facility.scholar", "info.sea_chart", "info.port_map"],
	&"pub.investigation.class": ["info.fleet", "info.cargo", "sea.battle"],
	REPAIR: ["verb.repair", "sail.delegate", "verb.sail"]
}
const HEADINGS: Dictionary[StringName, String] = {
	&"combat.information": "choice.battle",
	&"pub.investigation.class": "choice.kind",
	&"world.collector": "choice.collector",
	&"world.cartographer": "choice.cartographer",
	EQUIP: "fleet.cannon_head_type",
	REPAIR: "choice.repair"
}

var art: ArtResolver
var k: float
var width: float
var row_height: float
var _host: GameUi
var _menu: MenuSpec
var _person_for: Callable
var _story: bool
var _answer_lines: int = 2
var _preview: Dictionary
var _compact: bool


func _init(host: GameUi, menu: MenuSpec, lookup: Callable, safe: Rect2) -> void:
	_host = host
	_menu = menu
	_person_for = lookup
	art = HdMenuLayout.art
	k = UiScale.factor / 1.5
	_compact = safe.size.y < 900 * k
	_story = menu.id == &"story.choice" or menu.context.get("script_choice", false)
	if menu.context.has("ship_uid"):
		var uid: int = menu.context["ship_uid"]
		_preview = _summary(uid)
	var design: float = 610
	if roster() or menu.id in [REPAIR, EQUIP]:
		design = 1296
	elif menu.id == REST or _story:
		design = 980
	elif menu.id in [&"pub.person.action", &"lodge.person.action"]:
		design = 850
	width = minf(safe.size.x - 48 * k, design * k)
	if HdMenuLayout.bottom_align and roster() and HdMenuLayout.anchor.has_area():
		var available: float = safe.size.x - (1920 - HdMenuLayout.anchor.position.x + 32) * k
		width = minf(width, maxf(500 * k, available))
	var height: float = 62 if _compact else 76
	if roster():
		height = 80 if _compact else 126
	elif menu.id == REPAIR:
		height = 92
	elif menu.id == REST:
		height = 78 if _compact else 86
	row_height = maxf(ceilf(height * k), 44 * UiScale.device_factor)
	if _story:
		_measure_answers()


## 给长回答留出整行高度；同页等高，框扣和焦点始终以整行为单位移动。
func _measure_answers() -> void:
	var font: Font = UiSkinHd.font()
	var size: int = TextFit.font_size(30, k)
	var inner: float = width - (72 + HdListRow.LEAD + HdListRow.GAP) * k
	for option: MenuOption in _menu.options:
		var text: String = _host.label(option.label)
		var measured: Vector2 = font.get_multiline_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, inner, size
		)
		var lines: int = ceili(measured.y / font.get_height(size))
		_answer_lines = clampi(maxi(_answer_lines, lines), 2, 5)
	row_height = maxf(row_height, ceilf((_answer_lines * 46 + 16) * k))


static func accepts(menu: MenuSpec) -> bool:
	if menu is TableMenuSpec or menu is PickListSpec or menu.options.is_empty():
		return false
	if menu.id == SCRAP:
		# 港内已有带预览卡的船表，保留 A2 09 的表头及警告。
		return not HdMenuLayout.bottom_align
	if menu.id == EQUIP:
		return menu.context.has("ship_uid")
	return (
		menu.id in SHIPS
		or menu.id in PEOPLE
		or menu.id in TARGETS
		or menu.id in FLAGS
		or menu.id in ICONS
		or menu.id in [REST, &"story.choice"]
		or menu.context.get("script_choice", false)
	)


func roster() -> bool:
	return _menu.id in SHIPS or _menu.id in PEOPLE or _menu.id in TARGETS or _menu.id == SCRAP


func wide() -> bool:
	return roster() or _menu.id in [REST, REPAIR, EQUIP]


func short_answers() -> bool:
	if not _story or _menu.options.size() != 2:
		return false
	var font: Font = UiSkinHd.font(true)
	for option: MenuOption in _menu.options:
		var text: String = _host.label(option.label)
		var size: int = TextFit.font_size(30, k)
		var measured: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		if text.contains("\n") or measured.x > 220 * k:
			return false
	return true


func _title() -> String:
	var id: StringName = _menu.id
	var key: String = HEADINGS.get(id, "")
	if id in SHIPS:
		key = "choice.ships"
	elif id in PEOPLE:
		key = "choice.people"
	elif id in TARGETS:
		key = "choice.admiral"
	elif id in FLAGS:
		key = "choice.country"
	elif _story or _menu.context.has("person_id"):
		key = "choice.story"
	if not key.is_empty():
		return _host.label(TextRef.ui(key))
	return UiSkinHd.tighten(_host.label(_menu.title)) if _menu.title != null else ""


func heading(body: VBoxContainer) -> void:
	var title: String = _title()
	if _story or _menu.context.has("person_id"):
		var head: HBoxContainer = HBoxContainer.new()
		head.add_theme_constant_override(&"separation", roundi(22 * k))
		body.add_child(head)
		var person_id: int = _menu.context.get("person_id", -1)
		var person: Person = _person(person_id)
		var text: VBoxContainer = VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.alignment = BoxContainer.ALIGNMENT_CENTER
		if person != null:
			head.add_child(_medal(person, 120 if _compact else 166))
			var name: String = _host.label(InformationText.person_name(person))
			TextFit.apply(
				HdWidgets.line(text, name, 38, ParchmentSkin.INK, k, true), TextFit.Mode.ELLIPSIS
			)
		head.add_child(text)
		# 脚本 C9 的 title 是整段选项原文，不能把答案再当问题印一遍。
		if (
			_story
			and _menu.id == &"story.choice"
			and _menu.title != null
			and _menu.title.id != &"ui:menu.story.choice"
		):
			title = _host.label(_menu.title)
		var prompt: Label = HdWidgets.line(text, title, 30, ParchmentSkin.INK, k)
		TextFit.apply(prompt, TextFit.Mode.WRAP)
		HdWidgets.rule(body, art, k)
	elif not title.is_empty():
		var bar: PanelContainer = HdWidgets.title(body, art, title, k)
		bar.custom_minimum_size = Vector2(434, 74) * k
		if HdWidgets.has_cut(art, "panel.title_scroll"):
			bar.add_theme_stylebox_override(&"panel", HdPaper.scroll(art, k))
	if _menu.id == SCRAP:
		var risk: Label = HdWidgets.line(
			body, _host.label(TextRef.ui("fleet.scrap_footer")), 26, ParchmentSkin.MUTED, k
		)
		risk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		TextFit.apply(risk, TextFit.Mode.WRAP)


func preview(parent: HBoxContainer) -> void:
	if _preview.is_empty():
		return
	var side: float = (306 if _menu.id == EQUIP else 454) * k
	if _compact:
		side *= 0.78
	var left: VBoxContainer = VBoxContainer.new()
	left.name = "SelectedShip"
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override(&"separation", roundi(14 * k))
	left.add_child(_picture(_card(_preview), Vector2(side, side * 0.56)))
	var name: Label = HdWidgets.line(
		left, str(_preview.get("name", "")), 32, ParchmentSkin.INK, k, true
	)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	TextFit.apply(name, TextFit.Mode.ELLIPSIS)
	parent.add_child(left)


func make_row(option: MenuOption) -> HdListRow:
	var id: StringName = _menu.id
	var label: String = UiSkinHd.tighten(_host.label(option.label))
	var note: String = _host.label(option.note) if option.note != null else ""
	var value: int = option.value
	var timed: bool = id == REST and value >= 0 and value < LodgeRestUntilFlow.TARGETS.size()
	if timed:
		label = _host.label(TextRef.ui("choice." + LodgeRestUntilFlow.LABELS[value]))
		note = "%02d:00" % (LodgeRestUntilFlow.TARGETS[value] / 3 % 24)
	elif (roster() or id == REPAIR) and id != SCRAP:
		note = "›"
	var row: HdListRow = HdListRow.make(art, label, k, note)
	if timed and row._trail != null:
		ParchmentSkin.text(row._trail, ParchmentSkin.INK, TextFit.font_size(34, k), true)
	row.custom_minimum_size.y = row_height
	var box: HBoxContainer = row._name.get_parent() as HBoxContainer
	box.add_theme_constant_override(&"separation", roundi((28 if roster() else 16) * k))
	ParchmentSkin.text(row._name, ParchmentSkin.INK, TextFit.font_size(34 if roster() else 30, k))
	if _story:
		TextFit.apply(row._name, TextFit.Mode.WRAP)
		row._name.max_lines_visible = _answer_lines
		row._name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.tooltip_text = label
	var leading: Control = _image(value)
	if leading != null:
		leading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		leading.modulate.a = 1.0 if option.enabled else 0.46
		box.add_child(leading)
		box.move_child(leading, 0)
	if timed and not option.enabled:
		var past: Label = HdWidgets.line(
			box, _host.label(TextRef.ui("choice.past")), 26, ParchmentSkin.OFF, k
		)
		past.custom_minimum_size.x = 150 * k
		box.move_child(past, row._trail.get_index())
	if id in [SCRAP, EQUIP]:
		_columns(box, option)
	return row


func table_header(parent: Control) -> void:
	if _menu.id not in [SCRAP, EQUIP]:
		return
	var holder: MarginContainer = MarginContainer.new()
	holder.add_theme_constant_override(&"margin_left", roundi(HdListRow.LEAD * k))
	holder.add_theme_constant_override(&"margin_right", roundi(HdListRow.GAP * k))
	parent.add_child(holder)
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override(&"separation", roundi((28 if roster() else 16) * k))
	holder.add_child(box)
	var keys: Array = HdRowCells.HEADERS[String(_menu.id)]
	var name: Label = HdWidgets.line(
		box, _host.label(TextRef.ui(str(keys[0]))), 26, ParchmentSkin.MUTED, k, true
	)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns(box, null)
	HdWidgets.rule(parent, art, k)


func _columns(box: HBoxContainer, option: MenuOption) -> void:
	var keys: Array = HdRowCells.HEADERS[String(_menu.id)]
	var holder: HBoxContainer = HBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_constant_override(&"separation", roundi(5 * k))
	box.add_child(holder)
	if option != null and option.note != null:
		box.move_child(holder, 2)
	var prices: Dictionary = _menu.context.get("unit_prices", {})
	var widths: Array = [160, 140, 90] if _menu.id == SCRAP else [72, 30, 66, 72, 30, 66, 72, 112]
	for i: int in widths.size():
		var ink: Color = ParchmentSkin.MUTED if option == null else ParchmentSkin.INK
		var caption: String = ""
		if option == null:
			var key: String = keys[i + 1] if i + 1 < keys.size() else "market.header.price"
			caption = _host.label(TextRef.ui(key)) if not key.is_empty() else ""
		elif i < option.cells.size():
			caption = _host.label(option.cells[i])
			ink = (
				HdRowCells.TINTS.get(option.cells[i].id, ink)
				if option.enabled
				else ParchmentSkin.OFF
			)
		elif _menu.id == EQUIP and i == 7 and prices.has(option.value):
			caption = str(prices[option.value])
		var field: Label = HdWidgets.line(holder, caption, 24, ink, k, option == null)
		field.custom_minimum_size.x = widths[i] * k
		field.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		TextFit.apply(field, TextFit.Mode.ELLIPSIS)
	if _menu.id == SCRAP and (option == null or option.note == null):
		var spare: Control = Control.new()
		spare.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spare.custom_minimum_size.x = 224 * k
		box.add_child(spare)
	elif _menu.id == SCRAP:
		var note: Label = box.get_child(-1) as Label
		note.custom_minimum_size.x = 224 * k


func _image(value: int) -> Control:
	var id: StringName = _menu.id
	if id in PEOPLE or id in TARGETS:
		var ids: Dictionary = _menu.context.get("portrait_ids", {})
		var person_id: int = value if id in PEOPLE else ids.get(value, -1)
		return _medal(_person(person_id), row_height / k - 2)
	if id in SHIPS or id == SCRAP:
		var ships: Dictionary = _menu.context.get("ship_uids", {})
		var uid: int = ships.get(value, -1) if id == &"combat.information.ships" else value
		return _picture(_card(_summary(uid)), Vector2(1.88, 1) * (row_height - 14 * k))
	if id in FLAGS:
		var flag: String = (
			EncounterSummary.FLAGS[value]
			if value >= 0 and value < EncounterSummary.FLAGS.size()
			else "unknown"
		)
		var key: String = "flag." + flag
		return _picture(
			UiSkinHd.texture(art, key) if HdWidgets.has_cut(art, key) else null, Vector2(82, 60) * k
		)
	if id == REST:
		var region: int = maxi(_host.facility_view.region, 0)
		var base: StringName = FacilityView.background_key(&"harbor", region)
		var time: StringName = &"dusk" if value == 0 else &"night"
		var scene: StringName = FacilityView.background_variant(art, base, &"", time)
		var texture: Texture2D = (
			art.resolve(scene, &"shared") as Texture2D if FacilityView.indexed(art, scene) else null
		)
		return _picture(texture, Vector2(170, minf(74, row_height / k - 6)) * k)
	if id in ICONS:
		var keys: Array = ICONS[id]
		var icon: String = keys[value] if value >= 0 and value < keys.size() else ""
		if id == &"app.sea_options" and value == -1:
			icon = "sail.options"
		return _picture(UiSkinHd.icon(art, icon), Vector2.ONE * 52 * k)
	return null


func _person(id: int) -> Person:
	return _person_for.call(id) if id >= 0 and _person_for.is_valid() else null


func _summary(uid: int) -> Dictionary:
	if uid < 0 or not HdSubPanel.ship_summary.is_valid():
		return {}
	return HdSubPanel.ship_summary.call(uid, _menu.id)


func _card(summary: Dictionary) -> Texture2D:
	var type_id: int = summary.get("type_id", -1)
	if type_id < 0:
		return UiSkinHd.icon(art, "info.ships")
	var key: StringName = StringName("original:ship_type:%d:card" % type_id)
	if FacilityView.indexed(art, key):
		return art.resolve(key, &"shared") as Texture2D
	return ShipArt.thumbnail(art, type_id)


func _medal(person: Person, side: float) -> Control:
	var face: Texture2D
	if person != null:
		var id: StringName = PortraitIds.person(person, PortraitIds.nation(person, Callable()))
		face = DialogMedallion.face_for(art, id)
	if face == null:
		return _picture(UiSkinHd.icon(art, "info.people"), Vector2.ONE * side * k)
	var medal: DialogMedallion = DialogMedallion.new()
	medal.set_art(art)
	medal.show_face(face)
	var scale: float = side * k / DialogMedallion.CANVAS.size.x
	medal.place(-DialogMedallion.CANVAS.position * scale, scale)
	medal.custom_minimum_size = Vector2.ONE * side * k
	return medal


func _picture(texture: Texture2D, dimensions: Vector2) -> TextureRect:
	var image: TextureRect = TextureRect.new()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.custom_minimum_size = dimensions
	image.texture = texture
	return image
