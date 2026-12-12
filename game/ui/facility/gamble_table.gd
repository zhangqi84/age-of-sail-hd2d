# CITY-8：酒馆赌博的 G-table 子画面（docs/art/facilities.md §3.3）。原版用 DATA1 第 9 号图形画牌和骰子；
# 这里在桌面图 facility:g_table 上由代码画牌面与骰面。只读赌博流程已经发给界面的文本参数
# （TextRef 的 args），不读 core 状态、不抽随机、不改流程。
# 二十一点：pub.blackjack.first [首牌]、pub.blackjack.player [手牌]、
# pub.blackjack.result [手牌, 庄家, 现金]；牌号 0–51，点数 = 牌号 % 13 + 1，花色 = 牌号 / 13。
# 骰子：pub.dice.hand [角色, 五颗点数, 五个保留标志]；角色 2 为玩家，0、1 为两名对手；点数 0 即 6。
# A3 酒-14（主导 11-20）：右上读数牌只写本局赌注（现金顶栏已有）。赌注取流程附在文本末参的数：
# pub.blackjack.player 第 3 参、pub.blackjack.result 第 5 参、pub.dice.hand 第 4 参、pub.dice.result 第 2 参；
# 发牌（pub.blackjack.first）与问赌注（pub.dice.bet_prompt）时清零，下注卡出来时读数牌不在。
class_name GambleTable
extends Control

const STARTS: Dictionary = {&"ui:pub.blackjack.start": &"blackjack", &"ui:pub.dice.start": &"dice"}
const RANKS: Array[String] = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUITS: Array[String] = ["♠", "♥", "♦", "♣"]
const RED: Color = Color("b8322a")
const INK: Color = Color("1e1a16")
const PAPER: Color = Color("f4ecd8")
const EDGE: Color = Color("6b4a2a")
const HOLD: Color = Color("e8c478")
const BACK: Color = Color("6e1f1a")
## 1920×1080 设计稿上的牌与骰子尺寸，及桌面中心（菜单在左、对话框在右下，中区留给牌）。
const CARD: Vector2 = Vector2(112, 160)
const CARD_GAP: float = 20.0
const DIE: float = 84.0
const DIE_GAP: float = 18.0
const ROW_GAP: float = 52.0
## A3 酒-14：整体上移 10，问句卡放牌区下方时与对白框留出空隙（主导 11-20）。
const CENTER: Vector2 = Vector2(1080, 430)
## 牌区（二十一点玩家一行、骰子玩家一行连序号）的下沿；问句卡放在它下面。
const TABLE_BOTTOM: float = 618.0
const CARD_GAP_Y: float = 12.0
## 读数牌（1920 设计值）：右上，顶栏下方；宽 380，每行高 52。
const PLAQUE_TOP: float = 112.0
const PLAQUE_WIDTH: float = 380.0
const PLAQUE_ROW: float = 52.0
const PLAQUE_PAD: Vector2 = Vector2(34, 24)
const PLAQUE_EDGE: float = 40.0
## 读数牌标签与数值的字号（1080 设计值）。
const PLAQUE_LABEL_SIZE: float = 26.0
const PLAQUE_VALUE_SIZE: float = 34.0
## 下注卡（紧凑数量卡）宽与顶（1920 设计值），贴右、离屏幕边 HdNumberInput.EDGE。
const BET_WIDTH: float = 624.0
const BET_TOP: float = 420.0
## 读数牌各行：[标签文本键, 取值键]。用户改口要加行（如现金）只在这里加一项、在 _plaque_value 里给值。
const PLAQUE_ROWS: Array = [["pub.table.stake", &"stake"]]
const PIPS: Dictionary = {
	1: [Vector2(0.5, 0.5)],
	2: [Vector2(0.27, 0.27), Vector2(0.73, 0.73)],
	3: [Vector2(0.27, 0.27), Vector2(0.5, 0.5), Vector2(0.73, 0.73)],
	4: [Vector2(0.27, 0.27), Vector2(0.73, 0.27), Vector2(0.27, 0.73), Vector2(0.73, 0.73)],
	5:
	[
		Vector2(0.27, 0.27),
		Vector2(0.73, 0.27),
		Vector2(0.5, 0.5),
		Vector2(0.27, 0.73),
		Vector2(0.73, 0.73)
	],
	6:
	[
		Vector2(0.27, 0.25),
		Vector2(0.73, 0.25),
		Vector2(0.27, 0.5),
		Vector2(0.73, 0.5),
		Vector2(0.27, 0.75),
		Vector2(0.73, 0.75)
	],
}

var labeler: Callable
var mode: StringName = &""
var player_cards: Array[int] = []
var dealer_cards: Array[int] = []
## 庄家牌在结算前只亮出一张背面。
var dealer_open: bool = false
## 角色 → [五颗点数, 五个保留标志]。
var dice_rows: Dictionary = {}
## 本局赌注；0 为还没下注（读数牌不画）。
var stake: int = 0
var _art: ArtResolver
var _background: TextureRect
var _font: Font


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background = TextureRect.new()
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.show_behind_parent = true
	add_child(_background)
	hide()


func set_art(art: ArtResolver) -> void:
	_art = art
	_background.texture = null
	if art != null:
		_background.texture = art.resolve(&"facility:g_table", &"shared") as Texture2D


func set_font(font: Font) -> void:
	_font = font
	queue_redraw()


## 赌博流程发给界面的每一句（正文与确认题）都经这里；不是赌博的文本不理会。
func observe(ref: TextRef) -> void:
	if ref == null:
		return
	if STARTS.has(ref.id):
		var kind: StringName = STARTS[ref.id]
		_begin(kind)
		return
	match ref.id:
		&"ui:pub.blackjack.first":
			if mode != &"blackjack":
				_begin(&"blackjack")
			player_cards = _ints(ref.args, 0)
			dealer_cards.clear()
			dealer_open = false
			stake = 0
		&"ui:pub.blackjack.player":
			player_cards = _ints(ref.args, 0)
			_take_stake(ref.args, 2)
		&"ui:pub.blackjack.result":
			player_cards = _ints(ref.args, 0)
			dealer_cards = _ints(ref.args, 1)
			dealer_open = true
			_take_stake(ref.args, 4)
		&"ui:pub.dice.bet_prompt":
			if mode != &"dice":
				_begin(&"dice")
			stake = 0
		&"ui:pub.dice.hand":
			if mode != &"dice":
				_begin(&"dice")
			if ref.args.size() >= 3 and ref.args[0] is int:
				var role: int = ref.args[0]
				dice_rows[role] = [_ints(ref.args, 1), _ints(ref.args, 2)]
			_take_stake(ref.args, 3)
		&"ui:pub.dice.result":
			_take_stake(ref.args, 1)
		_:
			return
	queue_redraw()


func _take_stake(args: Array, at: int) -> void:
	if at < args.size() and args[at] is int:
		var value: int = args[at]
		stake = maxi(0, value)


## 桌面在场（二十一点或骰子已开局）。
func on_table() -> bool:
	return visible and mode != &""


## 问句卡左上角：牌区下方居中，蜡封（overhang）不压牌；放不下时贴着安全区底边。
func place_card(card: Vector2, overhang: float, safe: Rect2) -> Vector2:
	var top: float = _at(Vector2(0, TABLE_BOTTOM)).y + CARD_GAP_Y * _k() + overhang
	var x: float = _at(Vector2(CENTER.x, 0)).x - card.x * 0.5
	x = clampf(x, safe.position.x, safe.end.x - card.x)
	return Vector2(x, minf(top, safe.end.y - card.y))


## 下注卡（紧凑数量卡）的位置与宽：贴右，顶在 BET_TOP；高度由数量卡自定（为 0）。
func bet_rect(safe: Rect2) -> Rect2:
	var k: float = _k()
	var width: float = BET_WIDTH * k
	var left: float = safe.end.x - width - HdNumberInput.EDGE
	return Rect2(Vector2(left, BET_TOP * k), Vector2(width, 0))


## 读数牌在画面上的框（不画时为空）。
func plaque_rect() -> Rect2:
	if not on_table() or stake <= 0:
		return Rect2()
	var k: float = _k()
	var height: float = PLAQUE_PAD.y * 2 + PLAQUE_ROW * PLAQUE_ROWS.size()
	var width: float = PLAQUE_WIDTH * k
	var left: float = size.x - PLAQUE_EDGE * k - width
	return Rect2(Vector2(left, PLAQUE_TOP * k), Vector2(width, height * k))


## 回到酒馆菜单或离开设施时收起桌面。
func end() -> void:
	mode = &""
	stake = 0
	player_cards.clear()
	dealer_cards.clear()
	dealer_open = false
	dice_rows.clear()
	hide()


func _begin(kind: StringName) -> void:
	end()
	mode = kind
	show()
	queue_redraw()


static func _ints(args: Array, at: int) -> Array[int]:
	var result: Array[int] = []
	if at >= args.size():
		return result
	var value: Variant = args[at]
	if value is int:
		result.append(value)
	elif value is Array:
		var items: Array = value
		for item: Variant in items:
			if item is int:
				result.append(item)
	return result


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_background.size = size
		queue_redraw()


func _k() -> float:
	return size.y / 1080.0


## 设计坐标按高度换算，横向以画面中心对齐 1920 稿的中心。
func _at(design: Vector2) -> Vector2:
	var k: float = _k()
	return Vector2(size.x * 0.5 + (design.x - 960.0) * k, design.y * k)


func _draw() -> void:
	if mode == &"blackjack":
		_draw_blackjack()
	elif mode == &"dice":
		_draw_dice()
	_draw_plaque()


func _draw_plaque() -> void:
	var box: Rect2 = plaque_rect()
	if box.size.x <= 0.0 or _art == null:
		return
	var k: float = _k()
	draw_style_box(ParchmentSkin.panel(_art, k * 0.6), box)
	var label_font: Font = UiSkinHd.font(false)
	var value_font: Font = UiSkinHd.font(true)
	var label_size: int = roundi(PLAQUE_LABEL_SIZE * k)
	var value_size: int = roundi(PLAQUE_VALUE_SIZE * k)
	for index: int in PLAQUE_ROWS.size():
		var row: Array = PLAQUE_ROWS[index]
		var key: String = row[0]
		var field: StringName = row[1]
		var middle: float = box.position.y + (PLAQUE_PAD.y + PLAQUE_ROW * (index + 0.5)) * k
		var left: float = box.position.x + PLAQUE_PAD.x * k
		var right: float = box.end.x - PLAQUE_PAD.x * k
		draw_string(
			label_font,
			Vector2(left, middle + label_size * 0.35),
			_text(key),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			label_size,
			ParchmentSkin.MUTED
		)
		var value: String = _plaque_value(field)
		var width: float = (
			value_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, value_size).x
		)
		draw_string(
			value_font,
			Vector2(right - width, middle + value_size * 0.35),
			value,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			value_size,
			ParchmentSkin.INK
		)


## 读数牌一行（左标签、右数值）在缩放 k 下还剩多少像素：内宽减标签宽、数值宽和至少 12 设计单位的间隔；
## 负数就是两头撞上（C3 量宽用例与排版共用尺寸）。
static func plaque_spare(label: String, value: String, k: float) -> float:
	var inner: float = (PLAQUE_WIDTH - PLAQUE_PAD.x * 2.0) * k
	var label_width: float = (
		UiSkinHd
		. font(false)
		. get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(PLAQUE_LABEL_SIZE * k))
		. x
	)
	var value_width: float = (
		UiSkinHd
		. font(true)
		. get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(PLAQUE_VALUE_SIZE * k))
		. x
	)
	return inner - label_width - value_width - 12.0 * k


func _plaque_value(field: StringName) -> String:
	match field:
		&"stake":
			var ref: TextRef = DisplayFormat.purse(stake)
			return labeler.call(ref) if labeler.is_valid() else str(stake)
	return ""


func _draw_blackjack() -> void:
	var dealer: Array[int] = dealer_cards.duplicate()
	if not dealer_open:
		dealer = [-1]
	_draw_hand(dealer, CENTER.y - CARD.y - ROW_GAP * 0.5, _text("pub.table.dealer"), dealer_open)
	_draw_hand(player_cards, CENTER.y + ROW_GAP * 0.5, _text("pub.table.you"), true)


func _draw_hand(cards: Array[int], top: float, caption: String, totals: bool) -> void:
	var k: float = _k()
	var width: float = cards.size() * CARD.x + maxi(0, cards.size() - 1) * CARD_GAP
	var left: float = CENTER.x - width * 0.5
	_caption(Vector2(left - 24.0, top + CARD.y * 0.5), caption, HORIZONTAL_ALIGNMENT_RIGHT)
	for index: int in cards.size():
		var corner: Vector2 = _at(Vector2(left + index * (CARD.x + CARD_GAP), top))
		_draw_card(Rect2(corner, CARD * k), cards[index])
	if totals and not cards.is_empty():
		var total: String = _text("pub.table.total", [BlackjackRules.total(cards)])
		_caption(Vector2(left + width + 24.0, top + CARD.y * 0.5), total, HORIZONTAL_ALIGNMENT_LEFT)


func _frame(fill: Color, border: Color, radius: float, edge: float) -> StyleBoxFlat:
	var k: float = _k()
	var face: StyleBoxFlat = StyleBoxFlat.new()
	face.bg_color = fill
	face.set_corner_radius_all(roundi(radius * k))
	face.set_border_width_all(maxi(1, roundi(edge * k)))
	face.border_color = border
	face.shadow_color = Color(0, 0, 0, 0.35)
	face.shadow_size = roundi(6 * k)
	return face


func _draw_card(rect: Rect2, card: int) -> void:
	var k: float = _k()
	if card < 0:
		# 背面：深红底加金色内框。
		draw_style_box(_frame(BACK, EDGE, 10, 2), rect)
		var inner: StyleBoxFlat = _frame(Color.TRANSPARENT, HOLD, 6, 2)
		inner.draw_center = false
		inner.shadow_size = 0
		draw_style_box(inner, rect.grow(-10 * k))
		return
	draw_style_box(_frame(PAPER, EDGE, 10, 2), rect)
	var suit: int = clampi(floori(card / 13.0), 0, 3)
	var ink: Color = RED if suit in [1, 2] else INK
	var font: Font = _face_font()
	var small: int = roundi(30 * k)
	for row: Array in [[RANKS[card % 13], 34.0], [SUITS[suit], 66.0]]:
		var glyph: String = row[0]
		var baseline: float = row[1]
		draw_string(
			font,
			rect.position + Vector2(10, baseline) * k,
			glyph,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			small,
			ink
		)
	var big: int = roundi(64 * k)
	draw_string(
		font,
		Vector2(rect.position.x, rect.get_center().y + big * 0.55),
		SUITS[suit],
		HORIZONTAL_ALIGNMENT_CENTER,
		rect.size.x,
		big,
		ink
	)


func _draw_dice() -> void:
	# 两名对手在上，玩家在下；还没掷的一行不画。
	var width: float = 5 * DIE + 4 * DIE_GAP
	var left: float = CENTER.x - width * 0.5
	for line: int in 3:
		var role: int = line
		if not dice_rows.has(role):
			continue
		var row: Array = dice_rows[role]
		var values: Array[int] = row[0]
		var flags: Array[int] = row[1]
		var top: float = CENTER.y - 1.5 * (DIE + ROW_GAP) + line * (DIE + ROW_GAP)
		var caption: String = (
			_text("pub.table.you") if role == 2 else _text("pub.table.opponent", [role + 1])
		)
		_caption(Vector2(left - 24.0, top + DIE * 0.5), caption, HORIZONTAL_ALIGNMENT_RIGHT)
		for index: int in mini(values.size(), 5):
			var held: bool = index < flags.size() and flags[index] != 0
			var corner: Vector2 = _at(Vector2(left + index * (DIE + DIE_GAP), top))
			_draw_die(Rect2(corner, Vector2.ONE * DIE * _k()), values[index], held, index)


func _draw_die(rect: Rect2, value: int, held: bool, index: int) -> void:
	var k: float = _k()
	draw_style_box(_frame(PAPER, HOLD if held else EDGE, 14, 5 if held else 2), rect)
	# 原版点数 0 在结算时转成 6，画面上同样按 6 画。
	var pips: int = 6 if value == 0 else clampi(value, 1, 6)
	var dots: Array = PIPS[pips]
	for spot: Vector2 in dots:
		draw_circle(
			rect.position + spot * rect.size, rect.size.x * 0.085, RED if pips == 1 else INK
		)
	# 骰子下方标序号，与保留菜单的第几颗对应。
	_caption_px(
		Vector2(rect.get_center().x, rect.end.y + 22 * k),
		str(index + 1),
		HORIZONTAL_ALIGNMENT_CENTER
	)


func _caption(design: Vector2, text: String, align: HorizontalAlignment) -> void:
	_caption_px(_at(design), text, align)


func _caption_px(anchor: Vector2, text: String, align: HorizontalAlignment) -> void:
	var font: Font = _face_font()
	var font_size: int = roundi(28 * _k())
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x: float = anchor.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	var baseline: Vector2 = Vector2(x, anchor.y + font_size * 0.35)
	draw_string_outline(
		font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(6 * _k()), INK
	)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PAPER)


func _face_font() -> Font:
	return _font if _font != null else get_theme_default_font()


func _text(key: String, args: Array = []) -> String:
	var ref: TextRef = TextRef.ui(key, args)
	return labeler.call(ref) if labeler.is_valid() else key
