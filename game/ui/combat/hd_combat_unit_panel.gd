# HD-2D 海战舰栏（docs/art/ui-hd2d.md §6.8）：左侧 portrait.slot 160×160 放船长头像（无图留空框），
# 右侧船名与耐久、水手、炮门三条，条宽随栏宽（我方栏约 280，敌舰栏窄些），数值写在条内右端。
# 我方条绿、金、金，敌方三条全红。
class_name HdCombatUnitPanel
extends PanelContainer

const FACE: float = 160.0
const ROWS: Array[String] = ["battle.hud.durability", "battle.hud.crew", "battle.hud.cannons"]

var portrait: TextureRect
var name_label: Label
var captions: Array[Label] = []
var bars: Array[HdProgressBar] = []
var colors: Array[String] = ["green", "gold", "gold"]
var _frame: TextureRect


func _init(enemy: bool = false) -> void:
	if enemy:
		colors = ["red", "red", "red"]
	var row: HBoxContainer = HBoxContainer.new()
	add_child(row)
	var slot: Control = Control.new()
	row.add_child(slot)
	_frame = TextureRect.new()
	_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slot.add_child(_frame)
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.clip_contents = true
	slot.add_child(portrait)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	name_label = Label.new()
	name_label.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
	column.add_child(name_label)
	for index: int in ROWS.size():
		var line: HBoxContainer = HBoxContainer.new()
		column.add_child(line)
		var caption: Label = Label.new()
		caption.add_theme_color_override(&"font_color", UiSkinHd.CREAM)
		line.add_child(caption)
		captions.append(caption)
		var bar: HdProgressBar = HdProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.ink = UiSkinHd.CREAM
		line.add_child(bar)
		bars.append(bar)


func set_art(art: ArtResolver) -> void:
	_frame.texture = UiSkinHd.texture(art, "portrait.slot")
	add_theme_stylebox_override(&"panel", UiSkinHd.panel(art))
	for index: int in bars.size():
		bars[index].set_art(art, colors[index])


func set_captions(texts: Array[String]) -> void:
	for index: int in mini(texts.size(), captions.size()):
		captions[index].text = texts[index]


## k：1920 像素到当前像素。头像框内框按 176 源图的 (14,14,148,148) 等比换算。
func fit(k: float) -> void:
	var side: float = FACE * k
	var slot: Control = _frame.get_parent() as Control
	slot.custom_minimum_size = Vector2.ONE * side
	_frame.size = Vector2.ONE * side
	var inset: float = side * 14.0 / 176.0
	portrait.position = Vector2.ONE * inset
	portrait.size = Vector2.ONE * (side - inset * 2)
	(slot.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", roundi(16 * k))
	var size: int = ceili(UiSkinHd.TITLE_SIZE * 1.5 * k)
	# RC-412：每次推送 HUD 都会重排，已在树里的标签两项覆盖包成一次主题通知；取值不变，TextFit 前已收尾。
	name_label.begin_bulk_theme_override()
	name_label.add_theme_font_override(&"font", UiSkinHd.font(true))
	name_label.add_theme_font_size_override(&"font_size", size)
	name_label.end_bulk_theme_override()
	# C3：船名放不下按比例缩字（不低于 16 像素）；行高按原字号占住，下面三条不跟着挪。
	name_label.custom_minimum_size.y = 0.0
	name_label.custom_minimum_size.y = UiSkinHd.font(true).get_height(size)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	TextFit.apply(name_label, TextFit.Mode.SHRINK, TextFit.shrink_floor(size), size)
	for caption: Label in captions:
		caption.begin_bulk_theme_override()
		caption.add_theme_font_override(&"font", UiSkinHd.font())
		caption.add_theme_font_size_override(&"font_size", ceili(UiSkinHd.MENU_SIZE * 1.5 * k))
		caption.end_bulk_theme_override()
		caption.custom_minimum_size.x = 56 * k
	for bar: HdProgressBar in bars:
		bar.fit(k)
		# 条按栏宽伸缩；数值压在条内右端，不另占宽度。
		bar.bar_width(0)
		bar.bar_height(28 * k)
		bar.write_inside(HORIZONTAL_ALIGNMENT_RIGHT, 12 * k)
		bar.custom_minimum_size.x = 0
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line: HBoxContainer = bar.get_parent() as HBoxContainer
		line.add_theme_constant_override(&"separation", roundi(8 * k))


func show_unit(unit: CombatHudUnit, title: String, face: Texture2D) -> void:
	visible = unit != null
	if unit == null:
		return
	name_label.text = title
	TextFit.refresh(name_label)
	portrait.texture = face
	var values: Array[Vector2i] = [
		Vector2i(unit.durability, unit.max_durability),
		Vector2i(unit.crew, unit.max_crew),
		Vector2i(unit.cannons, unit.max_cannons),
	]
	for index: int in bars.size():
		bars[index].set_value(values[index].x, values[index].y)
