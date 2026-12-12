# 载入底板期间让罗盘在主线程冻结时也转（用户 2026-11-24）：切舞台是一口气搭完的（时序要求视图当场就位），
# 搭的途中各处调 beat()，隔够 INTERVAL_MS 就转一下指针、只画界面这一帧并显示出来。
# 只在底板盖着、主线程上生效；没有底板时 beat() 立即返回，不做任何事。
# 画的途中关掉根视口的 3D：底板不透明，后面搭到一半的舞台不用画，一帧只剩几毫秒。
class_name LoadingPulse
extends RefCounted

const INTERVAL_MS: int = 30

## 这一轮冻结里补画了几帧（测试与录像核对用）。
static var frames: int = 0
static var _card: LoadingCard = null
static var _last: int = 0
static var _drawing: bool = false


## 底板已挂上：立刻显示一帧，之后的 beat() 生效。
static func start(card: LoadingCard) -> void:
	_card = card
	frames = 0
	_draw()


static func stop() -> void:
	_card = null


static func active() -> bool:
	return _card != null


static func beat() -> void:
	if _card == null or _drawing or OS.get_thread_caller_id() != OS.get_main_thread_id():
		return
	if Time.get_ticks_msec() - _last < INTERVAL_MS:
		return
	_draw()


static func _draw() -> void:
	if not is_instance_valid(_card) or not _card.is_inside_tree():
		_card = null
		return
	_drawing = true
	_card.turn()
	var viewport: Viewport = _card.get_viewport()
	var off: bool = viewport.disable_3d
	viewport.disable_3d = true
	LoadTrace.main_in("pulse.draw")
	RenderingServer.force_draw(true)
	LoadTrace.main_in("")
	viewport.disable_3d = off
	_last = Time.get_ticks_msec()
	frames += 1
	_drawing = false
