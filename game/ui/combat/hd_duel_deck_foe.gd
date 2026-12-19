# 对手手牌区（定稿 B/05、B/07；第二批 1，主导 11-21）：顶栏横带之下、右侧——
# - 大牌背扇形（FAN 区内，张数多时收紧间距，略带角度，不出界、不压气势飘带）；
# - 右端独立的“已出”木框（切图 ui/duel_deck2/used_frame，163×148，九宫 24/40/24/14，标题写在上 40 像素横带里），
#   框里放对手最近两张已出小牌。没有切图时用纸底，位置不变。
# 两样都不低于 FOOT，免得压到对手的头（两步之外对手站在扇形正下方）。
class_name HdDuelDeckFoe
extends RefCounted

## 牌背大小（设计像素，牌面 7:10，比原来 56×80 大一号；高度受对手头顶限制，见 FOOT）。
const BACK: Vector2 = Vector2(70, 100)
## 扇形所占区域：已出框左侧，与右上已出框同一顶线；左右各留约 12 像素给两端牌的倾角（100 高 × sin 6°）。
const FAN: Rect2 = Rect2(1252, 262, 428, 100)
## 张数少时相邻牌背间距；多了收紧到放得进 FAN。
const STEP: float = 46.0
## 每张相对中间那张的倾角（度）。
const TILT: float = 2.0
## 两端那张最多倾多少度（张数多时每张的倾角跟着收，牌顶不探进已出框）。
const SPREAD: float = 6.0
## 已出木框（定稿 1:1）。
const USED: Rect2 = Rect2(1697, 262, 163, 148)
const USED_ART: String = "ui/duel_deck2/used_frame"
## 框内标题横带高、小牌左右两格的位置（相对框左上）。
const USED_BAND: float = 40.0
const USED_SLOTS: Array[Vector2] = [Vector2(30, 52), Vector2(89, 52)]
## 状态条火漆的边长、状态条首行高（设计像素）：火漆对着首行居中。
const SEAL: float = 52.0
const LINE: float = 44.0
## 右上这一整块（扇形＋已出框）：提示牌、结算块据此让开。
const AREA: Rect2 = Rect2(1240, 262, 620, 148)


## 第 index 张牌背的左上角（设计坐标）：在 FAN 里居右排开，张数多时收紧。
static func back_spot(index: int, count: int) -> Vector2:
	var step: float = STEP
	if count > 1:
		step = minf(STEP, (FAN.size.x - BACK.x) / float(count - 1))
	var used: float = BACK.x + step * maxf(count - 1, 0)
	return Vector2(FAN.end.x - used + step * index, FAN.position.y)


## 第 index 张牌背的倾角（弧度）：中间那张正、两侧依次外倾，两端不超过 SPREAD。
static func back_tilt(index: int, count: int) -> float:
	var half: float = maxf((count - 1) * 0.5, 1.0)
	return deg_to_rad((index - (count - 1) * 0.5) * minf(TILT, SPREAD / half))


## 已出框里第 index 格小牌的左上角（设计坐标）。
static func used_spot(index: int) -> Vector2:
	return USED.position + USED_SLOTS[clampi(index, 0, USED_SLOTS.size() - 1)]


## “已出”框：标题标签兼作木框（字在上横带里居中），摆到 USED。k 为界面缩放；没有切图时纸底。
static func dress_used(title: Label, origin: Vector2, k: float) -> void:
	var style: StyleBox = HdDuelDeckFrame.flat_paper(2)
	var art: HdDuelDeckNine = HdDuelDeckArt.nine(USED_ART, k, 1.0)
	if art != null:
		style = art
	style.content_margin_top = 0.0
	style.content_margin_bottom = (USED.size.y - USED_BAND) * k
	title.add_theme_stylebox_override(&"normal", style)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.position = origin + USED.position * k
	title.size = USED.size * k


## 状态条的先手一项常显（第二批 3，主导 11-21）：你、对手、都没有。
static func lead_key(advantage: Array[bool]) -> String:
	if advantage.size() >= 2 and advantage[0]:
		return "lead_you"
	if advantage.size() >= 2 and advantage[1]:
		return "lead_enemy"
	return "lead_none"


## 状态条左端的火漆印（第二批 3，定稿 B/05 左下；借终局牌的火漆切图），约 SEAL 见方、压在飘带左端。
## k 为界面缩放；没有切图时不画。只连一次绘制回调，之后每次排版只更新大小。
static func seal_status(status: Control, k: float) -> void:
	if not status.has_meta(&"seal_k"):
		status.draw.connect(func() -> void: _paint_seal(status))
	status.set_meta(&"seal_k", k)
	status.queue_redraw()


static func _paint_seal(status: Control) -> void:
	var art: Texture2D = HdDuelDeckArt.tex(HdDuelDeckEndArt.SEAL_ART)
	if art == null:
		return
	var k: float = status.get_meta(&"seal_k", 1.0)
	var side: float = SEAL * k
	var top: float = minf(status.size.y, LINE * k) * 0.5 - side * 0.5
	status.draw_texture_rect(art, Rect2(-side * 0.35, top, side, side), false)


## UX-014：对手气势是否已满可放奥义。
static func enemy_ult_ready(spec: DeckDuelSpec) -> bool:
	return (
		spec != null
		and spec.momentum.size() >= 2
		and spec.ultimate_need.size() >= 2
		and spec.ultimate_need[1] > 0
		and spec.momentum[1] >= spec.ultimate_need[1]
	)


## UX-014：对手气势文字（满气势附“奥义就绪”警示）。
static func enemy_momentum_text(
	spec: DeckDuelSpec, catalog: DeckDuelCatalog, dots: String
) -> String:
	var key: String = "momentum_ready" if enemy_ult_ready(spec) else "momentum"
	return catalog.say("ui", key, [dots])


## UX-014：对手气势条与空手牌纸签排版（满气势时向左扩展避免文字换行或越出右缘）。
static func layout_enemy(
	momentum: Control,
	parent: Control,
	spec: DeckDuelSpec,
	catalog: DeckDuelCatalog,
	origin: Vector2,
	k: float
) -> void:
	var width: float = 340.0 if enemy_ult_ready(spec) else 220.0
	var right_x: float = HdDuelDeckBoard.MOMENTUM_AT.x + 220.0
	momentum.position = origin + Vector2(right_x - width, HdDuelDeckBoard.MOMENTUM_AT.y) * k
	momentum.size = Vector2(width, 0.0) * k
	sync_empty_tag(parent, spec, catalog, origin, k)


## UX-014：对手手牌耗尽时的纸签（建于对手扇形区，未打完且手牌归零时明确提醒仍可放奥义/走步）。
static func sync_empty_tag(
	parent: Control, spec: DeckDuelSpec, catalog: DeckDuelCatalog, origin: Vector2, k: float
) -> void:
	var tag: PanelContainer = parent.get_node_or_null(^"EnemyEmptyTag") as PanelContainer
	var show_tag: bool = (
		spec != null and catalog != null and spec.finished == 2 and spec.enemy_hand_count <= 0
	)
	if not show_tag:
		if tag != null:
			tag.hide()
		return
	var label: Label
	if tag == null:
		tag = PanelContainer.new()
		tag.name = "EnemyEmptyTag"
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_theme_stylebox_override(&"panel", HdDuelDeckFrame.flat_paper(6))
		label = Label.new()
		label.name = "Text"
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag.add_child(label)
		parent.add_child(tag)
	else:
		label = tag.get_node(^"Text") as Label
	var ult: bool = enemy_ult_ready(spec)
	label.text = catalog.say("ui", "enemy_empty_ult" if ult else "enemy_empty_move")
	label.add_theme_font_size_override(&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(20 * k)))
	label.add_theme_color_override(
		&"font_color", HdDuelDeckBoard.LOSE if ult else HdDuelDeckBoard.DARK_INK
	)
	tag.show()
	tag.reset_size()
	var box_size: Vector2 = tag.get_combined_minimum_size()
	tag.size = box_size
	tag.position = (
		origin + Vector2(FAN.end.x - box_size.x / maxf(k, 0.01), FAN.position.y + 24.0) * k
	)
