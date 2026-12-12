# A3 ⑥ 王宫拦截的淡出、停顿、淡入（hostile-entry-palace.md §三，原版 59AF 延时）。
# 整屏盖一层黑，盖住设施画面、对白框与立绘；演完才返回，期间按键不推进对白。只是表现，不读不改状态。
# 原版延时计数只取比例：被捕 15×6、逃脱 20×6，按 DELAY_PER_SECOND 换成现代停顿（被捕 0.6 秒、逃脱 0.8 秒）。
# 演出速度为 0 或无头运行时不演，立即返回。
class_name ScreenBlackout
extends CanvasLayer

## 盖在设施画面（10）、对白框（11）、立绘（12）与通知之上，低于战斗转场（SceneCrossfade 90）。
const LAYER: int = 85
const FADE_SECONDS: float = 0.4
## 原版延时计数 → 秒：90 → 0.6 秒、120 → 0.8 秒（现代化缩短，主导 11-17 定只还原节奏）。
const DELAY_PER_SECOND: float = 150.0
const MAX_HOLD: float = 1.5

var curtain: ColorRect


## 原版延时计数换成停顿秒数（不含淡出、淡入）。
static func hold_seconds(delay: int) -> float:
	return clampf(float(maxi(delay, 0)) / DELAY_PER_SECOND, 0.0, MAX_HOLD)


static func wanted(parent: Node, speed: float) -> bool:
	return (
		speed > 0.0
		and parent != null
		and parent.is_inside_tree()
		and DisplayServer.get_name() != "headless"
	)


## 在 parent 下演一遍；speed 为演出速度（1 为常速，越大越快）。不该演时立即返回。
static func play(parent: Node, delay: int, speed: float = 1.0) -> void:
	if not wanted(parent, speed):
		return
	var blackout: ScreenBlackout = ScreenBlackout.new()
	parent.add_child(blackout)
	await blackout.run(hold_seconds(delay) / speed, FADE_SECONDS / speed)
	blackout.queue_free()


func _init() -> void:
	name = "ScreenBlackout"
	layer = LAYER
	curtain = ColorRect.new()
	curtain.color = Color.BLACK
	curtain.modulate.a = 0.0
	curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 盖住期间吞掉鼠标；键盘由对白框自己等，演出期间流程不在等键。
	curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(curtain)


func run(hold: float, fade: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(curtain, "modulate:a", 1.0, fade)
	tween.tween_interval(hold)
	tween.tween_property(curtain, "modulate:a", 0.0, fade)
	await tween.finished
