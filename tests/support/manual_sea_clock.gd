# 验收：无（用例用的手动海上时钟：时间只在 advance 时前进，到点回调按到点先后同步执行）。
# 回调里再挂的计时（如暂停中重新计时）若在本次推进的终点之前到点，也在同一次 advance 里执行。
class_name ManualSeaClock
extends SeaClock

var usec: int = 0
## 待触发：[到点微秒, 回调]。
var _pending: Array[Array] = []


func now_usec() -> int:
	return usec


func after(_tree: SceneTree, seconds: float, done: Callable) -> void:
	_pending.append([usec + roundi(seconds * 1e6), done])


## 推进 seconds 秒，途中到点的回调依次执行。
func advance(seconds: float) -> void:
	var target: int = usec + roundi(seconds * 1e6)
	while true:
		var next: int = -1
		for index: int in _pending.size():
			var at: int = _pending[index][0]
			if at <= target and (next < 0 or at < _pending[next][0]):
				next = index
		if next < 0:
			break
		var due: Array = _pending.pop_at(next)
		var at_usec: int = due[0]
		usec = maxi(usec, at_usec)
		var done: Callable = due[1]
		done.call()
	usec = target


func pending() -> int:
	return _pending.size()
