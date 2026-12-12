# 验收：无（A2 海上 10、11、12 定稿帧 B 版：遭遇卡）
# 遭遇卡：羊皮纸面板加卷轴标题“遭遇舰队”，提督圆像章、国旗小旗、姓名、国名与舰队类别、活动船的船型卡。
# 横排（row）放底部或对白框上方，船型卡排在右侧；竖排（column）放右上，船型卡在“船型”表头下换行排。
# 只画，不接输入；内容由 EncounterSummary 给。
class_name HdEncounterCard
extends PanelContainer

## 1920 设计值。
const PAD: Vector2 = Vector2(24, 20)
const MEDAL: float = 120.0
const FACE_RATIO: float = 0.74
const FLAG: Vector2 = Vector2(66, 44)
const NAME_SIZE: int = 32
const LINE_SIZE: int = 26
const SHIP: Vector2 = Vector2(120, 90)
const SHIP_NAME: int = 22
const SHIP_GAP: float = 20.0
const TITLE_SIZE: int = 30
const TITLE_HEIGHT: float = 56.0
## 横排、竖排各最多并列几张船型卡（都只排一行，卡不往高里长）；放不下的写“另有 N 艘”。
const ROW_SHIPS: int = 4
const COLUMN_SHIPS: int = 3

var title: Label
var name_label: Label
var kind_label: Label
## 侦察时的补充行（速度、航向）；没有时收起。
var extra_label: Label
var flag: TextureRect
var portrait: TextureRect
var ships: Container
var more_label: Label
var _medal: TextureRect
var _clip: Control
var _body: BoxContainer
var _head_rule: Label
var _column: bool = false


func _init() -> void:
	name = "HdEncounterCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title = Label.new()
	title.name = "Title"
	title.top_level = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(title)
	_body = BoxContainer.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	var who: HBoxContainer = HBoxContainer.new()
	who.name = "Who"
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(who)
	var slot: Control = Control.new()
	slot.name = "Medal"
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.add_child(slot)
	# 像章内腔透明：头像垫在下面按圆裁角，再盖像章（同舰队栏）。
	_clip = Control.new()
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.draw.connect(
		func() -> void: _clip.draw_circle(_clip.size * 0.5, _clip.size.x * 0.5, Color.WHITE)
	)
	slot.add_child(_clip)
	portrait = _picture(TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clip.add_child(portrait)
	_medal = _picture(TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	slot.add_child(_medal)
	var lines: VBoxContainer = VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.add_child(lines)
	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(top)
	flag = _picture(TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	flag.name = "Flag"
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(flag)
	name_label = _label(top)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	kind_label = _label(lines)
	extra_label = _label(lines)
	var fleet: VBoxContainer = VBoxContainer.new()
	fleet.name = "Fleet"
	fleet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(fleet)
	_head_rule = _label(fleet)
	ships = HFlowContainer.new()
	ships.name = "Ships"
	ships.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fleet.add_child(ships)
	more_label = _label(fleet)
	more_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hide()


## 卡上放不下、要写进“另有 N 艘”的船数。
static func hidden_ships(count: int, column: bool) -> int:
	return maxi(0, count - (COLUMN_SHIPS if column else ROW_SHIPS))


## summary 见 EncounterSummary.of；texts：heading 卷轴标题、ship_head 竖排“船型”表头、more “另有 N 艘”（已排好）。
func show_card(
	summary: Dictionary, art: ArtResolver, k: float, column: bool, texts: Dictionary
) -> void:
	_column = column
	_body.vertical = column
	_body.add_theme_constant_override(&"separation", roundi((16 if column else 32) * k))
	if HdWidgets.has_cut(art, "panel.s"):
		var pad: Vector2 = Vector2(PAD.x, PAD.y + TITLE_HEIGHT * 0.5)
		var paper: StyleBoxTexture = HdPaper.panel(art, k, pad)
		paper.content_margin_bottom = PAD.y * k
		add_theme_stylebox_override(&"panel", paper)
	title.text = texts.get("heading", "")
	if HdWidgets.has_cut(art, "panel.title_scroll"):
		title.add_theme_stylebox_override(&"normal", HdPaper.scroll(art, k))
	ParchmentSkin.text(title, ParchmentSkin.INK, TextFit.font_size(TITLE_SIZE, k), true)
	var side: float = MEDAL * k
	var slot: Control = _medal.get_parent() as Control
	slot.custom_minimum_size = Vector2.ONE * side
	_medal.size = Vector2.ONE * side
	_medal.texture = UiSkinHd.texture(art, "portrait.medal_round")
	var face: float = side * FACE_RATIO
	_clip.position = Vector2.ONE * (side - face) * 0.5
	_clip.size = Vector2.ONE * face
	_clip.queue_redraw()
	(slot.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", roundi(20 * k))
	var face_texture: Texture2D = summary.get("face")
	portrait.texture = face_texture
	flag.custom_minimum_size = FLAG * k
	var flag_key: String = summary.get("flag", "unknown")
	flag.texture = UiSkinHd.texture(art, "flag." + flag_key)
	(flag.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", roundi(14 * k))
	name_label.text = summary.get("name", "")
	if not column:
		TextFit.release(name_label)
	var name_size: int = TextFit.font_size(NAME_SIZE, k)
	ParchmentSkin.text(name_label, ParchmentSkin.INK, name_size, true)
	# 竖排卡宽度固定：名字长了先缩字，缩到下限还放不下才截尾。横排卡跟着名字加宽，整名显示。
	if column:
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# 同一张卡反复开：传原字号，否则每开一次长名就再缩一档，短名也恢复不了。
		TextFit.apply(name_label, TextFit.Mode.SHRINK, TextFit.SHRINK_FLOOR, name_size)
	else:
		name_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var nation: String = summary.get("nation", "")
	var kind: String = summary.get("kind", "")
	kind_label.text = nation if kind.is_empty() else "%s　%s" % [nation, kind]
	ParchmentSkin.text(kind_label, ParchmentSkin.INK, TextFit.font_size(LINE_SIZE, k))
	set_extra("", k)
	_head_rule.text = texts.get("ship_head", "")
	_head_rule.visible = column and not _head_rule.text.is_empty()
	ParchmentSkin.text(_head_rule, ParchmentSkin.MUTED, TextFit.font_size(SHIP_NAME, k), true)
	if _head_rule.visible and HdWidgets.has_cut(art, "list.row.hover"):
		_head_rule.add_theme_stylebox_override(&"normal", HdPaper.row(art, "list.row.hover", k, 12))
	var list: Array = summary.get("ships", [])
	var more: String = texts.get("more", "")
	_ships(list, art, k, more)
	show()
	_place_title.call_deferred(k)


## 侦察情报的补充行（“速度 4 节 · 航向 东北”）；空串收起。
func set_extra(text: String, k: float) -> void:
	extra_label.text = text
	extra_label.visible = not text.is_empty()
	ParchmentSkin.text(extra_label, ParchmentSkin.MUTED, TextFit.font_size(SHIP_NAME, k))


func is_column() -> bool:
	return _column


func _ships(list: Array, art: ArtResolver, k: float, more: String) -> void:
	for child: Node in ships.get_children():
		ships.remove_child(child)
		child.queue_free()
	ships.add_theme_constant_override(&"h_separation", roundi(SHIP_GAP * k))
	ships.add_theme_constant_override(&"v_separation", roundi(10 * k))
	var per_row: int = COLUMN_SHIPS if _column else ROW_SHIPS
	var limit: int = per_row
	var shown: int = mini(list.size(), limit)
	# 流式容器在横排里只会报一张卡的最小宽：按一行的张数给足宽度，船型卡才并排。
	var across: int = clampi(shown, 1, per_row)
	ships.custom_minimum_size.x = (SHIP.x * across + SHIP_GAP * (across - 1)) * k
	for index: int in shown:
		var entry: Dictionary = list[index]
		var cell: VBoxContainer = VBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_constant_override(&"separation", roundi(4 * k))
		var picture: TextureRect = _picture(TextureRect.STRETCH_KEEP_ASPECT_COVERED)
		picture.custom_minimum_size = SHIP * k
		var type_id: int = entry.get("type_id", -1)
		var id: StringName = StringName("original:ship_type:%d:card" % type_id)
		if art != null and not art.asset_path(id, &"shared").is_empty():
			picture.texture = art.resolve(id, &"shared") as Texture2D
		cell.add_child(picture)
		var caption: Label = _label(cell)
		caption.text = entry.get("name", "")
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.custom_minimum_size.x = SHIP.x * k
		caption.clip_text = true
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		ParchmentSkin.text(caption, ParchmentSkin.INK, TextFit.font_size(SHIP_NAME, k))
		ships.add_child(cell)
	more_label.visible = list.size() > shown and not more.is_empty()
	if more_label.visible:
		more_label.text = more
		ParchmentSkin.text(more_label, ParchmentSkin.MUTED, TextFit.font_size(SHIP_NAME, k))


## 卷轴标题骑在面板顶边上，居中。
func _place_title(k: float) -> void:
	if not is_inside_tree():
		return
	title.reset_size()
	var width: float = title.get_combined_minimum_size().x
	title.size = Vector2(width, TITLE_HEIGHT * k)
	title.global_position = (
		global_position + Vector2((size.x - width) * 0.5, -TITLE_HEIGHT * k * 0.5)
	)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and title != null:
		title.visible = is_visible_in_tree()
	elif what == NOTIFICATION_RESIZED and title != null and is_visible_in_tree():
		_place_title.call_deferred(UiScale.factor / 1.5)


func _picture(mode: TextureRect.StretchMode) -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = mode
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


func _label(parent: Node) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
