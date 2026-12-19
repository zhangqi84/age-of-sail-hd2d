# A2 海战子层第 2、3 帧（用户 11-11 选 B，定稿 local/ui-spec/a2-battle/final/02、03）：选目标时悬停在可选敌船上，
# 右下的敌舰栏换成羊皮纸目标卡：船长头像、船名、船长名、耐久／水手／炮门三条，底下一行动作（炮击或接舷）。
# 用户 11-12：不写后果说明，接舷不再加“可能发起单挑”。
class_name HdBattleTargetCard
extends PanelContainer

const FACE: float = 128.0
const NAME_SIZE: float = 34.0
const CAPTAIN_SIZE: float = 24.0
const ROW_SIZE: float = 24.0
const ACTION_SIZE: float = 28.0
const ICON: float = 40.0
const ACTION_KEYS: Array[String] = ["", "battle.pick.action.fire", "battle.pick.action.board"]
const ICON_KEYS: Array[String] = ["", "battle.fire", "battle.board"]

var portrait: TextureRect
var name_label: Label
var captain_label: Label
var captions: Array[Label] = []
var bars: Array[HdProgressBar] = []
var action_row: PanelContainer
var action_icon: TextureRect
var action_label: Label
var _frame: TextureRect
var _art: ArtResolver


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var top: HBoxContainer = HBoxContainer.new()
	column.add_child(top)
	var slot: Control = Control.new()
	top.add_child(slot)
	_frame = TextureRect.new()
	_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slot.add_child(_frame)
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.clip_contents = true
	slot.add_child(portrait)
	var facts: VBoxContainer = VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(facts)
	name_label = Label.new()
	facts.add_child(name_label)
	captain_label = Label.new()
	facts.add_child(captain_label)
	for index: int in HdCombatUnitPanel.ROWS.size():
		var line: HBoxContainer = HBoxContainer.new()
		facts.add_child(line)
		var caption: Label = Label.new()
		line.add_child(caption)
		captions.append(caption)
		var bar: HdProgressBar = HdProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.ink = ParchmentSkin.INK
		line.add_child(bar)
		bars.append(bar)
	action_row = PanelContainer.new()
	column.add_child(action_row)
	var action_line: HBoxContainer = HBoxContainer.new()
	action_row.add_child(action_line)
	action_icon = TextureRect.new()
	action_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	action_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	action_line.add_child(action_icon)
	action_label = Label.new()
	action_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action_line.add_child(action_label)
	hide()


func set_art(art: ArtResolver) -> void:
	_art = art
	_frame.texture = UiSkinHd.texture(art, "portrait.frame_square")
	add_theme_stylebox_override(&"panel", UiSkin.box(art, &"hd2d.panel.s"))
	action_row.add_theme_stylebox_override(&"panel", UiSkin.box(art, &"hd2d.list.row.selected"))
	var colors: Array[String] = ["green", "gold", "gold"]
	for index: int in bars.size():
		bars[index].set_art(art, colors[index])


func set_captions(texts: Array[String]) -> void:
	for index: int in mini(texts.size(), captions.size()):
		captions[index].text = texts[index]


## k：1920 像素到当前像素。
func fit(k: float) -> void:
	var side: float = FACE * k
	var slot: Control = _frame.get_parent() as Control
	slot.custom_minimum_size = Vector2.ONE * side
	_frame.size = Vector2.ONE * side
	var inset: float = side * 10.0 / 128.0
	portrait.position = Vector2.ONE * inset
	portrait.size = Vector2.ONE * (side - inset * 2)
	(slot.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", roundi(20 * k))
	(get_child(0) as VBoxContainer).add_theme_constant_override(&"separation", roundi(18 * k))
	var box: StyleBox = _own_panel(self)
	for side_index: int in [SIDE_LEFT, SIDE_RIGHT]:
		box.set_content_margin(side_index, 26 * k)
	box.set_content_margin(SIDE_TOP, 26 * k)
	box.set_content_margin(SIDE_BOTTOM, 22 * k)
	ParchmentSkin.text(name_label, ParchmentSkin.INK, ceili(NAME_SIZE * k), true)
	ParchmentSkin.text(captain_label, ParchmentSkin.INK, ceili(CAPTAIN_SIZE * k))
	var sizes: Dictionary[Label, int] = {
		name_label: ceili(NAME_SIZE * k), captain_label: ceili(CAPTAIN_SIZE * k)
	}
	for line: Label in sizes:
		var size_px: int = sizes[line]
		# 行高按原字号占住：还没排版时会先缩一下，卡若按矮的行高定位，排好后就会往下掉。
		line.custom_minimum_size.y = line.get_theme_font(&"font").get_height(size_px)
		TextFit.apply(line, TextFit.Mode.SHRINK, TextFit.shrink_floor(size_px), size_px)
	for caption: Label in captions:
		ParchmentSkin.text(caption, ParchmentSkin.INK, ceili(ROW_SIZE * k), true)
		caption.custom_minimum_size.x = 56 * k
	for bar: HdProgressBar in bars:
		bar.fit(k)
		bar.bar_width(168 * k)
		bar.bar_height(20 * k)
		bar.value_label.custom_minimum_size.x = 90 * k
		bar.value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		(bar.get_parent() as HBoxContainer).add_theme_constant_override(
			&"separation", roundi(8 * k)
		)
	action_icon.custom_minimum_size = Vector2.ONE * ICON * k
	(action_icon.get_parent() as HBoxContainer).add_theme_constant_override(
		&"separation", roundi(14 * k)
	)
	var row_box: StyleBox = _own_panel(action_row)
	row_box.set_content_margin(SIDE_LEFT, 40 * k)
	row_box.set_content_margin(SIDE_TOP, 6 * k)
	row_box.set_content_margin(SIDE_BOTTOM, 6 * k)
	ParchmentSkin.text(action_label, ParchmentSkin.INK, ceili(ACTION_SIZE * k), true)


## 取控件自己的框体来改边距：还没有覆盖框体时（fit 先于 set_art）复制一份再覆盖，
## 不能原地改主题里共用的默认框体，否则同进程所有 PanelContainer 的内边距都被改掉。
static func _own_panel(control: PanelContainer) -> StyleBox:
	if control.has_theme_stylebox_override(&"panel"):
		return control.get_theme_stylebox(&"panel")
	var copy: StyleBox = control.get_theme_stylebox(&"panel").duplicate() as StyleBox
	control.add_theme_stylebox_override(&"panel", copy)
	return copy


## action：Hd2dBattleTargetPick.FIRE / BOARD；label 把文案键转成字（宿主的 label）。
func show_target(unit: CombatHudUnit, face: Texture2D, action: int, label: Callable) -> void:
	visible = unit != null and action > 0 and action < ACTION_KEYS.size()
	if not visible:
		return
	name_label.text = unit.display_name
	captain_label.text = unit.captain_name
	captain_label.visible = not unit.captain_name.is_empty()
	TextFit.refresh(name_label)
	TextFit.refresh(captain_label)
	portrait.texture = face
	var values: Array[Vector2i] = [
		Vector2i(unit.durability, unit.max_durability),
		Vector2i(unit.crew, unit.max_crew),
		Vector2i(unit.cannons, unit.max_cannons),
	]
	for index: int in bars.size():
		bars[index].set_value(values[index].x, values[index].y)
	action_label.text = label.call(TextRef.ui(ACTION_KEYS[action]))
	action_icon.texture = UiSkinHd.icon(_art, ICON_KEYS[action]) if _art != null else null


## 遮挡面积在边缘相接处取得最小值。先试常规位，再从右向左、从上到下找安全空隙。
func place_clear(safe: Rect2, obstacles: Array[Rect2], gap: float) -> bool:
	var origin: Vector2 = global_position
	var current: Rect2 = get_global_rect()
	if safe.encloses(current) and _overlap(current, obstacles) == 0.0:
		return true
	var limit: Vector2 = safe.end - size
	var xs: Array[float] = [origin.x, safe.position.x, limit.x]
	var ys: Array[float] = [origin.y, safe.position.y, limit.y]
	for box: Rect2 in obstacles:
		xs.append(box.position.x - size.x - gap)
		xs.append(box.end.x + gap)
		ys.append(box.position.y - size.y - gap)
		ys.append(box.end.y + gap)
	xs.sort()
	xs.reverse()
	ys.sort()
	var best: float = INF
	var chosen: Vector2 = origin
	for x: float in xs:
		for y: float in ys:
			var candidate: Rect2 = Rect2(Vector2(x, y), size)
			if not safe.encloses(candidate):
				continue
			var score: float = _overlap(candidate, obstacles)
			if score == 0.0:
				global_position = candidate.position
				return true
			if score < best:
				best = score
				chosen = candidate.position
	global_position = chosen
	return false


static func _overlap(candidate: Rect2, obstacles: Array[Rect2]) -> float:
	var area: float = 0.0
	for box: Rect2 in obstacles:
		area += candidate.intersection(box).get_area()
	return area
