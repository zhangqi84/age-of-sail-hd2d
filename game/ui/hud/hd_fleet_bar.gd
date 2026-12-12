# HD-2D 海上舰队栏（A2 海上 01 定稿帧 B 版，用户 2026-11-11；位置沿用方案乙的左下角）：羊皮纸小面板，
# 左侧圆像章里是旗舰船长，旗舰名，耐久（绿）与水手（金）两条、数值写在条右侧，右上角风向罗盘
# （compass.dial + needle），底下一行航速、风与海流（SeaGauges.weather），行尾“海图”快捷钮。
# 上沿可挂状态纸签（停船、委任中、登陆待机，见 set_tags）。字一律深墨。
class_name HdFleetBar
extends PanelContainer

## 点“海图”快捷钮。
signal chart_requested

## 栏宽（1920 像素）、内边距、像章边长与头像占像章的比例（内腔）、罗盘边长。
const WIDTH: float = 636.0
const PAD: Vector2 = Vector2(22, 18)
const MEDAL: float = 148.0
const FACE_RATIO: float = 0.8
const DIAL: float = 96.0
const NAME_SIZE: int = 30
const CAPTION_SIZE: int = 24
## 天气行字号与最小缩放比例；再放不下才截尾加省略号。
const WEATHER_SIZE: float = 24.0
const WEATHER_MIN: float = 0.75
const BAR_SIZE: Vector2 = Vector2(196, 16)
## 数值与条、数值与罗盘的间距（定稿帧 01）；数值位数多时条缩短让位，最短 BAR_MIN。
const VALUE_GAP: float = 5.0
const DIAL_GAP: float = 16.0
const BAR_MIN: float = 96.0
const CHART_SIZE: Vector2 = Vector2(108, 50)
const CHART_FONT: int = 24
const CHART_ICON: float = 30.0
## 图标与字的间距。
const CHART_GAP: float = 4.0
## 状态纸签：压在栏上沿之上、从左内边距起排，签间距。
const TAG_LIFT: float = 12.0
const TAG_GAP: float = 8.0
## 暴风雨时罗盘指针乱摆（分镜帧 22）：两段正弦叠加，最大偏角（度）与角频率（弧度每秒）。
const SWING_DEGREES: float = 38.0
const SWING_RATES: Vector2 = Vector2(5.3, 12.7)

## 状态纸签此刻的右沿（全局 x）；没有纸签或不在海上时为 -INF。海上子菜单据此决定下沿要不要给纸签让位
## （HdMenuLayout.sea_bottom，主导 12-07）。
static var tags_right: float = -INF

var portrait: TextureRect
var name_label: Label
var bars: Array[HdProgressBar] = []
## 两条前的标签（耐久、水手；用户 2026-10-22 定补上）。
var captions: Array[Label] = []
## 风与海流一行；资源条放不下时，海上天数等也接在这一行后面（GameHud._layout_sea_bar）。
var weather_label: Label
## 罗盘：表盘不动，指针按风吹去的方向转（0 = 北，顺时针八方）；无风时藏起指针。
var compass: Control
var needle: TextureRect
## 罗盘下方的“海图”快捷钮（定稿帧 01）。
var chart_button: Button
## 状态纸签一排（不进面板的容器排版，按栏上沿摆）。
var tags: HBoxContainer
## 依据变了真正重排的次数（RC-411 守门用例核对开合指令列、开菜单不重排舰队栏）。
var refits: int = 0
var _medal: TextureRect
var _clip: Control
var _dial: TextureRect
var _art: ArtResolver
var _tag_texts: Array = []
var _needle_base: float = 0.0
var _swing_time: float = 0.0
var _swinging: bool = false
## face_for 的缓存：船长、立绘与美术目录没变就不重新取图（RC-180：HUD 每个游戏事件都刷新，海上每步 6 次）。
var _k: float = 1.0
## 上一次 fit 的依据：[倍率, 外观, 界面字体, 粗体]。
var _fitted: Array = []
var _face_key: String = ""
var _face: Texture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var slot: Control = Control.new()
	slot.name = "Medal"
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(slot)
	# 像章内腔透明：头像垫在下面，按圆裁掉四角，再盖像章。
	_clip = Control.new()
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.draw.connect(
		func() -> void: _clip.draw_circle(_clip.size * 0.5, _clip.size.x * 0.5, Color.WHITE)
	)
	slot.add_child(_clip)
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clip.add_child(portrait)
	_medal = TextureRect.new()
	_medal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_medal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(_medal)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	# 船名与两条在左、罗盘在右上；天气行与“海图”钮在下面一行。
	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(head)
	var stats: VBoxContainer = VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(stats)
	name_label = Label.new()
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_child(name_label)
	for index: int in 2:
		var line: HBoxContainer = HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stats.add_child(line)
		var caption: Label = Label.new()
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(caption)
		captions.append(caption)
		var bar: HdProgressBar = HdProgressBar.new()
		bar.ink = ParchmentSkin.INK
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(bar)
		bars.append(bar)
	compass = Control.new()
	compass.name = "Compass"
	compass.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(compass)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(foot)
	weather_label = Label.new()
	weather_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weather_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	weather_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	weather_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(weather_label)
	chart_button = Button.new()
	chart_button.name = "ChartButton"
	chart_button.focus_mode = Control.FOCUS_NONE
	chart_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chart_button.pressed.connect(func() -> void: chart_requested.emit())
	foot.add_child(chart_button)
	_dial = TextureRect.new()
	_dial.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.add_child(_dial)
	needle = TextureRect.new()
	needle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	needle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.add_child(needle)
	tags = HBoxContainer.new()
	tags.name = "StatusTags"
	tags.top_level = true
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tags)
	resized.connect(_place_tags)
	item_rect_changed.connect(_place_tags)


func set_art(art: ArtResolver) -> void:
	_art = art
	_medal.texture = UiSkinHd.texture(art, "portrait.medal_round")
	_dial.texture = UiSkinHd.texture(art, "compass.dial")
	needle.texture = UiSkinHd.texture(art, "compass.needle")
	# 定稿帧 01：耐久绿色、水手金色。
	bars[0].set_art(art, "green")
	bars[1].set_art(art, "gold")
	# 外观或倍率变了：下一次 set_tags 无条件重建（空名单也要把旧签撤掉）。
	_tag_texts = [null]
	_fitted = []


## k：1920 像素到当前像素的换算。倍率、外观、字体都没变时直接返回（RC-411：GameHud 每次重排都调本函数，
## 包括展开、收起海上指令列；整套重排在服务器无头实测约 90 ms，是展开那一帧卡顿的大头）。
func fit(k: float) -> void:
	var basis: Array = [k, _art, UiSkinHd.font(), UiSkinHd.font(true)]
	if basis == _fitted:
		return
	_fitted = basis
	refits += 1
	_k = k
	if _art != null and HdWidgets.has_cut(_art, "panel.s"):
		add_theme_stylebox_override(&"panel", HdPaper.panel(_art, k, PAD))
	var side: float = MEDAL * k
	var slot: Control = _medal.get_parent() as Control
	slot.custom_minimum_size = Vector2.ONE * side
	_medal.size = Vector2.ONE * side
	var face: float = side * FACE_RATIO
	_clip.position = Vector2.ONE * (side - face) * 0.5
	_clip.size = Vector2.ONE * face
	_clip.queue_redraw()
	(slot.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", roundi(20 * k))
	ParchmentSkin.text(name_label, ParchmentSkin.INK, TextFit.font_size(NAME_SIZE, k), true)
	for bar: HdProgressBar in bars:
		bar.fit(k)
		bar.bar_width(BAR_MIN * k)
		bar.add_theme_constant_override(&"separation", roundi(VALUE_GAP * k))
		bar.bar_height(BAR_SIZE.y * k)
		ParchmentSkin.text(bar.value_label, ParchmentSkin.INK, TextFit.font_size(CAPTION_SIZE, k))
	_fit_values()
	(compass.get_parent() as HBoxContainer).add_theme_constant_override(
		&"separation", roundi(DIAL_GAP * k)
	)
	var dial: float = DIAL * k
	compass.custom_minimum_size = Vector2.ONE * dial
	for part: TextureRect in [_dial, needle]:
		part.size = Vector2.ONE * dial
		part.pivot_offset = Vector2.ONE * dial * 0.5
	ParchmentSkin.text(weather_label, ParchmentSkin.INK, ceili(WEATHER_SIZE * k))
	_fit_weather()
	for caption: Label in captions:
		ParchmentSkin.text(caption, ParchmentSkin.INK, TextFit.font_size(CAPTION_SIZE, k))
		(caption.get_parent() as HBoxContainer).add_theme_constant_override(
			&"separation", roundi(10 * k)
		)
	_fit_chart(k)
	# 外观或倍率变了：下一次 set_tags 无条件重建（空名单也要把旧签撤掉）。
	_tag_texts = [null]


## “海图”钮：文字钮样式（纸面细线框，parchment.quiet.*），图标加字；缺切图时留主题按钮。
func _fit_chart(k: float) -> void:
	chart_button.custom_minimum_size = CHART_SIZE * k
	if _art == null:
		return
	if HdWidgets.has_cut(_art, "parchment.quiet.normal"):
		ParchmentSkin.button(chart_button, _art, "quiet", TextFit.font_size(CHART_FONT, k))
		for ink: StringName in SeaMenu.INKS:
			chart_button.add_theme_color_override(ink, ParchmentSkin.INK)
		chart_button.add_theme_font_override(&"font", UiSkinHd.font())
	chart_button.icon = UiSkinHd.icon_or_blank(_art, "info.sea_chart")
	chart_button.add_theme_constant_override(&"icon_max_width", roundi(CHART_ICON * k))
	chart_button.add_theme_constant_override(&"h_separation", roundi(CHART_GAP * k))
	_center_chart()


## 图标贴着字、整组居中（定稿帧 01）：引擎只会把图标贴左沿、字单独居中，按整组宽度给左内边距。
func _center_chart() -> void:
	var font: Font = chart_button.get_theme_font(&"font")
	var normal: StyleBox = chart_button.get_theme_stylebox(&"normal")
	if font == null or not normal is StyleBoxTexture:
		return
	var px: int = chart_button.get_theme_font_size(&"font_size")
	var word: float = font.get_string_size(chart_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var group: float = (CHART_ICON + CHART_GAP) * _k + word
	chart_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for pair: Array in ParchmentSkin.STATES:
		var state: StringName = pair[0]
		var style: StyleBox = chart_button.get_theme_stylebox(state)
		if style is StyleBoxTexture:
			style.content_margin_left = maxf(0.0, (CHART_SIZE.x * _k - group) * 0.5)


## “海图”钮上的字与悬停提示（协调器按语言给）。
func set_chart_caption(text: String) -> void:
	if chart_button.text == text:
		return
	chart_button.text = text
	_center_chart()


## 状态纸签：[[文字, 是否警示, 样式（可省）, 图标键（可省）], ...]，从左到右挂在栏上沿；空数组全撤。
## 样式为空时按是否警示取 paper／paper_warn；图标键取 ui:hd2d.icon.<键>，缺图就不放。
func set_tags(entries: Array) -> void:
	if entries == _tag_texts:
		return
	_tag_texts = entries.duplicate(true)
	for child: Node in tags.get_children():
		tags.remove_child(child)
		child.queue_free()
	if _art == null:
		return
	tags.add_theme_constant_override(&"separation", roundi(TAG_GAP * _k))
	for entry: Array in entries:
		var kind: StringName = &"paper"
		var warn: bool = entry[1]
		if warn:
			kind = &"paper_warn" if HdWidgets.has_cut(_art, "tag.paper_warn") else &"warn"
		if entry.size() > 2 and not str(entry[2]).is_empty():
			kind = StringName(str(entry[2]))
		var icon: Texture2D = null
		if entry.size() > 3:
			icon = UiSkinHd.icon(_art, str(entry[3]))
		var text: String = entry[0]
		HdWidgets.tag(tags, _art, text, kind, _k, icon)
	_place_tags()


func _place_tags() -> void:
	tags.visible = is_visible_in_tree() and tags.get_child_count() > 0
	tags.reset_size()
	tags.global_position = (
		global_position + Vector2(PAD.x * _k, TAG_LIFT * _k - tags.get_combined_minimum_size().y)
	)
	var width: float = tags.get_combined_minimum_size().x
	tags_right = tags.global_position.x + width if tags.visible else -INF


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and tags != null:
		_place_tags()


func show_ship(
	face: Texture2D, ship_name: String, values: Array[Vector2i], labels: Array[String] = []
) -> void:
	portrait.texture = face
	name_label.text = ship_name
	for index: int in captions.size():
		captions[index].text = labels[index] if index < labels.size() else ""
		captions[index].visible = not captions[index].text.is_empty()
	for index: int in mini(values.size(), bars.size()):
		bars[index].set_value(values[index].x, values[index].y)
	_fit_values()


## 两条数值等宽（取宽的那条），两条进度条右端对齐。
func _fit_values() -> void:
	var width: float = 0.0
	for bar: HdProgressBar in bars:
		var font: Font = bar.value_label.get_theme_font(&"font")
		var px: int = bar.value_label.get_theme_font_size(&"font_size")
		var text: String = bar.value_label.text
		width = maxf(width, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	for bar: HdProgressBar in bars:
		bar.value_label.custom_minimum_size.x = ceilf(width)


## 天气行文字与罗盘指针（SeaGauges.needle：-1 为无风，只留表盘）。
## 暴风雨（anomaly 1）时指针绕风向乱摆；风力为 0 也照风向摆。
func set_weather(text: String, voyage: VoyageControl) -> void:
	weather_label.text = text
	_fit_weather()
	var direction: int = SeaGauges.needle(voyage) if voyage != null else -1
	var storm: bool = voyage != null and voyage.anomaly == HudStatus.STORM
	if storm and direction < 0:
		direction = posmod(voyage.wind_direction, 8)
	needle.visible = direction >= 0
	_needle_base = direction * TAU / 8.0 if direction >= 0 else 0.0
	needle.rotation = _needle_base + (swing(_swing_time) if storm else 0.0)
	_swinging = storm and needle.visible
	set_process(_swinging)


## 乱摆偏角（弧度）：t 为秒。
static func swing(t: float) -> float:
	var wave: float = 0.65 * sin(t * SWING_RATES.x) + 0.35 * sin(t * SWING_RATES.y + 1.1)
	return deg_to_rad(SWING_DEGREES) * wave


func _process(delta: float) -> void:
	# 进树时引擎会因定义了 _process 自动打开逐帧，不摆时立即关掉
	if not _swinging:
		set_process(false)
		return
	_swing_time += delta
	needle.rotation = _needle_base + swing(_swing_time)


## 天气行定稿 24 像素（1920）；放不下时逐级缩到 WEATHER_MIN 倍，再放不下才截尾加省略号（1280 档）。
## 可用宽度＝栏宽减左右内边距、像章与间距、“海图”钮与间距（1920 像素）。
func _fit_weather() -> void:
	var font: Font = weather_label.get_theme_font(&"font")
	var size: int = ceili(WEATHER_SIZE * _k)
	var room: float = (WIDTH - PAD.x * 2 - MEDAL - 20 - CHART_SIZE.x - 20) * _k
	var smallest: int = floori(WEATHER_SIZE * WEATHER_MIN * _k)
	while (
		font != null
		and size > smallest
		and font.get_string_size(weather_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room
	):
		size -= 1
	weather_label.add_theme_font_size_override(&"font_size", size)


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
