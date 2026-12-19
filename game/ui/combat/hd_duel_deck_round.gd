# 单挑甲板读招（B 羊皮纸方案 12b、13b）右侧的圆形按钮：进步、退步、特技（看破、推演）、奥义。
# 切图 round_button（黄铜圈羊皮纸心）与 round_button_ult（紫圈），深棕字；悬停金色外光，选中金光，奥义常带紫光。
# 取不到切图时退回占位画法（深木底、黄铜圈）。
# 和手牌共用 HdDuelDeckHand 的状态机：单击选中、再点或“出招”才出，双击直接出。
class_name HdDuelDeckRound
extends Control

signal picked(item: Control, quick: bool)
signal pointed(item: Control, inside: bool)

const WOOD: Color = Color("3b2618")
const BRASS: Color = Color("b8913f")
const TEXT: Color = Color("f3e6c8")
const GOLD: Color = Color("f2c14e")
const PURPLE: Color = Color("6c2fb5")
## 定稿 B 深木椭圆钮（第二批 2，美术 11-21：109×81，透视椭圆不九宫，四态）；奥义仍用紫圈圆钮。
const WOOD_ART: String = "ui/duel_deck2/round_"
const WOOD_RATIO: float = 81.0 / 109.0

## 对应 spec.actions 的下标；特技为 -1（另走 DeckDuelSpec.SKILL）。
var action: int = -1
var ultimate: bool = false
## 这一手不能用（背靠船舷时的后退）：灰显，能悬停看原因，点不了。
var locked: bool = false
var hovered: bool = false
var selected: bool = false
## UX-014：手中攻牌均够不着时给“上前”钮加引导金圈。
var suggest: bool = false
var _label: Label
## 贴图在建钮时就载入（_draw 里首次载入会画成白块）。
var _disc_art: Texture2D
var _ult_art: Texture2D
## 深木四态（normal、hover、pressed、disabled）；取不到时为空，照旧画圆钮。
var _wood: Dictionary[String, Texture2D] = {}


func _init(text: String = "", points: float = 30.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_disc_art = HdDuelDeckArt.tex("round_button")
	_ult_art = HdDuelDeckArt.tex("round_button_ult")
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var found: Texture2D = HdDuelDeckArt.tex(WOOD_ART + state)
		if found != null:
			_wood[state] = found
	_label = Label.new()
	_label.text = text
	_label.set_meta(&"pt", points)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_color_override(&"font_color", HdDuelDeckBoard.DARK_INK)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	mouse_entered.connect(func() -> void: pointed.emit(self, true))
	mouse_exited.connect(func() -> void: pointed.emit(self, false))
	resized.connect(_arrange)


## 尺寸常在进场景树前设好（resized 不触发），进树时补排一次文字。
func _ready() -> void:
	_arrange()


## 用不用深木椭圆钮（有切图、不是奥义）。
func wood() -> bool:
	return not ultimate and _wood.has("normal")


## 设计直径 side 下钮的大小：深木钮按切图比例压成横椭圆，圆钮照旧正圆。
func fit(side: float) -> Vector2:
	return Vector2(side, side * WOOD_RATIO) if wood() else Vector2(side, side)


func text() -> String:
	return _label.text


func set_state(on_hover: bool, on_select: bool) -> void:
	hovered = on_hover
	selected = on_select
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	var half: Vector2 = size * 0.5
	var off: Vector2 = (point - half) / Vector2(maxf(half.x, 1.0), maxf(half.y, 1.0))
	return off.length() <= 1.0


func _gui_input(event: InputEvent) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	picked.emit(self, press.double_click)


func _arrange() -> void:
	# 字排在圆心内腔里（切图外圈约占直径 16%）。
	_label.position = size * 0.14
	_label.size = size * 0.72
	# 设计稿直径 64 时字号 points（不小于 20）；720 档不小于 16 像素。深木钮按高度算（椭圆比圆矮）、奶油字。
	var points: float = _label.get_meta(&"pt", 22.0)
	var across: float = size.y / WOOD_RATIO * 0.9 if wood() else size.x
	_label.add_theme_font_size_override(
		&"font_size", maxi(HdDuelDeckBoard.MIN_FONT, roundi(points * across / 64.0))
	)
	_label.add_theme_color_override(&"font_color", TEXT if wood() else HdDuelDeckBoard.DARK_INK)


func _draw() -> void:
	if wood():
		_draw_wood()
		return
	var center: Vector2 = size * 0.5
	var radius: float = size.x * 0.5
	draw_circle(center + Vector2(3, 5) * radius / 58.0, radius, Color(0, 0, 0, 0.35))
	if selected or ultimate or (suggest and not locked):
		var glow: Color = GOLD if (selected or suggest) else PURPLE.lightened(0.3)
		for ring: int in 3:
			draw_arc(center, radius + 4 + ring * 5, 0, TAU, 48, Color(glow, 0.4 - ring * 0.12), 5)
	var disc: Texture2D = _ult_art if ultimate and _ult_art != null else _disc_art
	if disc != null:
		draw_texture_rect(disc, Rect2(Vector2.ZERO, size), false)
	else:
		draw_circle(center, radius, PURPLE if ultimate else WOOD)
		draw_arc(center, radius - 3, 0, TAU, 48, BRASS, 5)
		draw_arc(center, radius - 10, 0, TAU, 48, Color(BRASS, 0.5), 2)
	if locked:
		draw_circle(center, radius, Color(0.12, 0.1, 0.08, 0.55))
	if hovered and not selected:
		draw_arc(center, radius + 2, 0, TAU, 48, GOLD, 3)


## 深木椭圆钮：按状态换切图；选中再加金色椭圆光（压下态切图偏暗，单靠它看不出选中）。
func _draw_wood() -> void:
	var state: String = "normal"
	if locked:
		state = "disabled"
	elif selected:
		state = "pressed"
	elif hovered:
		state = "hover"
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	if selected or (suggest and not locked):
		var half: Vector2 = size * 0.5
		draw_set_transform(half, 0.0, Vector2(1.0, half.y / maxf(half.x, 1.0)))
		for ring: int in 3:
			draw_arc(
				Vector2.ZERO, half.x + 3 + ring * 5, 0, TAU, 48, Color(GOLD, 0.4 - ring * 0.12), 5
			)
		draw_set_transform(Vector2.ZERO)
	var face: Texture2D = _wood[state] if _wood.has(state) else _wood["normal"]
	draw_texture_rect(face, rect, false)


## 临时贴图（B 原型裁图）：取不到时退回占位画法。
static func art(path: String) -> Texture2D:
	return HdDuelDeckArt.png(path)
