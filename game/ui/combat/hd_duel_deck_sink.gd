# 需求：RC-096（用户 12-08 定）、RC-483
# 托盘连手牌收到屏幕下沿以下，让脚下动作全程可见：亮牌两张落到台中就收下，交锋、受击、走位全程收着，
# 下一手摊牌时再升起（RC-483：近身时站位线压在托盘上沿，交锋期间托盘升着会挡住双方的脚）。
class_name HdDuelDeckSink
extends RefCounted

## 收下、升起各用时（秒）。
const SECONDS: float = 0.18

## 现在是否收着（重复收或重复升直接忽略，不让手牌跳回起点再动一遍）。
var sunk: bool = false

var _tween: Tween


## down 为真收到底，为假升回原位。depth 为手牌要下沉的像素（手牌排布区上沿到屏幕下沿）。
func run(
	owner: Node, frame: HdDuelDeckFrame, hand: HdDuelDeckHand, down: bool, depth: float
) -> void:
	if down == sunk:
		return
	stop(hand)
	if not owner.is_inside_tree():
		return
	sunk = down
	var to: float = 1.0 if down else 0.0
	hand.position.y = 0.0 if down else maxf(depth, 0.0)
	_tween = owner.create_tween().set_parallel(true)
	_tween.tween_property(frame, "tray_drop", to, SECONDS)
	_tween.tween_property(hand, "position:y", to * maxf(depth, 0.0), SECONDS)


## 等当前这次收放放完（动画被收掉也算完）；返回时托盘与手牌必在终值。
## 不能另开同长的计时器去等：同一帧里引擎先走计时器、后走补间，计时器到点那帧补间还差最后一步（RC-483 复验偶发）。
func wait(owner: Node) -> void:
	while _tween != null and _tween.is_valid() and _tween.is_running() and owner.is_inside_tree():
		await owner.get_tree().process_frame


## 收着时托盘换了摆法（亮牌、结算两拍手牌区位置会变）：手牌直接对到新的下沉深度，不露出牌顶。
func refit(frame: HdDuelDeckFrame, hand: HdDuelDeckHand, depth: float) -> void:
	if not sunk:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	frame.tray_drop = 1.0
	hand.position.y = maxf(depth, 0.0)


## 收掉收放动画，手牌回原位（终局、新开一场时托盘由各自的流程接管）。
func stop(hand: HdDuelDeckHand) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	sunk = false
	hand.position.y = 0.0
