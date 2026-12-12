# RC-096：新手引导停在亮牌讲解的那几手（spec.tutorial.hold），两张牌留在台中讲解，紧接着播的人物动作
# （垫步、重受击）与之后的走位会被它们挡住。翻开后挪到屏幕左右两边、缩到 SCALE 倍（用户 12-09 定甲′，
# 主导定丙：固定贴边。按两人站位算的摆法盖不住这一手里出招后撤、被推走位带来的位移）。
# 夹在安全区内，连牌顶的“你出／对手出”标签一起碰到讲解条、课次条、跳过教学、“已出”列、状态条就往下让；
# 两张齐平，取让位后较低的那个高度（用户 12-09）。
# 牌桌（HdDuelDeckBoard）排版按这里摆；正式单挑不挪（on 为假时在台中）。
class_name HdDuelDeckAside
extends RefCounted

## 台中两张牌的位置与贴边位置（设计稿 1920×1080，左上角）。
const CENTER: Array[Vector2] = [Vector2(692, 418), Vector2(1000, 418)]
const SIDES: Array[Vector2] = [Vector2(60, 418), Vector2(1681.5, 418)]
const SIZE: Vector2 = Vector2(210, 294)
const SCALE: float = 0.85
## 牌顶标签（HdDuelDeckCard._place_who）伸出牌上沿的高度，占牌高的比例。
const TAG: float = 0.24
## 牌与要让开的部件之间留的空（设计像素）。两牌齐平后左牌底边离状态条只剩这一点余量，取 16（24 时压上状态条 1 像素）。
const GAP: float = 16.0
## 挪开那一下的时长（不等它，人物动作照常同时开始）。
const SECONDS: float = 0.2
const BOARD_PARTS: Array[StringName] = [&"_enemy_used", &"_used_title", &"_status"]
const TUTORIAL_PARTS: Array[StringName] = [&"_bubble", &"_explain", &"_bar", &"_skip"]

## 这一手牌在两边（hold 手亮牌后）；收牌或下一手摊牌时复原。
var on: bool = false
var _spots: Array[Vector2] = SIDES.duplicate()


## 第 index 张牌（0＝你，1＝对手）在牌桌里的位置。
func position(board: HdDuelDeckBoard, index: int) -> Vector2:
	var spot: Vector2 = _spots[index] if on else CENTER[index]
	return board.call(&"_at_v", spot)


func size() -> Vector2:
	return SIZE * (SCALE if on else 1.0)


## 挪到两边：贴边位置夹进安全区、让开部件，存成设计坐标（之后重新排版只按倍率换算）。
func step(board: HdDuelDeckBoard) -> void:
	on = true
	var k: float = board.call(&"_k")
	var base: Vector2 = board.get_global_rect().position + board.call(&"_origin")
	var safe: Rect2 = DisplayLayout.safe_rect(board.get_viewport_rect().size)
	safe = Rect2((safe.position - base) / k, safe.size / k)
	var avoid: Array[Rect2] = _avoid_design(board, k, base)
	var card: Vector2 = SIZE * SCALE
	var tag: float = card.y * TAG
	for index: int in 2:
		var spot: Vector2 = SIDES[index]
		spot.x = clampf(spot.x, safe.position.x, safe.end.x - card.x)
		for part: Rect2 in avoid:
			if Rect2(spot - Vector2(0, tag), card + Vector2(0, tag)).intersects(part):
				spot.y = part.end.y + GAP + tag
		_spots[index] = spot
	# 用户 12-09 定两张齐平：都取让位后较低的那个高度。
	var low: float = maxf(_spots[0].y, _spots[1].y)
	_spots = [Vector2(_spots[0].x, low), Vector2(_spots[1].x, low)]


## 要让开的部件（看得见的）换到设计坐标。
func _avoid_design(board: HdDuelDeckBoard, k: float, base: Vector2) -> Array[Rect2]:
	var result: Array[Rect2] = []
	var owners: Array[Array] = [[board, BOARD_PARTS], [board.tutorial, TUTORIAL_PARTS]]
	for pair: Array in owners:
		var owner: Object = pair[0]
		if owner == null:
			continue
		for name: StringName in pair[1]:
			var node: Object = owner.get(name)
			var part: Control = node as Control
			if part != null and part.is_visible_in_tree():
				var rect: Rect2 = part.get_global_rect()
				result.append(Rect2((rect.position - base) / k, rect.size / k))
	return result
