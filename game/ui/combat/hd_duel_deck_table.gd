# 单挑甲板读招的牌表（交互分镜第 16 步）。用户 11-12 选定版式乙“克怕折叠”
# （美术效果图 local/duel-table/layout/out/b_formal.png、b_lesson10.png）：
# - 严格网格：招式（小图、招名）、你剩余两列，列宽固定、行高 50、列间竖线；不列对手剩余
#   （用户 11-09：对手手里有什么由玩家自己推算，界面不替他算；对手已出的牌在下方“已出”行公开）；
# - 张数条：开局拿到几张就画几格，剩余实心、打掉空心，旁边写“剩/起”；
# - 选中某行（鼠标移上、点、上下键）在面板旁弹出克怕卡，列出克（赢）和怕（输）的牌；
# - 专属与奥义压成一行（不计入 20 张），已出的画删除线标红；
# - 已出按交锋次序对齐两行，同一列是同一次交锋，上方标交锋序号（多于 12 次只列最近 12 次）。
class_name HdDuelDeckTable
extends Control

const INK: Color = Color("2a1d12")
const SOFT: Color = Color("6e5434")
const BAR: Color = Color("6b4a2a")
const GREEN: Color = Color("3f5f3a")
const RED: Color = Color("7a2a22")
const GOLD: Color = Color("c4963c")
const CREAM: Color = Color("f3e6c8")
const LINE: Color = Color(0.63, 0.51, 0.35, 0.35)
## 设计像素（1920 下）：面板宽、内容左边距、行高、列位置。
const WIDTH: float = 860.0
const PAD: float = 56.0
const ROW: float = 50.0
const ROWS_TOP: float = 72.0
const COL_YOU: float = 150.0
const COUNT_AT: float = 172.0
const PIP: Vector2 = Vector2(16, 26)
const PIP_GAP: float = 5.0
const ICON: Vector2 = Vector2(30, 42)
const MINI: Vector2 = Vector2(27, 36)
const CELL: float = 46.0
const SPAN: int = 12
const FLY_WIDTH: float = 300.0
## 摆位（设计像素）照用户 11-12 选定的版式乙“克怕折叠”效果图 b_formal（#1248，主导 11-22 裁定）：
## 面板 1.0 倍、左上 (475, 140)，上沿压进顶部底板下半，克怕卡贴右侧；下沿到 FIT_BOTTOM 放不下时才等比缩小
## （以面板中线为轴）。打开时收起 b_formal 里没有的部件（对手头顶提示牌、左下状态条，见 cover）。
const PANEL_AT: Vector2 = Vector2(475, 140)
const FIT_BOTTOM: float = 790.0
## 右侧克怕卡上沿至少离面板上沿这么多（设计像素）：让开底板里的对手气势飘带（牌桌 MOMENTUM_AT y 192，约 44 高）。
const FLY_TOP: float = 100.0

## 克怕卡弹在面板左边（新手引导：右边有气泡）。
var fly_left: bool = false
## 面板（羊皮纸底由牌桌按皮肤设）。
var panel: PanelContainer
var _sheet: Control
var _fly: PanelContainer
var _fly_title: Label
var _fly_list: VBoxContainer
var _tip: Polygon2D
var _catalog: DeckDuelCatalog
var _spec: DeckDuelSpec
var _k: float = 1.0
var _keys: Array[String] = []
var _counts: Dictionary = {}
var _selected: int = 0
var _origin: Vector2 = Vector2.ZERO
var _frame_k: float = 1.0
## 要让开的牌桌部件（提示牌、左下状态条）；看得见时才让。
## 牌表打开时收起、关上时还原的部件（cover 给）；_covered 记着这次是牌表收起的哪些。
var _cover: Array[Control] = []
var _covered: Array[Control] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(_on_shown)
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_sheet = Control.new()
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.draw.connect(_draw_sheet)
	_sheet.gui_input.connect(_on_sheet_input)
	panel.add_child(_sheet)
	_fly = PanelContainer.new()
	_fly.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fly)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly.add_child(column)
	_fly_title = _label(26, CREAM)
	column.add_child(_fly_title)
	_fly_list = VBoxContainer.new()
	_fly_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_fly_list)
	_tip = Polygon2D.new()
	_tip.color = Color("48301e")
	add_child(_tip)


## 按当前询问重填（spec 可为空：开局前只列整副牌）。k 为界面缩放。
func fill(catalog: DeckDuelCatalog, spec: DeckDuelSpec, k: float) -> void:
	_catalog = catalog
	_spec = spec
	_k = k
	fly_left = spec != null and not spec.tutorial.is_empty()
	_keys.clear()
	if catalog == null:
		return
	for key: Variant in catalog.pool:
		_keys.append(str(key))
	_counts = counts(catalog, spec)
	_selected = clampi(_selected, 0, maxi(_keys.size() - 1, 0))
	_sheet.custom_minimum_size = Vector2(WIDTH - PAD * 2 + 24, _sheet_height()) * k
	panel.reset_size()
	size = panel.size
	_sheet.queue_redraw()
	_fill_fly()
	_fit()


## 牌桌排版时给出画面原点与界面缩放（摆位见 PANEL_AT）。
func place(origin: Vector2, k: float) -> void:
	_origin = origin
	_frame_k = k
	_fit()


## 牌表打开时要收起的部件（b_formal 里没有：对手头顶提示牌、左下状态条）。
func cover(parts: Array[Control]) -> void:
	_cover = parts


## 屏幕上面板连克怕卡的整组矩形（测试用来核对不压顶栏、已出行与托盘）。
func group_rect() -> Rect2:
	var fly: float = (FLY_WIDTH - 6) * _k * scale.x
	var rect: Rect2 = Rect2(position, panel.size * scale)
	return Rect2(
		rect.position.x - (fly if fly_left else 0.0),
		rect.position.y,
		rect.size.x + fly,
		rect.size.y
	)


func _fit() -> void:
	var k: float = _frame_k
	var s: float = 1.0
	if panel.size.y > 0.0:
		s = minf(1.0, (FIT_BOTTOM - PANEL_AT.y) * k / panel.size.y)
	var middle: float = (PANEL_AT.x + WIDTH * 0.5) * k
	scale = Vector2(s, s)
	position = _origin + Vector2(middle - panel.size.x * s * 0.5, PANEL_AT.y * k)


## 打开期间一直压着要收起的部件（牌桌换询问时会把状态条再显示出来）；关上时由 _on_shown 还原。
func _process(_delta: float) -> void:
	if not visible:
		return
	for part: Control in _cover:
		if is_instance_valid(part) and part.visible:
			part.hide()
			if not part in _covered:
				_covered.append(part)


## 关上的同一刻还原（牌桌随后若要藏起，如终局，会在之后再藏）。
func _on_shown() -> void:
	if visible:
		_process(0.0)
		return
	for part: Control in _covered:
		if is_instance_valid(part):
			part.show()
	_covered.clear()


## 选中某种牌（牌键）；不在表里时不动。
func select(key: String) -> void:
	var at: int = _keys.find(key)
	if at >= 0 and at != _selected:
		_selected = at
		_sheet.queue_redraw()
		_fill_fly()


## 打开牌表时先选中哪一行：悬停那张牌所在行；新手引导第 10 课指定（table_row，讲闪）。
## 摆位照 b_formal（_fit）：正式单挑克怕卡贴右侧；引导时克怕卡弹在左边。
func pick(hand: HdDuelDeckHand, spec: DeckDuelSpec) -> void:
	var at: int = hand.hover
	var card: HdDuelDeckCard = (
		hand.items[at] as HdDuelDeckCard if at in range(hand.items.size()) else null
	)
	if card != null:
		select(String(card.key))
	if spec != null and spec.tutorial.has("table_row"):
		select(str(spec.tutorial["table_row"]))


## 克怕卡（新手引导要把它和牌表一起留亮）。
func fly_panel() -> Control:
	return _fly if _fly.visible else null


func selected_key() -> String:
	return _keys[_selected] if _selected < _keys.size() else ""


## 每种基础牌的 [你开局, 你剩余]。开局 = 手里 + 已出（按牌名找回牌键）；没有 spec 时列整副张数。
## 不算对手手里还剩几张（用户 11-09：由玩家自己推算）。
static func counts(catalog: DeckDuelCatalog, spec: DeckDuelSpec) -> Dictionary:
	var result: Dictionary = {}
	var by_name: Dictionary = {}
	for key: Variant in catalog.pool:
		by_name[catalog.card_name(StringName(str(key)))] = str(key)
	for key: Variant in catalog.pool:
		var name: String = str(key)
		var total: int = DeckDuelCatalog.number(catalog.pool, name)
		if spec == null:
			result[name] = [total, total]
			continue
		var used: int = _named(spec.player_used, by_name, name)
		var mine: int = spec.hand.count(StringName(name)) + used
		result[name] = [mine, mine - used]
	return result


static func _named(names: Array[String], by_name: Dictionary, key: String) -> int:
	var count: int = 0
	for name: String in names:
		if str(by_name.get(name, "")) == key:
			count += 1
	return count


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _keys.is_empty():
		return
	var step: int = 0
	if event.is_action_pressed(&"ui_up"):
		step = -1
	elif event.is_action_pressed(&"ui_down"):
		step = 1
	if step != 0:
		select(_keys[(_selected + step + _keys.size()) % _keys.size()])
		get_viewport().set_input_as_handled()


func _on_sheet_input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse == null:
		return
	var at: int = floori((mouse.position.y / _k - ROWS_TOP) / ROW)
	if at >= 0 and at < _keys.size():
		select(_keys[at])


func _sheet_height() -> float:
	var height: float = ROWS_TOP + ROW * _keys.size() + 14
	if _has_specials():
		height += 58
	return height + 24 + 2 * (MINI.y + 8) + 22


func _has_specials() -> bool:
	return _spec != null and not _spec.specials.is_empty()


func _draw_sheet() -> void:
	if _catalog == null:
		return
	var font: Font = get_theme_font(&"font", &"Label")
	var left: float = 12.0
	var inner: float = WIDTH - PAD * 2
	var mid: float = (WIDTH - PAD * 2 + 24) * 0.5
	var title: String = _catalog.say("ui", "table")
	_text(font, Vector2(mid - 6, 12), title, 34, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(font, Vector2(mid + 2, 15), _catalog.say("ui", "table_sub"), 22, SOFT)
	var top: float = ROWS_TOP
	_text(font, Vector2(left + 46, top - 26), _catalog.say("ui", "table_move"), 20, SOFT)
	_text(font, Vector2(left + COL_YOU, top - 26), _catalog.say("ui", "table_you_left"), 20, SOFT)
	_rule(left - 8, top - 10, inner + 16)
	var bottom: float = top + ROW * _keys.size() - 2
	_line(Vector2(left + COL_YOU - 14, top - 34), Vector2(left + COL_YOU - 14, bottom))
	for index: int in _keys.size():
		_draw_row(font, index, left, top + index * ROW, inner)
	var y: float = top + ROW * _keys.size() + 4
	_rule(left - 8, y, inner + 16)
	y += 10
	if _has_specials():
		_draw_specials(font, left, y)
		y += 48
		_rule(left - 8, y, inner + 16)
		y += 10
	_draw_history(font, left, y)
	y += 24 + 2 * (MINI.y + 8) + 4
	var hint: String = _catalog.say("ui", "hold_hint")
	_text(font, Vector2(mid, y + 14), hint, 18, Color("8a6a3c"), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_row(font: Font, index: int, left: float, top: float, inner: float) -> void:
	var key: String = _keys[index]
	var picked: bool = index == _selected
	var band: Rect2 = _r(Rect2(left - 8, top, inner + 16, ROW - 2))
	if picked:
		var glow: StyleBoxFlat = StyleBoxFlat.new()
		glow.bg_color = Color(1.0, 0.933, 0.769)
		glow.border_color = GOLD
		glow.set_border_width_all(maxi(2, roundi(3 * _k)))
		glow.set_corner_radius_all(roundi(6 * _k))
		glow.draw(_sheet.get_canvas_item(), band.grow_individual(2 * _k, 0, 2 * _k, 0))
	elif index % 2 == 0:
		var shade: StyleBox = HdDuelDeckFrame.cut(
			"tutorial/chart_row", _k, [0, 0, 0, 0], StyleBoxEmpty.new()
		)
		shade.draw(_sheet.get_canvas_item(), band)
	_icon(
		HdDuelDeckArt.tex(HdDuelDeckArt.face_path(StringName(key))),
		Rect2(left, top + 3, ICON.x, ICON.y)
	)
	var title: String = _catalog.card_name(StringName(key))
	_text(font, Vector2(left + 46, top + ROW * 0.5), title, 28, INK)
	var row: Array = _counts.get(key, [0, 0])
	var start: int = row[0]
	var remain: int = row[1]
	var x: float = left + COL_YOU
	for slot: int in start:
		var cell: Rect2 = _r(Rect2(x + slot * (PIP.x + PIP_GAP), top + 11, PIP.x, PIP.y))
		if slot < remain:
			_sheet.draw_rect(cell, BAR)
		else:
			_sheet.draw_rect(cell.grow(-1 * _k), Color(BAR, 0.7), false, 2 * _k)
	var tally: String = "%d/%d" % [remain, start]
	_text(font, Vector2(x + COUNT_AT, top + ROW * 0.5), tally, 26, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	var arrow: Vector2 = Vector2(left + inner - 10, top + ROW * 0.5 - 1)
	var points: PackedVector2Array = [
		_p(arrow + Vector2(-8, -9)), _p(arrow + Vector2(4, 0)), _p(arrow + Vector2(-8, 9))
	]
	_sheet.draw_colored_polygon(points, GOLD if picked else Color(0.69, 0.59, 0.43))


## 专属与奥义一行：“你”两张、“对手”两张；已出的标红加删除线。
func _draw_specials(font: Font, left: float, top: float) -> void:
	var x: float = left
	for side: int in 2:
		var who: String = _catalog.say("ui", "table_you" if side == 0 else "table_enemy")
		x = _text(font, Vector2(x, top + 20), who, 26, INK) + 12
		for entry: Dictionary in _spec.specials:
			var owner: int = DeckDuelCatalog.number(entry, "side", 0)
			if owner != side:
				continue
			var key: StringName = StringName(str(entry.get("key", "")))
			var face: String = HdDuelDeckArt.card_face(key, entry, true)
			_icon(HdDuelDeckArt.tex(face), Rect2(x, top + 1, 28, 38))
			var used: bool = entry.get("used", false)
			var name: String = str(entry.get("name", ""))
			var end: float = _text(font, Vector2(x + 36, top + 20), name, 26, RED if used else INK)
			if used:
				_line(Vector2(x + 36, top + 21), Vector2(end, top + 21), RED, 2)
			x = end + 22
		x += 28


## 已出：按交锋次序对齐的两行，同一列是同一次交锋。
func _draw_history(font: Font, left: float, top: float) -> void:
	var label: float = 80.0
	var history: Array[Dictionary] = []
	if _spec != null:
		history = _spec.history
	var first: int = maxi(0, history.size() - SPAN)
	_text(font, Vector2(left, top + 10), _catalog.say("ui", "used_short"), 20, SOFT)
	for column: int in SPAN:
		var at: Vector2 = Vector2(left + label + column * CELL + MINI.x * 0.5, top + 10)
		_text(font, at, str(first + column + 1), 16, SOFT, HORIZONTAL_ALIGNMENT_CENTER)
	var tail: Vector2 = Vector2(left + label + SPAN * CELL + 4, top + 10)
	_text(font, tail, _catalog.say("ui", "table_turns"), 16, SOFT)
	for side: int in 2:
		var y: float = top + 24 + side * (MINI.y + 8)
		var who: String = _catalog.say("ui", "table_you" if side == 0 else "table_enemy")
		_text(font, Vector2(left, y + MINI.y * 0.5), who, 26, INK)
		for column: int in SPAN:
			var cell: Rect2 = Rect2(left + label + column * CELL, y, MINI.x, MINI.y)
			if first + column >= history.size():
				_sheet.draw_rect(_r(cell.grow(-2)), Color(0.63, 0.51, 0.35, 0.43), false, _k)
				continue
			var turn: Dictionary = history[first + column]
			var shown: Dictionary = turn.get("player" if side == 0 else "enemy", {})
			_mini(font, shown, cell)


## 已出一格：牌面小图；走步没有牌面，画空框写一个字（上、后）。
func _mini(font: Font, shown: Dictionary, cell: Rect2) -> void:
	var key: StringName = StringName(str(shown.get("key", "")))
	if key in [DeckDuelSide.FORWARD, DeckDuelSide.BACK]:
		_sheet.draw_rect(_r(cell.grow(-2)), Color(BAR, 0.6), false, _k)
		var mark: String = str(shown.get("name", "")).left(1)
		_text(font, cell.get_center(), mark, 18, SOFT, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var special: bool = key in [DeckDuelSide.EXCLUSIVE, DeckDuelSide.ULTIMATE]
	var face: String = HdDuelDeckArt.card_face(key, shown, special)
	if face == "card/blank_ult":
		# 通用奥义没有招式图：金底写“奥”，同克怕卡。
		_sheet.draw_rect(_r(cell), Color(0.59, 0.44, 0.16))
		var mark: String = _catalog.say("ui", "ultimate_short").left(1)
		_text(font, cell.get_center(), mark, 18, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
		return
	_icon(HdDuelDeckArt.tex(face), cell)


## 克怕卡：标题写招名，下面“克（赢）”“怕（输）”两组小图加招名，小图下沿绿线或红线。
func _fill_fly() -> void:
	for child: Node in _fly_list.get_children():
		_fly_list.remove_child(child)
		child.queue_free()
	_fly.visible = _catalog != null and not _keys.is_empty()
	_tip.visible = _fly.visible
	if not _fly.visible:
		return
	var key: String = selected_key()
	_fly_title.text = _catalog.card_name(StringName(key))
	_fly_title.custom_minimum_size = Vector2(0, 48 * _k)
	var groups: Array = [["table_beats", "counters", GREEN], ["table_fears", "weak", RED]]
	for group: Array in groups:
		var color: Color = group[2]
		var head: Label = _label(20, color, _catalog.say("ui", str(group[0])))
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_fly_list.add_child(head)
		var names: String = _plain(str(_ui(_catalog, str(group[1])).get(key, "")))
		for name: String in names.split("、", false):
			_fly_list.add_child(_fly_line(name, color))
	var art: HdDuelDeckNine = HdDuelDeckArt.nine("detail_card", _k)
	var style: StyleBox = HdDuelDeckFrame.flat_paper(10)
	if art != null:
		var px: float = HdDuelDeckArt.DESIGN_RATIO * _k
		art.content_margin_left = 48 * px
		art.content_margin_right = 48 * px
		art.content_margin_top = 26 * px
		art.content_margin_bottom = 60 * px
		style = art
	_fly.add_theme_stylebox_override(&"panel", style)
	_fly.custom_minimum_size = Vector2(FLY_WIDTH * _k, 0)
	_scale_fonts(_fly)
	_fly.reset_size()
	_place_fly()


func _fly_line(name: String, color: Color) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", roundi(12 * _k))
	var chip: Control = Control.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.custom_minimum_size = Vector2(26, 42) * _k
	var key: String = ""
	for item: String in _keys:
		if _catalog.card_name(StringName(item)) == name:
			key = item
	var ultimate: bool = name == _catalog.say("ui", "ultimate_short")
	chip.draw.connect(_draw_chip.bind(chip, key, ultimate, color))
	line.add_child(chip)
	var label: Label = _label(26, INK, name)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.add_child(label)
	return line


func _draw_chip(chip: Control, key: String, ultimate: bool, color: Color) -> void:
	var box: Rect2 = Rect2(Vector2.ZERO, Vector2(26, 36) * _k)
	if ultimate:
		chip.draw_rect(box, Color(0.59, 0.44, 0.16))
		var font: Font = get_theme_font(&"font", &"Label")
		var mark: String = _catalog.say("ui", "ultimate_short").left(1)
		var at: Vector2 = Vector2(0, box.get_center().y + 7 * _k)
		var font_px: int = roundi(18 * _k)
		chip.draw_string(font, at, mark, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, font_px, CREAM)
	elif not key.is_empty():
		var face: Texture2D = HdDuelDeckArt.tex(HdDuelDeckArt.face_path(StringName(key)))
		if face != null:
			chip.draw_texture_rect(face, box, false)
	chip.draw_rect(Rect2(0, box.end.y + 2 * _k, box.size.x, 3 * _k), color)


## 克怕卡贴在面板右侧（或左侧），对着选中行，小尖角指向它。
func _place_fly() -> void:
	var row_y: float = panel.get_theme_stylebox(&"panel").get_margin(SIDE_TOP)
	row_y += (ROWS_TOP + ROW * (_selected + 0.5)) * _k
	var fly: Vector2 = _fly.size
	var x: float = -fly.x + 6 * _k if fly_left else panel.size.x - 6 * _k
	var top: float = 0.0 if fly_left else FLY_TOP * _k
	var y: float = clampf(row_y - 60 * _k, top, maxf(panel.size.y - fly.y, top))
	_fly.position = Vector2(x, y)
	var edge: float = x + fly.x - 2 * _k if fly_left else x + 2 * _k
	var out: float = 16 * _k if fly_left else -16 * _k
	_tip.polygon = PackedVector2Array(
		[Vector2(edge, row_y - 12 * _k), Vector2(edge + out, row_y), Vector2(edge, row_y + 12 * _k)]
	)


func _rule(x: float, y: float, width: float) -> void:
	var art: Texture2D = HdDuelDeckArt.tex("detail_rule")
	var rect: Rect2 = _r(Rect2(x, y, width, 4))
	if art != null:
		_sheet.draw_texture_rect(art, rect, false)
	else:
		_sheet.draw_rect(rect, LINE)


func _line(from: Vector2, to: Vector2, color: Color = LINE, width: float = 1.0) -> void:
	_sheet.draw_line(_p(from), _p(to), color, maxf(1.0, width * _k))


func _icon(texture: Texture2D, rect: Rect2) -> void:
	if texture != null:
		_sheet.draw_texture_rect(texture, _r(rect), false)


## 在设计坐标 at（左端、中心或右端，纵向居中）写一行字；返回字尾的设计横坐标。
func _text(
	font: Font,
	at: Vector2,
	text: String,
	points: float,
	color: Color,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> float:
	var font_px: int = maxi(12, roundi(points * _k))
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
	var x: float = at.x * _k
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	var rise: float = (font.get_ascent(font_px) - font.get_descent(font_px)) * 0.5
	var baseline: Vector2 = Vector2(x, at.y * _k + rise)
	_sheet.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, color)
	return (x + width) / _k


func _r(rect: Rect2) -> Rect2:
	return Rect2(rect.position * _k, rect.size * _k)


func _p(point: Vector2) -> Vector2:
	return point * _k


## 克、怕字串去掉括号里的补充说明（只列牌名）。
static func _plain(text: String) -> String:
	var at: int = text.find("（")
	return text.substr(0, at) if at >= 0 else text


static func _ui(catalog: DeckDuelCatalog, name: String) -> Dictionary:
	var rows: Variant = catalog.text.get("ui", {})
	if rows is Dictionary:
		var lines: Dictionary = rows
		var part: Variant = lines.get(name)
		if part is Dictionary:
			return part
	return {}


func _scale_fonts(node: Node) -> void:
	for child: Node in node.get_children():
		var label: Label = child as Label
		if label != null and label.has_meta(&"pt"):
			var points: float = label.get_meta(&"pt")
			label.add_theme_font_size_override(&"font_size", maxi(14, roundi(points * _k)))
		_scale_fonts(child)


static func _label(points: float, color: Color, text: String = "") -> Label:
	var label: Label = Label.new()
	label.text = text
	label.set_meta(&"pt", points)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override(&"font_color", color)
	return label
