# HD 海战的原版效果音对时（主导 10-26）：规则层的炮声在发炮动画阶段一开始就发出，命中声也在 combat.shot 之前，
# 而 HD 视图收到 combat.shot 才放炮口火光、炮弹飞行与落点，直接播放时两声炮响都在火光之前、落点无声。
# 视图接管 audio.sfx / audio.sfx_clear：按到达顺序和战斗事件排进同一个播放队列，播到炮击时第一声对到火光、
# 其余对到第一发落点；接舷时清除之前的部分对到靠拢开始，清除对到演出结束；其他事件之前全部按原序放出。
# 只推迟、不重排、不丢：规则层发出的顺序与时机不变（tests/flows/test_original_sfx.gd 守着），忠实 2D 视图不接管。
class_name BattleSfxCues
extends RefCounted

## 接管的效果音：0 发炮与命中、1 接舷（中文11A53、11FCD、123EB）；排队中有声时其余效果音与清除也跟着排，免得插队。
const DEFERRED_IDS: Array[int] = [0, 1]

var sink: Callable
var _pending: Array[GameEvent] = []


## 是否由视图接管（接管的事件随后经 hold 进入待播）。速度 0（不演出）时不接管。
static func wanted(event: GameEvent, queued: bool, animation_speed: float) -> bool:
	if animation_speed <= 0.0:
		return false
	if event.type == &"audio.sfx_clear":
		return queued
	if event.type != &"audio.sfx":
		return false
	var raw: Variant = event.data.get("id", -1)
	var identifier: int = raw if raw is int else -1
	return queued or identifier in DEFERRED_IDS


static func is_sound(event: GameEvent) -> bool:
	return event != null and (event.type == &"audio.sfx" or event.type == &"audio.sfx_clear")


## 视图接管一条效果音：排到播放队列队尾，返回是否接管。
func take(
	event: GameEvent, queue: Array[BattleFrame], animation_speed: float, to: Callable
) -> bool:
	var queued: bool = (
		_pending.size() > 0
		or queue.any(func(frame: BattleFrame) -> bool: return is_sound(frame.event))
	)
	if not wanted(event, queued, animation_speed):
		return false
	sink = to
	var frame: BattleFrame = BattleFrame.new()
	frame.event = event
	queue.append(frame)
	return true


## 不再演出（离场、让给单挑）：队列里与待播的效果音按原序全部放出，返回剩下的战斗事件。
func flush(queue: Array[BattleFrame]) -> Array[BattleFrame]:
	var rest: Array[BattleFrame] = []
	for frame: BattleFrame in queue:
		if is_sound(frame.event):
			hold(frame.event)
		else:
			rest.append(frame)
	release()
	return rest


## 队列播到这条效果音：放进待播，等下一个炮击或接舷的时间点。
func hold(event: GameEvent) -> void:
	_pending.append(event)


func hold_if_sound(event: GameEvent) -> bool:
	if not is_sound(event):
		return false
	hold(event)
	return true


## 播其他战斗事件之前（战斗记录除外）：待播的全部按原序放出，不跨过别的演出。
func before(event: GameEvent) -> void:
	if event.type not in [&"combat.shot", &"combat.boarded", &"combat.log"]:
		release()


## 炮击：第一声对到第一发炮口火光，其余对到第一发落点；演出提前结束时余下的照样放出。
func shot(fx: BattleFxPlayer, attacker: int, target: int, damage: int) -> void:
	await fx.play_shot(attacker, target, damage, release.bind(1), release.bind(-1))
	release()


## 接舷：清除之前的接舷声对到靠拢开始，清除对到演出结束。
func board(fx: BattleFxPlayer, attacker: int, target: int) -> void:
	release_until_clear()
	await fx.play_boarding(attacker, target)
	release()


func pending() -> int:
	return _pending.size()


## 按原序放出前 count 条（count < 0 为全部）。
func release(count: int = -1) -> void:
	var total: int = _pending.size() if count < 0 else mini(count, _pending.size())
	for index: int in total:
		var event: GameEvent = _pending.pop_front()
		if sink.is_valid():
			sink.call(event)


## 放出第一条清除之前的部分（接舷声对到靠拢开始，清除留到演出结束）。
func release_until_clear() -> void:
	var count: int = 0
	while count < _pending.size() and _pending[count].type != &"audio.sfx_clear":
		count += 1
	release(count)
