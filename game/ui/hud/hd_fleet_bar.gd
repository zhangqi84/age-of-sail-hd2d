# 航行贴底条。只让两个实心按钮参与拾取，所有尺寸按真实像素排版。
class_name HdFleetBar
extends Panel

signal chart_requested
signal collapse_changed(collapsed: bool)

const WIDTH: float = 352.0
const HEIGHT: float = 126.0
const SLIM := Vector2(WIDTH, 58)
const SMALL := Vector2(264, 46)
const INK := Color("2c1d10")

## 仅供排版。隐藏或退出舞台时立即撤销。
static var bar_top: float = INF

var portrait := TextureRect.new()
var name_label := Label.new()
var captions: Array[Label] = []
var bars: Array[HdProgressBar] = []
var weather_label := Label.new()
var speed_label := Label.new()
var wind_label := Label.new()
var current_label := Label.new()
var chart_button := Button.new()
var toggle_button := Button.new()
var tags := HBoxContainer.new()
var collapsed: bool = true
var refits: int = 0
var _clip := Control.new()
var _medal := TextureRect.new()
var _extra := Label.new()
var _art: ArtResolver
var _tag_texts: Array = []
var _fitted: Array = []
var _k: float = 1.0
var _small: bool
var _touch: bool
var _chart: String
var _face_key: String = ""
var _face: Texture2D
var _titles: Array[String] = []
var _short: Array[String] = []
var _wind_ink := INK
var _current_ink := INK
var _last_safe: Rect2


static func reset_collapsed() -> void:
	bar_top = INF


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_clip.draw.connect(
		func() -> void: _clip.draw_circle(_clip.size * .5, _clip.size.x * .5, Color.WHITE)
	)
	add_child(_clip)
	_clip.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_medal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_medal)
	for label: Label in [name_label, weather_label, _extra, speed_label, wind_label, current_label]:
		add_child(label)
	for index: int in 2:
		var caption := Label.new()
		add_child(caption)
		captions.append(caption)
		var bar := HdProgressBar.new()
		bar.ink = INK
		add_child(bar)
		# 贴底态数值在细条正上方；详情态让出数值实宽，余宽画比例条。
		bar.value_label.reparent(self, false)
		bars.append(bar)
	add_child(tags)
	for child: Control in find_children("*", "Control", true, false):
		child.mouse_filter = MOUSE_FILTER_IGNORE
	for button: Button in [chart_button, toggle_button]:
		button.mouse_filter = MOUSE_FILTER_STOP
		button.focus_mode = FOCUS_NONE
		add_child(button)
	chart_button.pressed.connect(func() -> void: chart_requested.emit())
	toggle_button.pressed.connect(func() -> void: set_collapsed(not collapsed))
	visibility_changed.connect(_record_top)


func _record_top() -> void:
	bar_top = global_position.y if is_visible_in_tree() else INF


func _exit_tree() -> void:
	bar_top = INF


func design_size() -> Vector2:
	if collapsed:
		return SMALL if _small else (SLIM * _k).round()
	return (Vector2(WIDTH, HEIGHT) * maxf(1.0, _k)).round()


func place_in(safe: Rect2, k: float) -> void:
	_last_safe = safe
	fit(k)
	position = Vector2(safe.position.x, safe.end.y - size.y)
	_record_top()


func close_details() -> void:
	set_collapsed(true)


func set_collapsed(value: bool) -> void:
	if collapsed == value:
		return
	collapsed = value
	fit(_k)
	if _last_safe.has_area():
		place_in(_last_safe, _k)
	collapse_changed.emit(value)


func set_art(art: ArtResolver) -> void:
	_art = art
	_medal.texture = UiSkinHd.texture(art, "portrait.medal_round")
	_fitted = []


func set_chart_caption(text: String) -> void:
	_chart = text
	chart_button.text = "M" if collapsed else text


func fit(k: float) -> void:
	var touch: bool = UiScale.touch_probe.call()
	var basis: Array = [k, _art, UiSkinHd.font(), UiSkinHd.font(true), collapsed, touch]
	if basis == _fitted:
		return
	_fitted = basis
	refits += 1
	ParchmentSkin.text(name_label, ParchmentSkin.INK, roundi(17 * maxf(1., k)), true)
	_k = k
	_touch = touch
	_small = collapsed and k < .8
	size = design_size()
	var scale_px: float = 1.0 if _small else maxf(1.0 if not collapsed else .8, k)
	if _art != null and HdWidgets.has_cut(_art, "panel.s"):
		add_theme_stylebox_override(&"panel", HdPaper.panel(_art, scale_px * .7, Vector2.ZERO))
	toggle_button.text = "▲" if collapsed else "▼"
	set_chart_caption(_chart)
	for button: Button in [chart_button, toggle_button]:
		if _art != null and HdWidgets.has_cut(_art, "parchment.quiet.normal"):
			ParchmentSkin.button(
				button, _art, "quiet", roundi((13 if collapsed else 17) * scale_px)
			)
		for ink: StringName in SeaMenu.INKS:
			button.add_theme_color_override(ink, INK)
		button.clip_text = true
		button.add_theme_constant_override(&"h_separation", 1)
	if _art != null:
		chart_button.icon = UiSkinHd.icon_or_blank(_art, "info.sea_chart")
	chart_button.add_theme_constant_override(
		&"icon_max_width", roundi((16 if collapsed else 22) * scale_px)
	)
	var w: float = 32.0 if _small else roundf(36 * scale_px)
	var h: float = 38.0 if _small else roundf(44 * scale_px)
	if touch:
		w = maxf(40., w)
		h = maxf(44., h)
	var y: float = roundf((size.y - h) * .5) if collapsed else roundf(12 * scale_px)
	toggle_button.size = Vector2(w, h)
	toggle_button.position = Vector2(size.x - w - roundf((3 if _small else 7) * scale_px), y)
	chart_button.size = Vector2(w if collapsed else roundf(71 * scale_px), h)
	chart_button.position = (
		toggle_button.position - Vector2(chart_button.size.x + roundf(3 * scale_px), 0)
	)
	var side: float = 34.0 if _small else roundf((46 if collapsed else 58) * scale_px)
	_medal.position = (
		Vector2(
			4.0 if _small else 7 * scale_px, (size.y - side) * .5 if collapsed else 8 * scale_px
		)
		. round()
	)
	_medal.size = Vector2.ONE * side
	_clip.size = Vector2.ONE * roundf(side * .8)
	_clip.position = (_medal.position + (_medal.size - _clip.size) * .5).round()
	_clip.queue_redraw()
	for label: Label in [speed_label, wind_label, current_label]:
		label.visible = collapsed
	for label: Label in [name_label, weather_label, _extra]:
		label.visible = not collapsed
	_build_tags()
	_arrange()


## 完整字符串先量字宽。极端长数只压缩字宽，不裁掉任何位，触控按钮保持独立热区。
func _line(label: Label, x: float, y: float, width: float, px: int, ink: Color = INK) -> void:
	ParchmentSkin.text(label, ink, px, true)
	var font: Font = label.get_theme_font(&"font")
	var measured: float = ceilf(
		font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	)
	label.scale.x = minf(1., width / maxf(1., measured))
	label.reset_size()
	label.position = Vector2(x, y - label.size.y * .5).round()


func _arrange() -> void:
	if _fitted.is_empty():
		return
	var k: float = 1.0 if _small else maxf(_k, 1.0 if not collapsed else .8)
	var start: float = _medal.get_rect().end.x + (3 if _small else 6 * k)
	var end: float = chart_button.position.x - (3 if _small else 6 * k)
	var px: int = 13 if _small else roundi(16 * k)
	var room: float = (63.0 if _touch else 69.0) if _small else roundf(95 * k)
	if collapsed:
		var read_px: int = 13 if _small else roundi(17 * k)
		var step: float = floorf(room * .5)
		_line(speed_label, end - room, size.y * .29, room, read_px)
		_line(wind_label, end - room, size.y * .69, step - 1, read_px, _wind_ink)
		_line(current_label, end - step, size.y * .69, step - 1, read_px, _current_ink)
		end -= room + 3
	else:
		_line(name_label, start, 15 * k, end - start, roundi(17 * k), ParchmentSkin.INK)
		var center: float = 81 if tags.visible or not _extra.text.is_empty() else 94
		_line(weather_label, 10 * k, center * k, size.x - 20 * k, px)
		var left: float = (
			(tags.position.x + tags.size.x * tags.scale.x + 4 * k) if tags.visible else 10 * k
		)
		_line(_extra, left, 105 * k, size.x - left - 10 * k, roundi(14 * k))
	for i: int in 2:
		var bar: HdProgressBar = bars[i]
		var cap: String = _titles[i] if _titles.size() > i else ""
		captions[i].text = (_short[i] if _short.size() > i else cap.left(1)) if collapsed else cap
		var x: float = start + (px + 2 if collapsed else 2 * px + 4)
		var y: float = size.y * (.255 + .425 * i) if collapsed else (37 + 21 * i) * k
		_line(captions[i], start, y, x - start, px, ParchmentSkin.INK)
		var value: Label = bar.value_label
		var ink: Color = UiSkinHd.WARNING if bar._ratio < .25 else INK
		_line(value, x, y, end - x - (0.0 if collapsed else 26 * k), px, ink)
		var track: float = start if collapsed else value.get_rect().end.x + 4 * k
		bar.visible = not (collapsed and _small and _touch)
		bar.position = Vector2(track, y + px * .56 if collapsed else y - 3 * k).round()
		bar.size = Vector2(maxf(end - track, 1), (3 if collapsed else 7) * k).round()
		bar.queue_redraw()


func _draw() -> void:
	for i: int in bars.size():
		var bar: HdProgressBar = bars[i]
		if not bar.visible:
			continue
		var slot: Rect2 = bar.get_rect()
		draw_rect(slot, Color("74532f"))
		slot.size.x = roundf(slot.size.x * bar._ratio)
		draw_rect(slot, Color("387547") if i == 0 else Color("d29522"))


func set_tags(entries: Array) -> void:
	if entries != _tag_texts:
		_tag_texts = entries.duplicate(true)
		_build_tags()
		_arrange()


func _build_tags() -> void:
	for child: Node in tags.get_children():
		tags.remove_child(child)
		child.queue_free()
	tags.visible = not collapsed and not _tag_texts.is_empty()
	if not tags.visible:
		return
	var k: float = maxf(1., _k)
	for entry: Array in _tag_texts:
		var icon: Texture2D = (
			UiSkinHd.icon(_art, str(entry[3])) if entry.size() > 3 and _art != null else null
		)
		var text: String = entry[0]
		HdWidgets.tag(tags, _art, text, &"paper_alert" if entry[1] else &"paper", k * .56, icon)
	tags.reset_size()
	tags.scale = (
		Vector2.ONE
		* minf(1., (size.x * (.5 if not _extra.text.is_empty() else .94)) / maxf(tags.size.x, 1.))
	)
	tags.position = Vector2(8 * k, 105 * k - tags.size.y * tags.scale.y * .5).round()


func show_ship(
	face: Texture2D, ship_name: String, values: Array[Vector2i], labels: Array[String] = []
) -> void:
	portrait.texture = face
	name_label.text = ship_name
	_titles = labels
	for index: int in mini(values.size(), bars.size()):
		bars[index].set_value(values[index].x, values[index].y)
	_arrange()
	queue_redraw()


func set_weather(text: String, moved: Array[String]) -> void:
	weather_label.text = text
	if _extra.text != " · ".join(moved):
		_extra.text = " · ".join(moved)
		_build_tags()
	_arrange()


func set_readings(voyage: VoyageControl, heading: int, speed: int, label: Callable) -> void:
	var bow: int = -1 if voyage.anchored or voyage.landing_kind != 0 else heading
	speed_label.text = SeaGauges.pace(voyage, speed, label)
	_short = [
		str(label.call(TextRef.ui("fleet.bar.durability"))).left(1),
		str(label.call(TextRef.ui("shipyard.detail_crew"))).right(1)
	]
	var wind: String = str(label.call(TextRef.ui("sea.gauge.calm"))).right(1)
	var flow: String = str(label.call(TextRef.ui("sea.gauge.still"))).right(1)
	wind_label.text = wind + SeaGauges.reading(voyage.wind_direction, voyage.wind_speed)
	current_label.text = flow + SeaGauges.reading(voyage.current_direction, voyage.current_speed)
	_wind_ink = SeaGauges.ink(bow, voyage.wind_direction, voyage.wind_speed)
	_current_ink = SeaGauges.ink(bow, voyage.current_direction, voyage.current_speed)
	_arrange()


## 全舰队合计（只读，不进规则）：[(在役船数, 旗舰 ship_uid), 耐久(当前, 上限), 水手(当前, 上限)]。
## FLEET-10：旗舰取主角任船长的在役船（mod07-ships.md），没有再取第一艘在役船；
## 水手上限取本船人员舱 Ship.crew_capacity（原版 Ship+12，改舱后会变，与舰船面板同口径）。
static func totals(state: GameState, fleet: Fleet) -> Array[Vector2i]:
	var head: Vector2i = Vector2i(0, -1)
	var durability: Vector2i = Vector2i.ZERO
	var crew: Vector2i = Vector2i.ZERO
	var flagship: int = -1
	var hero: int = state.player.hero_id if state.player != null else -1
	for member: FleetShip in fleet.ships:
		var ship: Ship = state.ship(member.ship_uid)
		if member.activity != 1 or ship == null:
			continue
		if head.x == 0:
			head.y = member.ship_uid
		if flagship < 0 and captain(state, member.ship_uid) == hero:
			flagship = member.ship_uid
		head.x += 1
		durability += Vector2i(member.durability, member.max_durability)
		crew += Vector2i(member.crew, ship.crew_capacity)
	if flagship >= 0:
		head.y = flagship
	return [head, durability, crew]


## RC-043：舰队栏头像框取这艘船船长的脸（非主角按头像号取，见 UiSkinHd.person_face）。
static func face(art: ArtResolver, state: GameState, ship_uid: int) -> Texture2D:
	return UiSkinHd.person_face(art, state, captain(state, ship_uid))


## 同 face，带缓存（舰队栏刷新用）。
func face_for(art: ArtResolver, state: GameState, ship_uid: int) -> Texture2D:
	var person: Person = state.person(captain(state, ship_uid))
	if person == null:
		_face_key = ""
		return face(art, state, ship_uid)
	var key: String = (
		"%d:%s:%d" % [person.id, PortraitIds.person(person, person.nation_id), hash(art)]
	)
	if key != _face_key:
		_face_key = key
		_face = face(art, state, ship_uid)
	return _face


## 船的船长人物 id（积载记录 captain_id）；没有积载记录返回 -1。
static func captain(state: GameState, ship_uid: int) -> int:
	for inventory: ShipInventory in state.inventories:
		if inventory.ship_uid == ship_uid:
			return inventory.captain_id
	return -1
