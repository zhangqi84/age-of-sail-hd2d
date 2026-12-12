# 单挑甲板读招（docs/design/duel-deck.md §9，用户 2026-11-10 选 B 羊皮纸方案）的一张牌。
# 牌面与牌背用美术切图（HdDuelDeckArt，card/ 400×560）；牌名、带含义标签的数字、类别小标由引擎写在切图分区里
# （牌名区 0–20%、属性区 70–92%）。取不到切图时退回占位画法（羊皮纸平涂、类别剪影占位、深红罗盘牌背）。
# 状态：悬停抬起放大、选中金光、够不着灰显、专属与强化紫框、同名叠放角标、亮牌胜负（金光或变暗）。
# 尺寸、位置、旋转由手牌扇形或界面按设计稿缩放后设置，牌自己只按 size 画。
class_name HdDuelDeckCard
extends Control

## 双击或在已选中的牌上再点一次：直接出。
signal picked(card: HdDuelDeckCard, quick: bool)
signal pointed(card: HdDuelDeckCard, inside: bool)

const FACE: Color = Color("e9d6ab")
const FACE_EDGE: Color = Color("7a5532")
const INK: Color = Color("2a1d12")
const BACK: Color = Color("6e1f1c")
const BACK_EDGE: Color = Color("c9a45c")
const GOLD: Color = Color("f2c14e")
const PURPLE: Color = Color("8a4fd0")
const SHADE: Color = Color(0, 0, 0, 0.35)
const BACK_ART: String = "card/back"
## “你出／对手出”小签的切图与字号（设计像素，按牌宽换算）。
const WHO_ART: String = "stance_tag"
const WHO_PT: float = 26.0
## 牌框圆角（切图外沿约为牌宽 7%）。
const CORNER: float = 0.07
## 数字一行的上沿（牌高比例），下面垫半透明羊皮纸条。
const STATS_TOP: float = 0.755
## 小牌（720 档）：最小字号比 9% 的格子高，数字行与类别小标按字的实际高度从牌框内沿往上排，
## 让出一点剑术图谱人物脚下，两行都不压框（主导 11-20：1280 下速·距·推要完整显示、“攻”不许被裁）。
## 牌面切图羊皮纸内沿（牌高比例），往里再留一点。
const INNER_BOTTOM: float = 0.935
## 牌面切图里剑术图谱人物所在的一段（牌高比例，所有招式图一致）与左右取用范围（牌宽比例，羊皮纸以内）。
## 小牌把这段缩到 FIGURE_SMALL、顶对齐原处，脚底落在数字行之上（主导 11-20：别像人物被齐踝切掉）。
const FIGURE_ROWS: Vector2 = Vector2(0.2196, 0.7375)
const FIGURE_COLS: Vector2 = Vector2(0.1, 0.9)
const FIGURE_SMALL: float = 0.88
## 牌宽比设计稿小于这个（已出那排小牌）就不写数字行。
const STATS_MIN_UNIT: float = 0.6
## 设计稿里手牌的大小（1920×1080 下），比例同切图 400×560。
const BASE: Vector2 = Vector2(200, 280)

## 这张牌对应 spec.actions 的下标；够不着的牌为 -1。
var action: int = -1
var key: StringName = &""
var category: StringName = &""
var back: bool = true
var hovered: bool = false
var selected: bool = false
## 不能出（手里有但这一手不许出，如被封了架）：灰显、选不中。
var locked: bool = false
## 够不着（攻牌射程小于当前距离）：照样能出（会落空），半灰并写“够不着”。
var far: bool = false
## 不能出时盖的暗色浓度：线描牌面下 0.5 与“够不着”的冷灰分不开，用户 11-12 定加深到 0.65
## （亮牌输的那张同用）；新手引导另有整屏压暗，这里会减轻，线描招式仍认得出。
var lock_dim: float = 0.65
## 够不着那层冷灰的不透明度。
var far_dim: float = 0.55
var special: bool = false
## 亮牌胜负：1 赢（金光）、-1 输（变暗）、0 不标。输的那张压暗后牌名改浅色，暗底上仍读得清（B/09）。
var outcome: int = 0:
	set(value):
		outcome = value
		if _title != null:
			_title.add_theme_color_override(&"font_color", Color("f3e6c8") if value < 0 else INK)
		queue_redraw()
var _title: Label
var _stats: Label
## 数字一行的两种写法：设计尺寸用间隔号版，小牌用空格分隔的窄版（主导 11-20）。
var _stats_full: String = ""
var _stats_compact: String = ""
## 数字一行垫底条的上沿与高（本地坐标，只用 y 与高），_arrange 算好给 _draw 用。
var _stats_band: Rect2 = Rect2()
var _badge: Label
var _note: Label
var _who: Label
var _kind: Label
## 贴图在建牌时就载入：在 _draw 里才首次载入时，那一帧画成白块且之后不再重画。
var _back_art: Texture2D
var _face_art: Texture2D
## 与牌面同框的空白牌（招式图都是把人物画在它上面）：小牌缩人物时先用它盖住原处的人物。
var _blank_art: Texture2D
## 翻面动效：横向压扁比例（1 为正常）；_covered 为正面已填好但暂时扣着（理牌时依次翻开）。
var _squash: float = 1.0:
	set(value):
		_squash = value
		queue_redraw()
var _covered: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_back_art = HdDuelDeckArt.tex(BACK_ART)
	_title = _text(30, INK)
	_stats = _text(21, INK)
	_badge = _text(20, INK)
	_note = _text(24, Color("f3e6c8"))
	_who = _text(30, Color("f3e6c8"))
	_kind = _text(17, Color("6b4a2c"))
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for label: Label in [_title, _stats, _badge, _note, _who, _kind]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
	mouse_entered.connect(func() -> void: pointed.emit(self, true))
	mouse_exited.connect(func() -> void: pointed.emit(self, false))
	resized.connect(_arrange)


func _ready() -> void:
	_arrange()


## 翻成正面：牌名、数字一行（RC-265 每个数字带含义；小牌用 dress 时备好的窄版）、
## 同名张数、够不着的说明。
func show_face(title: String, stats: String, count: int, note: String = "") -> void:
	back = false
	_title.text = title
	_stats_full = stats
	if stats.is_empty() or _stats_compact.is_empty():
		_stats_compact = stats
	_stats.text = stats
	_badge.text = "×%d" % count if count > 1 else ""
	_note.text = note
	_arrange()
	queue_redraw()


func show_back() -> void:
	back = true
	_title.text = ""
	_stats.text = ""
	_stats_full = ""
	_stats_compact = ""
	_badge.text = ""
	_note.text = ""
	_note.hide()
	_kind.text = ""
	queue_redraw()


## 按牌键和内容行配牌面：类别、切图、下沿类别小标（special 先设好）。
func dress(card_key: StringName, row: Dictionary, table: DeckDuelCatalog) -> void:
	key = card_key
	_stats_compact = HdDuelDeckDetail.stats(table, row, true)
	category = DeckDuelAi.category(row)
	var kind_text: String = ""
	if table != null:
		kind_text = table.say("ui", "kind_" + DeckDuelRules.kind(row))
	set_art(HdDuelDeckArt.card_face(card_key, row, special), kind_text)


## 亮牌只拿到显示名：按名字回查牌键配牌面（切图、类别），查不到算攻牌、空白框。
## own 为我方这一手的牌表（spec.cards）；对手的专属牌、奥义按内容表各主角的条目查。
func dress_named(title: String, own: Dictionary, table: DeckDuelCatalog) -> void:
	var tables: Array[Dictionary] = [own]
	if table != null:
		tables.append(table.cards)
		for hero: Variant in table.heroes.values():
			if hero is Dictionary:
				var rows: Dictionary = hero
				tables.append(
					{
						DeckDuelSide.EXCLUSIVE: rows.get("exclusive", {}),
						DeckDuelSide.ULTIMATE: rows.get("secret", {})
					}
				)
	for rows: Dictionary in tables:
		for card_key: Variant in rows:
			var row: Dictionary = rows[card_key]
			if str(row.get("name", "")) == title:
				special = card_key in [DeckDuelSide.EXCLUSIVE, DeckDuelSide.ULTIMATE]
				dress(StringName(str(card_key)), row, table)
				return
	dress(&"", {"kind": "attack"}, table)


## 牌面切图（名字见 HdDuelDeckArt.card_face）与下沿类别小标“攻 / 守 / 闪”。
func set_art(face: String, kind_text: String = "") -> void:
	_face_art = HdDuelDeckArt.tex(face)
	var blank: String = "card/blank"
	if face.begins_with("card/ex_"):
		blank = "card/blank_ex"
	elif face.begins_with("card/ult"):
		blank = "card/blank_ult"
	_blank_art = null if face.begins_with("card/blank") else HdDuelDeckArt.tex(blank)
	_kind.text = kind_text
	queue_redraw()


## 翻面动效（约 0.16 秒，delay 后开始）：face_up 为真时把扣着的正面翻开，否则翻成牌背。
func flip_to(face_up: bool, delay: float = 0.0, speed: float = 1.0) -> Tween:
	if face_up:
		_covered = true
		_show_labels(false)
		queue_redraw()
	var tween: Tween = create_tween()
	tween.set_speed_scale(speed)
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_property(self, "_squash", 0.0, 0.08)
	tween.tween_callback(_flip_middle.bind(face_up))
	tween.tween_property(self, "_squash", 1.0, 0.08)
	return tween


func _flip_middle(face_up: bool) -> void:
	if face_up:
		_covered = false
		_show_labels(true)
	else:
		show_back()
	queue_redraw()


func _show_labels(on: bool) -> void:
	for label: Label in [_title, _stats, _badge, _note, _kind]:
		label.modulate.a = 1.0 if on else 0.0


## 亮牌区牌上方的“你出 / 对手出”。
func set_who(text: String) -> void:
	_who.text = text
	_arrange()


func set_state(on_hover: bool, on_select: bool) -> void:
	hovered = on_hover
	selected = on_select
	queue_redraw()


func title() -> String:
	return _title.text


func _gui_input(event: InputEvent) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	picked.emit(self, press.double_click)


func _arrange() -> void:
	var unit: float = size.x / BASE.x
	for pair: Array in [
		[_title, 30.0], [_stats, 19.0], [_badge, 20.0], [_note, 20.0], [_who, 30.0], [_kind, 16.0]
	]:
		var label: Label = pair[0]
		var points: float = pair[1]
		label.add_theme_font_size_override(
			&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(points * unit))
		)
	# 切图分区：牌名 0–20%（边框内约 4%–20%）；剑术图谱人物脚底到 74%，
	# 数字一行放在脚下留白 75.5–84.5%（垫半透明羊皮纸条），类别小标 85–92.5%，两行不挤（主导 11-10）。
	_title.position = Vector2(size.x * 0.08, size.y * 0.045)
	_title.size = Vector2(size.x * 0.84, size.y * 0.16)
	# 720 档也写数字行（主导 11-20 改 11-10 的做法）；只有已出那排小牌不写。
	_stats.visible = unit >= STATS_MIN_UNIT
	# “已出”等小牌：类别小标的格子远比最小字号矮，字会掉出牌框压到下面（用户 11-14 RC11），小牌不写。
	_kind.visible = size.y * 0.075 >= HdDuelDeckBoard.MIN_FONT * 0.6
	if unit >= 0.9:
		_stats.text = _stats_full
		_stats_band = Rect2(0, size.y * STATS_TOP, 0, size.y * 0.09)
		_kind.position = Vector2(size.x * 0.08, size.y * 0.85)
		_kind.size = Vector2(size.x * 0.84, size.y * 0.075)
	else:
		_stack_small()
	_stats.position = Vector2(size.x * 0.08, _stats_band.position.y)
	_stats.size = Vector2(size.x * 0.84, _stats_band.size.y)
	_badge.position = Vector2(size.x * 0.70, size.y * 0.19)
	_badge.size = Vector2(size.x * 0.26, size.y * 0.1)
	# “够不着”：红色小签（切图 tag_reach），牌面中部偏下，宽随字。
	_note.add_theme_stylebox_override(
		&"normal",
		HdDuelDeckFrame.cut("tag_reach", unit, [10, 2, 10, 3], _reach_fallback(), 0.0, 0.8)
	)
	_note.visible = not _note.text.is_empty()
	_note.size = Vector2.ZERO
	var tag: Vector2 = _note.get_combined_minimum_size()
	_note.size = tag
	_note.position = Vector2((size.x - tag.x) * 0.5, size.y * 0.58)
	_place_who(unit)


## 亮牌时牌上方的“你出／对手出”：带边小羊皮签（借起手标签的切图 stance_tag，底边正中的尖朝下抵住牌上沿，
## 定稿 B/09），深墨字、宽随字；切图不在时照旧浮字。
func _place_who(unit: float) -> void:
	_who.visible = not _who.text.is_empty()
	if not HdDuelDeckArt.has(WHO_ART):
		_who.position = Vector2(0, -size.y * 0.24)
		_who.size = Vector2(size.x, size.y * 0.2)
		return
	_who.add_theme_stylebox_override(
		&"normal",
		HdDuelDeckFrame.cut(WHO_ART, unit, [20, 4, 14, 16], StyleBoxEmpty.new(), 64.0, 0.56)
	)
	_who.add_theme_color_override(&"font_color", HdDuelDeckBoard.DARK_INK)
	_who.add_theme_color_override(&"font_shadow_color", Color.TRANSPARENT)
	_who.add_theme_constant_override(&"outline_size", 0)
	_who.add_theme_font_size_override(
		&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(WHO_PT * unit))
	)
	_who.size = Vector2.ZERO
	var tag: Vector2 = _who.get_combined_minimum_size()
	_who.size = tag
	_who.position = Vector2((size.x - tag.x) * 0.5, -tag.y + 3.0 * unit)


## 小牌：窄版数字行；类别小标贴羊皮纸内沿，数字行紧挨在它上面，高度都按字的实际高度。
func _stack_small() -> void:
	_stats.text = _stats_compact
	var floor_y: float = size.y * INNER_BOTTOM
	if _kind.visible and not _kind.text.is_empty():
		var tall: float = _kind.get_minimum_size().y
		_kind.position = Vector2(size.x * 0.08, floor_y - tall)
		_kind.size = Vector2(size.x * 0.84, tall)
		floor_y -= tall
	var line: float = _stats.get_minimum_size().y
	_stats_band = Rect2(0, floor_y - line, 0, line)


func _draw() -> void:
	if _squash < 1.0:
		draw_set_transform(Vector2(size.x * 0.5 * (1.0 - _squash), 0), 0.0, Vector2(_squash, 1))
	var area: Rect2 = Rect2(Vector2.ZERO, size)
	var unit: float = size.x / BASE.x
	_fill(Rect2(area.position + Vector2(5, 7) * unit, area.size), SHADE)
	if selected or outcome > 0:
		# 金光贴着牌外沿、与牌框同一圆角（主导 11-10：不另起方框）。亮牌赢的那张光更足（B/09）。
		var glow: float = 0.55 if outcome > 0 else 0.3
		var rings: int = 6 if outcome > 0 else 4
		for ring: int in rings:
			var fade: float = glow * (1.0 - float(ring) / rings)
			_outline(area.grow((3 + ring * 4) * unit), Color(GOLD, fade), 4 * unit)
	if back or _covered:
		_draw_back(area, unit)
	else:
		_draw_face(area, unit)
	if locked or outcome < 0:
		_fill(area, Color(0.1, 0.08, 0.06, lock_dim))
	elif far:
		# 够不着：整张压灰（偏冷灰，盖住羊皮纸的暖色），红签由 _note 盖在上面。
		_fill(area, Color(0.32, 0.31, 0.3, far_dim))
	if selected or outcome > 0:
		# 选中、亮牌赢的那张一律金框（盖在专属牌的紫框上），原位升起由手牌区做。
		_outline(area.grow(1.5 * unit), GOLD, 4 * unit)
	elif hovered:
		_outline(area.grow(1.5 * unit), Color(GOLD, 0.8), 2.5 * unit)


## 小牌：人物那一段先用空白牌同处盖掉，再把人物缩到 FIGURE_SMALL 画回去（顶对齐、水平居中）。
func _draw_small_figure() -> void:
	var source: Vector2 = _face_art.get_size()
	var tall: float = FIGURE_ROWS.y - FIGURE_ROWS.x
	var cover: Rect2 = Rect2(0, size.y * FIGURE_ROWS.x, size.x, size.y * tall)
	var from: Rect2 = Rect2(0, source.y * FIGURE_ROWS.x, source.x, source.y * tall)
	draw_texture_rect_region(_blank_art, cover, from)
	var wide: float = FIGURE_COLS.y - FIGURE_COLS.x
	var cut: Rect2 = Rect2(source.x * FIGURE_COLS.x, from.position.y, source.x * wide, from.size.y)
	var shown: Vector2 = Vector2(size.x * wide, size.y * tall) * FIGURE_SMALL
	var at: Vector2 = Vector2((size.x - shown.x) * 0.5, cover.position.y)
	draw_texture_rect_region(_face_art, Rect2(at, shown), cut)


## 小牌人物缩放后的脚底（本地 y），用例核对用。
func small_figure_bottom() -> float:
	return size.y * (FIGURE_ROWS.x + (FIGURE_ROWS.y - FIGURE_ROWS.x) * FIGURE_SMALL)


func _draw_face(area: Rect2, unit: float) -> void:
	if _face_art != null:
		draw_texture_rect(_face_art, area, false)
		if unit < 0.9 and _blank_art != null:
			_draw_small_figure()
		if _stats.visible and not _stats.text.is_empty():
			var band: Rect2 = _stats_band
			draw_rect(
				Rect2(size.x * 0.1, band.position.y, size.x * 0.8, band.size.y), Color(FACE, 0.82)
			)
		return
	draw_rect(area, FACE)
	draw_rect(area, PURPLE if special else FACE_EDGE, false, (7 if special else 4) * unit)
	var inner: Rect2 = area.grow(-10 * unit)
	draw_rect(inner, Color(FACE_EDGE, 0.5), false, 1.5 * unit)
	draw_line(
		Vector2(inner.position.x, size.y * 0.23),
		Vector2(inner.end.x, size.y * 0.23),
		Color(FACE_EDGE, 0.6),
		1.5 * unit
	)
	draw_line(
		Vector2(inner.position.x, size.y * 0.77),
		Vector2(inner.end.x, size.y * 0.77),
		Color(FACE_EDGE, 0.6),
		1.5 * unit
	)
	_draw_figure(Vector2(size.x * 0.5, size.y * 0.5), 46 * unit)
	# 四角铜钉（仿原型牌面）。
	for corner: Vector2 in [
		inner.position,
		Vector2(inner.end.x, inner.position.y),
		inner.end,
		Vector2(inner.position.x, inner.end.y)
	]:
		draw_circle(corner, 7 * unit, Color("b8913f"))
		draw_circle(corner, 3.5 * unit, Color("e8c66a"))


## 剪影占位：攻牌一把剑，守牌一面盾，走步一个箭头；正式剪影切图到了替换。
func _draw_figure(center: Vector2, radius: float) -> void:
	var ink: Color = Color(INK, 0.85)
	match category:
		&"guard":
			var shield: PackedVector2Array = [
				center + Vector2(-radius * 0.7, -radius * 0.7),
				center + Vector2(radius * 0.7, -radius * 0.7),
				center + Vector2(radius * 0.6, radius * 0.2),
				center + Vector2(0, radius * 0.85),
				center + Vector2(-radius * 0.6, radius * 0.2),
			]
			draw_colored_polygon(shield, ink)
		&"move":
			var arrow: PackedVector2Array = [
				center + Vector2(-radius * 0.8, -radius * 0.2),
				center + Vector2(radius * 0.1, -radius * 0.2),
				center + Vector2(radius * 0.1, -radius * 0.6),
				center + Vector2(radius * 0.85, 0),
				center + Vector2(radius * 0.1, radius * 0.6),
				center + Vector2(radius * 0.1, radius * 0.2),
				center + Vector2(-radius * 0.8, radius * 0.2),
			]
			draw_colored_polygon(arrow, ink)
		_:
			var tip: Vector2 = center + Vector2(radius * 0.8, -radius * 0.8)
			var hilt: Vector2 = center + Vector2(-radius * 0.45, radius * 0.45)
			draw_line(hilt, tip, ink, radius * 0.14)
			var guard: Vector2 = Vector2(radius * 0.32, radius * 0.32)
			draw_line(
				hilt - guard.rotated(PI * 0.5), hilt + guard.rotated(PI * 0.5), ink, radius * 0.12
			)
			draw_line(hilt, hilt + Vector2(-radius * 0.35, radius * 0.35), ink, radius * 0.16)


func _draw_back(area: Rect2, unit: float) -> void:
	if _back_art != null:
		draw_texture_rect(_back_art, area, false)
		return
	draw_rect(area, BACK)
	draw_rect(area.grow(-6 * unit), BACK_EDGE, false, 3 * unit)
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.3
	draw_arc(center, radius, 0, TAU, 40, Color(BACK_EDGE, 0.8), 2 * unit)
	var star: PackedVector2Array = []
	for point: int in 8:
		var length: float = radius * (1.0 if point % 2 == 0 else 0.28)
		star.append(center + Vector2.UP.rotated(PI * 0.25 * point) * length)
	draw_colored_polygon(star, Color(BACK_EDGE, 0.9))


func _text(points: float, color: Color) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", roundi(points))
	return label


static func _reach_fallback() -> StyleBox:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color("b8483a")
	style.set_corner_radius_all(4)
	return style


## 沿牌框圆角描一圈（选中、悬停、亮牌胜方）。
func _outline(rect: Rect2, color: Color, width: float) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = color
	style.set_border_width_all(maxi(1, roundi(width)))
	style.set_corner_radius_all(roundi(size.x * CORNER + (rect.size.x - size.x) * 0.5))
	style.anti_aliasing = true
	draw_style_box(style, rect)


## 按牌框圆角铺一层（投影、压暗、压灰），不在透明的圆角外露出方角。
func _fill(rect: Rect2, color: Color) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(roundi(size.x * CORNER))
	style.anti_aliasing = true
	draw_style_box(style, rect)
