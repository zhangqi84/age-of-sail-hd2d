# 情报的只读分页。保留原投影 TextRef 和参数，按字段键布局，不从译文中猜数字。
class_name HdDossierPages
extends HdArchiveSheet

const FLEET: StringName = &"fleet.information.fleet"
const COMBAT_FLEET: StringName = &"combat.information.fleet"
const CARGO: StringName = &"fleet.information.cargo"
const OPERATIONS: StringName = &"combat.information.operations"
const PEOPLE: Array[StringName] = [
	&"sea.attack.person", &"combat.information.admiral", &"combat.information.person"
]
const SHIP: StringName = &"combat.information.ship"
const METRICS: Array[String] = ["tacking", "crew", "power", "guns", "durability", "strength"]
const ICONS: Array[String] = [
	"sail.delegate",
	"status.crew",
	"command.sail",
	"status.cannon",
	"status.durability",
	"log.battle"
]
var page_count: int = 1
var _view: InfoDossierView
var _page: int
var _spec: InfoPanelSpec
var _fields: Dictionary[StringName, Array] = {}


static func accepts(menu: MenuSpec) -> bool:
	if menu is TableMenuSpec:
		return menu.id == OPERATIONS
	return (
		menu is InfoPanelSpec
		and (
			menu.id in [FLEET, COMBAT_FLEET, CARGO, SHIP, InfoDossierView.LORD] or menu.id in PEOPLE
		)
	)


func build(view: InfoDossierView, menu: MenuSpec, index: int) -> void:
	_view = view
	host = view.host
	_page = index
	if menu is TableMenuSpec:
		_operations(menu as TableMenuSpec)
		return
	_spec = menu as InfoPanelSpec
	for field: Dictionary in _spec.fields:
		var key: StringName = field.get("key", &"")
		if not _fields.has(key):
			_fields[key] = []
		_fields[key].append(field)
	# 海战无完整投影时只收到名称，保留原有可见范围，不绘制空的等级和数值栏。
	if _fields.size() == 1 and _fields.has(&"name"):
		var key: String = "archive.other" if menu.id == COMBAT_FLEET else "archive.person"
		_start(Vector2(900, 390), word("archive.ship" if menu.id == SHIP else key))
		badge("chart.compass_rose", Rect2(78, 92, 144, 144))
		line(_title(), Rect2(257, 115, 570, 90), 42, true)
		return
	match menu.id:
		FLEET, COMBAT_FLEET:
			_fleet()
		CARGO:
			_cargo()
		InfoDossierView.LORD:
			_lord()
		SHIP:
			_ship()
		_:
			_person()


func _start(extent: Vector2, title: String, entries: int = 0, per_page: int = 1) -> void:
	page_count = maxi(1, ceili(float(entries) / per_page))
	var actions: Dictionary = {}
	if page_count > 1:
		var turn: String = word("archive.turn")
		var close: String = word("hud.hint.close")
		actions = {
			&"keyboard": [["", "← →", turn], ["enter", "Enter", close]],
			&"controller": [["", "← →", turn], ["a", "A", close]]
		}
	setup(host, extent, title, actions)
	if page_count > 1:
		var y: float = extent.y - 98
		var prev: Button = button("◀", Rect2(64, y, 88, 64))
		var next: Button = button("▶", Rect2(278, y, 88, 64))
		prev.disabled = _page == 0
		next.disabled = _page >= page_count - 1
		prev.pressed.connect(_view.turn_page.bind(-1))
		next.pressed.connect(_view.turn_page.bind(1))
		line(
			"%d / %d" % [_page + 1, page_count],
			Rect2(154, y, 122, 64),
			29,
			true,
			HORIZONTAL_ALIGNMENT_CENTER
		)


func _title() -> String:
	return host.label(_spec.title) if _spec.title != null else ""


func _text(key: StringName) -> String:
	return _view._plain(_view._of(_fields, key)[0]) if _fields.has(key) else ""


func _args(key: StringName) -> Array:
	if not _fields.has(key):
		return []
	var ref: TextRef = _view._of(_fields, key)[0].get("value")
	return ref.args if ref != null else []


func _fleet() -> void:
	var title: String = word("archive.fleet" if _spec.id == FLEET else "archive.other")
	if _fields.has(&"empty"):
		_start(Vector2(960, 487), title)
		portrait(_spec.person, Rect2(73, 106, 212, 212))
		line(_title(), Rect2(338, 119, 560, 67), 43, true)
		line(_text(&"empty"), Rect2(338, 208, 541, 66), 32, false, HORIZONTAL_ALIGNMENT_LEFT, MUTED)
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport_rect().size)
	var small: bool = UiScale.factor / 1.5 > safe.size.y / 920.0
	var w: int = 1156 if small else 1280
	var h: int = 620 if small else 780
	_start(Vector2(w, h), title)
	var ship: Texture2D = resolved(_spec.picture)
	if ship != null:
		var frame: Rect2 = Rect2(46, 79, 345, 194) if small else Rect2(52, 100, 530, 300)
		picture(ship, frame, true).name = "Flagship"
		portrait(_spec.person, Rect2(304, 170, 125, 125) if small else Rect2(457, 267, 166, 166))
	else:
		portrait(_spec.person, Rect2(120, 80, 208, 208) if small else Rect2(153, 100, 280, 280))
	var x: int = 460 if small else 632
	var top: int = 63 if small else 100
	line(_title(), Rect2(x, top, w - x - 62, 70), 46, true)
	line(
		_text(&"admiral"),
		Rect2(x + 2, top + 69, w - x - 62, 48),
		28,
		false,
		HORIZONTAL_ALIGNMENT_LEFT,
		MUTED
	)
	if not small:
		rule(x, 240, 570)
	for j: int in 2:
		var key: StringName = &"navigation" if j == 0 else &"battle"
		var xx: int = x + j * (315 if small else 290)
		var yy: int = 192 if small else 280
		var level: Array = _args(key)
		badge("notice.seal.level_" + String(key), Rect2(xx, yy, 76, 76))
		if level.is_empty():
			line(_text(key), Rect2(xx + 82, yy, 195, 76), 29)
		else:
			line(
				word("archive.nav" if j == 0 else "archive.battle"), Rect2(xx + 84, yy, 135, 76), 29
			)
			line(str(level[0]), Rect2(xx + 215, yy, 68, 76), 42, true)
	var y: int = 295 if small else 418
	var pitch: int = 64 if small else 72
	rule(58, y, w - 116)
	var divider: ColorRect = ColorRect.new()
	divider.color = Color(ParchmentSkin.LINE, 0.45)
	put(divider, Rect2(w * 0.5, y + 25, 2, pitch * 3 - 36))
	for j: int in 3:
		var key: StringName = [&"tacking_crew", &"power_guns", &"durability_battles"][j]
		var values: Array = _args(key)
		var yy: int = y + 10 + pitch * j
		if values.size() < 2:
			line(_text(key), Rect2(72, yy, w - 144, 60))
			continue
		for column: int in 2:
			var n: int = j * 2 + column
			var xx: int = 72 if column == 0 else roundi(w * 0.5) + 30
			var metric: String = str(values[column])
			if n == 1:
				metric = word("archive.people", [values[column]])
			if n == 3:
				metric = word("archive.cannons", [values[column]])
			badge("icon." + ICONS[n], Rect2(xx, yy + 8, 52, 52))
			line(
				word("archive." + METRICS[n]),
				Rect2(xx + 68, yy, 240, 68),
				29,
				false,
				HORIZONTAL_ALIGNMENT_LEFT,
				MUTED
			)
			line(
				metric, Rect2(xx + w * 0.5 - 278, yy, 176, 68), 37, true, HORIZONTAL_ALIGNMENT_RIGHT
			)


func _cargo() -> void:
	var rows: Array = _fields.get(&"cargo", [])
	_start(Vector2(1320, 772), word("archive.cargo"), rows.size(), 5)
	picture(resolved(_spec.picture), Rect2(65, 114, 540, 304), true)
	line(_title(), Rect2(65, 444, 540, 70), 39, true, HORIZONTAL_ALIGNMENT_CENTER)
	badge("chart.decor.wave_long", Rect2(140, 540, 390, 80)).modulate.a = 0.5
	line(word("archive.goods"), Rect2(688, 97, 250, 58), 28, true, HORIZONTAL_ALIGNMENT_LEFT, MUTED)
	line(
		word("archive.count"), Rect2(1045, 97, 188, 58), 28, true, HORIZONTAL_ALIGNMENT_RIGHT, MUTED
	)
	rule(668, 159, 570)
	if rows.is_empty():
		line(
			word("archive.empty_hold"),
			Rect2(668, 300, 570, 90),
			32,
			false,
			HORIZONTAL_ALIGNMENT_CENTER,
			MUTED
		)
	for i: int in range(_page * 5, mini(rows.size(), (_page + 1) * 5)):
		var row: Dictionary = rows[i]
		var y: int = 175 + i % 5 * 87
		var value: TextRef = row["value"]
		if value.args.size() != 2:
			line(host.label(value), Rect2(685, y, 535, 72))
			continue
		var goods_id: int = row.get("goods_id", -1)
		if goods_id >= 0:
			picture(UiSkinHd.goods_icon(art, goods_id), Rect2(685, y + 4, 62, 62))
		var name_ref: TextRef = value.args[0]
		line(host.label(name_ref), Rect2(772, y, 320, 72), 32)
		line(str(value.args[1]), Rect2(1100, y, 133, 72), 36, true, HORIZONTAL_ALIGNMENT_RIGHT)


func _lord() -> void:
	var nations: Array[Dictionary] = _view._of(_fields, &"nation")
	_start(Vector2(1248, 788), _title(), nations.size(), 6)
	badge("icon.status.gold", Rect2(76, 115, 74, 74))
	line(
		word("archive.purse"), Rect2(176, 90, 355, 56), 28, false, HORIZONTAL_ALIGNMENT_LEFT, MUTED
	)
	line(_text(&"money"), Rect2(174, 142, 435, 65), 38, true)
	rule(69, 236, 490)
	var fame: Array[Dictionary] = _view._of(_fields, &"fame")
	for j: int in fame.size():
		var y: int = 274 + 114 * j
		var seal: String = ["loot", "level_battle", "fame"][mini(j, 2)]
		badge("notice.seal." + seal, Rect2(75, y, 74, 74))
		_pair(fame[j], Rect2(169, y, 390, 74))
	for i: int in range(_page * 6, mini(nations.size(), (_page + 1) * 6)):
		var y: int = 90 + 91 * (i % 6)
		if i < EncounterSummary.FLAGS.size():
			badge("flag." + EncounterSummary.FLAGS[i], Rect2(640, y + 8, 80, 55))
		_pair(nations[i], Rect2(742, y, 435, 72))


func _pair(field: Dictionary, rect: Rect2) -> void:
	var parts: PackedStringArray = _view._split(field)
	var ink: int = InfoDossierView._ink_of(field)
	var color: Color = InfoDossierView.INKS.get(ink, INK)
	var half: Vector2 = Vector2(rect.size.x * 0.5, rect.size.y)
	var caption: Label = line(
		parts[0], Rect2(rect.position, half), 30, false, HORIZONTAL_ALIGNMENT_LEFT, color
	)
	var value: Label = line(
		parts[1],
		Rect2(rect.position + Vector2(half.x, 0), half),
		32,
		true,
		HORIZONTAL_ALIGNMENT_RIGHT,
		color
	)
	if InfoDossierView.INKS.has(ink):
		caption.set_meta(&"ink", ink)
		value.set_meta(&"ink", ink)


func _operations(menu: TableMenuSpec) -> void:
	_start(Vector2(1492, 767), host.label(menu.title), menu.cells.size(), 4)
	var captions: Array[String] = ["vessel", "formation", "stance", "action", "method", "target"]
	for j: int in captions.size():
		line(
			word("archive." + captions[j]),
			Rect2(136 if j == 0 else 368 + j * 163, 68, 155, 70),
			28,
			true,
			HORIZONTAL_ALIGNMENT_LEFT,
			MUTED
		)
	rule(73, 146, 1346)
	for index: int in range(_page * 4, mini(menu.cells.size(), (_page + 1) * 4)):
		var cells: Array[TextRef] = []
		cells.assign(menu.cells[index])
		var y: int = 168 + 114 * (index % 4)
		badge(
			"notice.seal.ally" if cells.size() == 2 else "icon.info.ships",
			Rect2(65, y + 18, 60, 60)
		)
		for j: int in mini(5, cells.size()):
			line(
				host.label(cells[j]).strip_edges(),
				Rect2(136 if j == 0 else 368 + j * 163, y, 380 if j == 0 else 155, 96),
				31,
				j == 0
			)
		var target: String = ""
		for j: int in range(5, cells.size()):
			target += host.label(cells[j]).strip_edges()
		line(target, Rect2(1183, y, 238, 96), 30)
		if index % 4 < 3:
			rule(73, y + 104, 1346)


func _person() -> void:
	var admiral: bool = _spec.id != &"combat.information.person"
	_start(Vector2(1200, 830), word("archive.admiral" if admiral else "archive.person"))
	portrait(_spec.person, Rect2(72, 92, 228, 228))
	badge("chart.compass_rose", Rect2(885, 78, 252, 252)).modulate.a = 0.14
	line(_title(), Rect2(342, 83, 765, 68), 45, true)
	var facts: Array[String] = []
	for key: StringName in [&"nation", &"age", &"post", &"rank"]:
		for row: Dictionary in _view._of(_fields, key):
			if row.get("titled", true):
				facts.append(_view._plain(row))
	var nation: int = _spec.person.nation_id if _spec.person != null else -1
	var flag: bool = (
		nation >= 0 and nation < EncounterSummary.FLAGS.size() and _fields.has(&"nation")
	)
	if flag:
		badge("flag." + EncounterSummary.FLAGS[nation], Rect2(345, 157, 70, 48))
	line("  ·  ".join(facts), Rect2(429 if flag else 344, 151, 688, 58), 28)
	line(_text(&"ship"), Rect2(344, 205, 754, 51), 28, false, HORIZONTAL_ALIGNMENT_LEFT, MUTED)
	var skills: Array[String] = []
	for field: Dictionary in _view._of(_fields, &"skill"):
		if field.get("active", false):
			skills.append(_view._plain(field))
	if not skills.is_empty():
		line(
			host.label(TextRef.of(InfoDossierView.SKILL_LABEL)) + "  " + "、".join(skills),
			Rect2(344, 256, 795, 62),
			28
		)
	rule(70, 335, 1060)
	var stats: Array[Dictionary] = []
	for key: StringName in InformationProjection.ABILITIES:
		stats.append_array(_view._of(_fields, key))
	stats.append_array(_view._of(_fields, &"wage"))
	for j: int in stats.size():
		_pair(stats[j], Rect2(80 if j < 4 else 665, 346 + j % 4 * 62, 444, 62))
	rule(70, 603, 1060)
	for i: int in 2:
		var x: int = 75 + i * 581
		var level: StringName = &"nav_level" if i == 0 else &"battle_level"
		badge(
			"notice.seal.level_navigation" if i == 0 else "notice.seal.level_battle",
			Rect2(x, 625, 62, 62)
		)
		line(_text(level), Rect2(x + 69, 621, 235, 68), 27, true)
		var exp_key: StringName = &"nav_exp" if i == 0 else &"battle_exp"
		if _fields.has(exp_key):
			var exp: PackedStringArray = _view._split(_view._of(_fields, exp_key)[0])
			line(
				" ".join(exp),
				Rect2(x + 300, 621, 205, 68),
				26,
				false,
				HORIZONTAL_ALIGNMENT_RIGHT,
				MUTED
			)


func _ship() -> void:
	_start(Vector2(1370, 870), word("archive.ship"))
	picture(resolved(_spec.picture), Rect2(71, 82, 436, 245), true)
	line(_title(), Rect2(550, 80, 753, 65), 45, true)
	line(_text(&"type") + "   " + _text(&"captain"), Rect2(552, 147, 745, 60), 30)
	rule(550, 214, 745)
	badge("icon.status.wind", Rect2(550, 242, 54, 54))
	line(_text(&"speed"), Rect2(620, 236, 284, 65), 30, true)
	badge("icon.info.cargo", Rect2(914, 242, 54, 54))
	line(" ".join(_view._texts(_fields, &"load_percent")), Rect2(980, 236, 318, 65), 30, true)
	rule(72, 348, 1225)
	var left: Array[Dictionary] = []
	var right: Array[Dictionary] = []
	for i: int in InformationText.SHIP_LABELS.size():
		left.append_array(_view._of(_fields, StringName("stat_%d" % i)))
	left.append_array(_view._of(_fields, &"minimum_crew"))
	for key: StringName in [&"supply", &"crew_roles", &"cannon_type", &"cannons"]:
		right.append_array(_view._of(_fields, key))
	for column: int in 2:
		var rows: Array[Dictionary] = left if column == 0 else right
		var icons: Array = (
			[
				"status.durability",
				"sail.delegate",
				"command.sail",
				"status.crew",
				"status.fatigue",
				"info.cargo",
				"info.cargo_list",
				"personnel.crew"
			]
			if column == 0
			else [
				"status.water",
				"status.food",
				"sail.landing",
				"battle.fire",
				"personnel.crew_ratio",
				"status.cannon",
				"status.cannon"
			]
		)
		for j: int in rows.size():
			var x: int = 72 if column == 0 else 722
			var y: int = 355 + j * 48
			if j < icons.size():
				badge("icon." + str(icons[j]), Rect2(x, y + 3, 42, 42))
			var box: Rect2 = Rect2(x + 56, y, 519, 48)
			# 这一行只有连贯的数量和单位，保留原句，不按空格拆栏。
			if rows[j].get("key") == &"cannons":
				line(_view._plain(rows[j]), box, 30, true, HORIZONTAL_ALIGNMENT_RIGHT)
			else:
				_pair(rows[j], box)
