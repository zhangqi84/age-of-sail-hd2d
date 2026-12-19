# 单挑甲板读招的牌说明卡（原型 B/06 右下，用户 11-10：不要简陋的文字框）：木框羊皮纸卡（切图 detail_card），
# 深棕标题条里写牌名（浅色字，照原型的例外；条按牌名行高加高，主导 11-20）。横向紧凑版（主导 11-10：卡摆在牌上方，压扁才不挡人）：
# 属性并成一行“速度 快 · 射程 2 步 · 推动 2”（够不着时行首加红签、整卡压暗）；“克”墨绿小签、“怕”暗红小签
# 各一行，两者都短时并成一行；有“效果”再一行；名器或特技改了牌时加紫色小签（“圣骑士剑：速度 慢→中”）。
# 1080 下卡高约 150 以内（正文最多 4 行）、宽约 420。圆钮（上前、后退、特技、奥义）共用。
# 正文字号不低于 16（720 档按 16 算）。取不到切图时退回平涂羊皮纸。
class_name HdDuelDeckDetail
extends PanelContainer

## 设计宽度（1920 下）；内容更宽时随内容加宽。
const WIDTH: float = 520.0
## 切图再缩一些（2560 尺度 × 0.38），边框和标题条都压薄。
const ART_SCALE: float = 0.38
## 标题条在切图里的上下沿（切图像素）。
const BAR: Vector2 = Vector2(26, 90)
## 标题条里铜钉以下、金线以上的一段（切图像素）：只拉这段，铜钉、金线不变形。
const BAND_FROM: float = 52.0
const BAND_TO: float = 84.0
const CREAM: Color = Color("f3e6c8")
## 正文字号（设计像素）与下限（屏幕像素）：1280 档也要读得清（主导 11-20）。
const BODY: float = 26.0
const MIN_BODY: int = 18
## 克、怕两串的字数合计不超过这个就并成一行。
const ONE_LINE_BEATS: int = 12

## 要让开的屏幕矩形（单挑视图给：两人身体在屏幕上的范围），返回 Array[Rect2]；不设时不让。
var avoid: Callable
var _title: Label
var _rows: VBoxContainer
var _rule: TextureRect
var _beats: VBoxContainer
var _mods: HFlowContainer
var _note: Label
var _far: Label
var _column: VBoxContainer
var _k: float = 1.0
## 下沿指向悬停那张牌（或圆钮）的小尖角；不是 Control，容器不会去排它。
var _tip: Polygon2D
var _tip_edge: Polygon2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column = VBoxContainer.new()
	_column.add_theme_constant_override(&"separation", 2)
	add_child(_column)
	_title = _text(30, CREAM)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_column.add_child(_title)
	_far = _tag("tag_reach", CREAM)
	_far.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override(&"separation", 2)
	_column.add_child(_rows)
	_note = _text(BODY, HdDuelDeckBoard.DARK_INK)
	_column.add_child(_note)
	_rule = TextureRect.new()
	_rule.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rule.stretch_mode = TextureRect.STRETCH_SCALE
	_rule.texture = HdDuelDeckArt.tex("detail_rule")
	_column.add_child(_rule)
	_beats = VBoxContainer.new()
	_beats.add_theme_constant_override(&"separation", 2)
	_column.add_child(_beats)
	_mods = HFlowContainer.new()
	_column.add_child(_mods)
	_tip = Polygon2D.new()
	_tip.color = Color("b8913f")
	add_child(_tip)
	_tip_edge = Polygon2D.new()
	_tip_edge.color = Color("4a2e18")
	add_child(_tip_edge)
	move_child(_tip_edge, _tip.get_index())
	hide()


func _notification(what: int) -> void:
	# 够不着签没挂在树上时要自己释放。
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_far) and _far.get_parent() == null:
		_far.free()


## 小尖角放在卡下沿、横向位置 x（本地坐标，夹在两侧圆角之内）。
## 卡左上角 at 处会压到 avoid 里的人物时，横向挪开：先试人物右边，放不下再试左边，都放不下就不动
## （主导 11-20：说明卡别压到若昂的脚）。margin 为屏幕左右留边。
func clear_of(at: Vector2, margin: float) -> Vector2:
	if not avoid.is_valid():
		return at
	var box: Rect2 = Rect2(at, get_combined_minimum_size())
	var screen: float = get_viewport_rect().size.x
	var gap: float = 12.0 * _k
	var rects: Array = avoid.call()
	for item: Variant in rects:
		var body: Rect2 = item
		if not box.intersects(body):
			continue
		if body.end.x + gap + box.size.x <= screen - margin:
			box.position.x = body.end.x + gap
		elif body.position.x - gap - box.size.x >= margin:
			box.position.x = body.position.x - gap - box.size.x
	return box.position


func point_at(x: float) -> void:
	var half: float = 16.0 * _k
	var tall: float = 18.0 * _k
	var edge: float = 40.0 * _k
	var at: float = clampf(x, edge, maxf(edge, size.x - edge))
	var base: float = size.y - 6.0 * _k
	# 黄铜尖角，外圈深棕描边（和卡框同色系）。
	var rim: float = 3.0 * _k
	_tip_edge.polygon = PackedVector2Array(
		[
			Vector2(at - half - rim, base - rim),
			Vector2(at + half + rim, base - rim),
			Vector2(at, base + tall + rim)
		]
	)
	_tip.polygon = PackedVector2Array(
		[Vector2(at - half, base), Vector2(at + half, base), Vector2(at, base + tall)]
	)


## rows 为 [标签, 数值] 对；counter、weak 为克、怕的牌名串（空则不显示那一行）；mods 为紫色小签；
## far 非空时整卡压暗并加红签；note 为没有属性时的一句说明（特技、走步）。
func show_card(
	title: String,
	rows: Array,
	beats: Array[String],
	mods: Array[String],
	far: String,
	note: String,
	k: float
) -> void:
	_k = k
	_title.text = title
	# 先摘下再释放：只 queue_free 的话旧行在这一帧还算进最小高度，卡会被撑高。够不着签复用，先摘出来。
	if _far.get_parent() != null:
		_far.get_parent().remove_child(_far)
	for child: Node in _rows.get_children() + _beats.get_children() + _mods.get_children():
		child.get_parent().remove_child(child)
		child.queue_free()
	var effect_label: String = ""
	var parts: PackedStringArray = []
	var effect_rows: Array = []
	for pair: Variant in rows:
		var cells: Array = pair
		if cells.size() >= 3 and cells[2] == true:
			effect_rows.append(cells)
		else:
			parts.append("%s %s" % [cells[0], cells[1]])
	# 第一行：够不着签 + 属性并成一行。
	_far.text = far
	if not parts.is_empty() or not far.is_empty():
		var line: HBoxContainer = _line(k)
		if not far.is_empty():
			line.add_child(_far)
		if not parts.is_empty():
			line.add_child(_text(BODY, HdDuelDeckBoard.DARK_INK, "  ·  ".join(parts)))
		_rows.add_child(line)
	for cells: Variant in effect_rows:
		var effect: Array = cells
		effect_label = str(effect[0])
		var line: HBoxContainer = _line(k)
		line.add_child(_text(BODY, Color("6b4a2c"), effect_label))
		line.add_child(_text(BODY, HdDuelDeckBoard.DARK_INK, str(effect[1])))
		_rows.add_child(line)
	_rows.visible = _rows.get_child_count() > 0
	# beats：[克的牌, 怕的牌, 克签字, 怕签字]；两串都短时并成一行。
	if beats.size() >= 4:
		var short: bool = beats[0].length() + beats[1].length() <= ONE_LINE_BEATS
		var shared: HBoxContainer = null
		for side: int in 2:
			if beats[side].is_empty():
				continue
			var line: HBoxContainer = shared if shared != null else _line(k)
			if line.get_child_count() > 0:
				line.add_child(_text(BODY, HdDuelDeckBoard.DARK_INK, " "))
			line.add_child(_tag("tag_counter" if side == 0 else "tag_weak", CREAM, beats[side + 2]))
			line.add_child(_text(BODY, HdDuelDeckBoard.DARK_INK, beats[side]))
			if line.get_parent() == null:
				_beats.add_child(line)
			shared = line if short else null
	_beats.visible = _beats.get_child_count() > 0
	for text: String in mods:
		var tag: Label = _tag("trigger_tag", Color.WHITE, text)
		_mods.add_child(tag)
	_mods.visible = not mods.is_empty()
	_note.text = note
	_note.visible = not note.is_empty()
	_rule.visible = false
	modulate = Color(0.78, 0.78, 0.78) if not far.is_empty() else Color.WHITE
	_restyle()
	show()


func _restyle() -> void:
	var k: float = _k
	var style: StyleBox = HdDuelDeckFrame.flat_paper(10)
	var art: HdDuelDeckNine = HdDuelDeckArt.nine("detail_card", k * ART_SCALE / 0.75)
	var scale_px: float = HdDuelDeckArt.DESIGN_RATIO * k * ART_SCALE / 0.75
	if art != null:
		art.content_margin_left = 64 * scale_px
		art.content_margin_right = 64 * scale_px
		# 切图标题条按卡的缩放只有约 24 像素高，放不下牌名（主导 11-20）：条里铜钉以下那段
		# 纵向拉高到牌名的行高，牌名浅米黄字写在条上。
		var line: float = _title.get_theme_font(&"font").get_height(_title_points())
		var bar: float = maxf((BAR.y - BAR.x) * scale_px, line + 6 * k)
		art.band_from = BAND_FROM
		art.band_to = BAND_TO
		art.band_height = bar - (BAND_FROM - BAR.x) * scale_px
		art.content_margin_top = BAR.x * scale_px
		_title.custom_minimum_size.y = bar
		# 下沿留出切图底框（64 像素）再空一点，末行不压框。
		art.content_margin_bottom = 70 * scale_px
		style = art
	add_theme_stylebox_override(&"panel", style)
	_rule.custom_minimum_size = Vector2(0, maxf(2.0, 6 * scale_px))
	custom_minimum_size.x = WIDTH * k
	_mods.add_theme_constant_override(&"h_separation", roundi(6 * k))
	_scale_fonts(self)
	reset_size()


## 牌名的屏幕字号（与 _scale_fonts 同一算法）。
func _title_points() -> int:
	return maxi(MIN_BODY, roundi(30 * _k))


func _line(k: float) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", roundi(6 * k))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _scale_fonts(node: Node) -> void:
	for child: Node in node.get_children():
		var label: Label = child as Label
		if label != null and label.has_meta(&"pt"):
			var points: float = label.get_meta(&"pt")
			label.add_theme_font_size_override(&"font_size", maxi(MIN_BODY, roundi(points * _k)))
			if label.has_meta(&"tag"):
				_dress_tag(label)
		_scale_fonts(child)


func _text(points: float, color: Color, text: String = "") -> Label:
	var label: Label = Label.new()
	label.text = text
	label.set_meta(&"pt", points)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## 小签：切图九宫底（克、怕、够不着、紫色效果），字居中。
func _tag(art: String, color: Color, text: String = "") -> Label:
	var label: Label = _text(22, color, text)
	label.set_meta(&"tag", art)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dress_tag(label)
	return label


func _dress_tag(label: Label) -> void:
	var art: String = label.get_meta(&"tag")
	var fallback: StyleBoxFlat = StyleBoxFlat.new()
	var colors: Dictionary = {
		"tag_counter": Color("3f5f3a"),
		"tag_weak": Color("7a2a22"),
		"tag_reach": Color("b8483a"),
		"trigger_tag": HdDuelDeckBoard.PURPLE,
	}
	fallback.bg_color = colors.get(art, HdDuelDeckBoard.PURPLE)
	fallback.set_corner_radius_all(6)
	var pad: Array = [10, 0, 10, 1]
	label.add_theme_stylebox_override(
		&"normal", HdDuelDeckFrame.cut(art, _k, pad, fallback, 0.0, ART_SCALE / 0.75)
	)


## 按内容行整理说明卡要写的东西：rows、beats、mods、far、note（show_facts 用）。
## base 为改牌前的原样（内容表），用来写“速度 慢→中”。
static func facts(
	table: DeckDuelCatalog,
	row: Dictionary,
	base: Dictionary,
	key: StringName,
	far: bool,
	distance: int = 0
) -> Dictionary:
	var rows: Array = []
	var note: String = ""
	match DeckDuelRules.kind(row):
		DeckDuelRules.ATTACK:
			rows = [
				[table.say("ui", "label_speed"), _speed_word(table, row)],
				[
					table.say("ui", "label_reach"),
					table.say("ui", "reach_steps", [DeckDuelCatalog.number(row, "reach")])
				],
				[table.say("ui", "label_push"), str(DeckDuelCatalog.number(row, "push"))],
			]
		DeckDuelRules.GUARD:
			rows = [[table.say("ui", "label_counter"), str(DeckDuelCatalog.number(row, "counter"))]]
		DeckDuelRules.DODGE:
			note = table.say("ui", "detail_dodge")
	# 特殊效果一行（奥义、专属牌没有克怕关系时靠这一行说清楚）：破防加内容表 effects 里有的标记。
	var effects: PackedStringArray = []
	if DeckDuelSide.flag(row, "break"):
		effects.append(table.say("ui", "effect_break"))
	var named: Dictionary = _text_table(table, "effects")
	for field: Variant in row.keys():
		var flag: String = str(field)
		if named.has(flag) and DeckDuelSide.flag(row, flag):
			effects.append(str(named[flag]))
	if not effects.is_empty():
		rows.append([table.say("ui", "label_effect"), "；".join(effects), true])
	var counter: String = str(_ui_table(table, "counters").get(String(key), ""))
	var weak: String = str(_ui_table(table, "weak").get(String(key), ""))
	var beats: Array[String] = []
	if not counter.is_empty() or not weak.is_empty():
		beats = [counter, weak, table.say("ui", "tag_counter"), table.say("ui", "tag_weak")]
	var mods: Array[String] = []
	var sources: PackedStringArray = []
	var by: Variant = row.get("boosted_by", [])
	if by is Array:
		for name: Variant in by:
			sources.append(str(name))
	var who: String = "、".join(sources)
	if not base.is_empty() and not who.is_empty():
		for field: String in ["speed", "reach", "push"]:
			var before: int = DeckDuelCatalog.number(base, field)
			var after: int = DeckDuelCatalog.number(row, field)
			if before == after:
				continue
			var label: String = table.say("ui", "label_" + field)
			var old_text: String = str(before)
			var new_text: String = str(after)
			if field == "speed":
				old_text = _speed_word(table, base)
				new_text = _speed_word(table, row)
			mods.append(table.say("ui", "mod_change", [who, label, old_text, new_text]))
		if DeckDuelSide.flag(row, "break") and not DeckDuelSide.flag(base, "break"):
			mods.append(table.say("ui", "mod_flag", [who, table.say("ui", "label_break")]))
	var far_text: String = ""
	if far:
		var reach: int = DeckDuelCatalog.number(row, "reach")
		far_text = table.say("ui", "unreachable")
		var hint_key: String = (
			"unreachable_far_hint" if distance > 0 and reach < distance - 1 else "unreachable_hint"
		)
		note = table.say("ui", hint_key, [reach])
	return {"rows": rows, "beats": beats, "mods": mods, "far": far_text, "note": note}


## 显示 facts() 整理好的内容。
func show_facts(title: String, info: Dictionary, k: float) -> void:
	var beats: Array[String] = []
	var mods: Array[String] = []
	var rows: Array = []
	var raw: Variant = info.get("beats", [])
	if raw is Array:
		var beat_list: Array = raw
		beats.assign(beat_list)
	raw = info.get("mods", [])
	if raw is Array:
		var mod_list: Array = raw
		mods.assign(mod_list)
	raw = info.get("rows", [])
	if raw is Array:
		rows = raw
	show_card(title, rows, beats, mods, str(info.get("far", "")), str(info.get("note", "")), k)


static func _speed_word(table: DeckDuelCatalog, row: Dictionary) -> String:
	var speed: int = DeckDuelCatalog.number(row, "speed")
	var words: Variant = _ui_value(table, "speed_words")
	if words is Array:
		var list: Array = words
		if not list.is_empty():
			return str(list[clampi(speed - 1, 0, list.size() - 1)])
	return str(speed)


## 内容表 text 下的一张表（effects）；没有时为空。
static func _text_table(table: DeckDuelCatalog, name: String) -> Dictionary:
	var part: Variant = table.text.get(name, {})
	if part is Dictionary:
		return part
	return {}


## 牌面底部一行：速、距、推（守牌写反推），每个数字都带含义字（RC-265）。
## compact 为小牌用的窄版（空格分隔，主导 11-20）。
static func stats(catalog: DeckDuelCatalog, row: Dictionary, compact: bool = false) -> String:
	match DeckDuelRules.kind(row):
		DeckDuelRules.ATTACK:
			var numbers: Array = [
				DeckDuelCatalog.number(row, "speed"),
				DeckDuelCatalog.number(row, "reach"),
				DeckDuelCatalog.number(row, "push"),
			]
			return catalog.say("ui", "stats_compact" if compact else "stats_short", numbers)
		DeckDuelRules.GUARD:
			return catalog.say("ui", "counter_short", [DeckDuelCatalog.number(row, "counter")])
	return ""


## 攻牌射程小于当前距离：出了会落空。
static func is_far(row: Dictionary, distance: int) -> bool:
	return (
		DeckDuelRules.kind(row) == DeckDuelRules.ATTACK
		and DeckDuelCatalog.number(row, "reach") < distance
	)


## 内容表 text.ui 里的一张子表（counters、weak）；没有时为空。
static func _ui_table(table: DeckDuelCatalog, name: String) -> Dictionary:
	var part: Variant = _ui_value(table, name)
	if part is Dictionary:
		return part
	return {}


static func _ui_value(table: DeckDuelCatalog, name: String) -> Variant:
	var ui: Variant = table.text.get("ui", {})
	if ui is Dictionary:
		var lines: Dictionary = ui
		return lines.get(name)
	return null
