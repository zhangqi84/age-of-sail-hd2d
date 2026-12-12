# 验收：无（海上视图节奏计时的注入点；只换时钟来源，不改节奏规则）。
# 海上视图的时钟：取当前时刻（微秒）、过若干秒后回调。正式运行用引擎时钟与 SceneTreeTimer；
# 用例换成可手动推进的时钟（tests/support/manual_sea_clock.gd），断言不再依赖墙上时间与服务器负载。
class_name SeaClock
extends RefCounted


func now_usec() -> int:
	return Time.get_ticks_usec()


## seconds 秒后调用 done（只调一次）。
func after(tree: SceneTree, seconds: float, done: Callable) -> void:
	tree.create_timer(seconds).timeout.connect(done)
