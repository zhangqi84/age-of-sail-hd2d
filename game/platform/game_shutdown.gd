# #135：写保护档完成后展开表现层等待链；不修改存档或规则状态。
class_name GameShutdown
extends Node
signal prepared
## 展开等待链最多等这么多帧（约 3 秒）；流程卡住时也照常退出，不让进程挂住（RC-076）。
const UNWIND_FRAMES: int = 180
var closing: bool = false
var ready_to_quit: bool = false
var flow_running: bool = false
var graceful: bool = false
var _main: GameMain


func configure(main: GameMain) -> void:
	_main = main


func request_quit(code: int = 0) -> void:
	await prepare()
	# 非保护点 prepare 不唤醒业务；退出前仍要展开挂起的流程，否则泄漏到进程退出时崩溃（见 unwind）。
	await unwind()
	get_tree().quit(code)


func handle_event(_event: GameEvent) -> bool:
	return closing


func prepare() -> void:
	if closing:
		if not ready_to_quit:
			await prepared
		return
	closing = true
	# WM_CLOSE调用此处之前已同步完成notify_suspend；退出期间不允许resume删档。
	_main.platform.on_suspend(Callable())
	_main.platform.on_resume(Callable())
	graceful = _can_unwind()
	if not graceful:
		# 非保护点：prepared 之前不得唤醒业务、替换上下文或改变等待计时；退出前的展开见 unwind。
		ready_to_quit = true
		prepared.emit()
		return
	if _main.interaction != null:
		# 只废弃等待计时；关闭唤醒不构造新的菜单空转随机消耗。
		_main.interaction.clock = func() -> int: return 0
		_main.interaction.timing_abandoned = true
	if _main.session != null:
		_main.session.abandon_for_quit()
	_release_inputs()
	var waited: int = 0
	while flow_running and waited < UNWIND_FRAMES:
		await get_tree().process_frame
		_release_inputs()
		waited += 1
	if flow_running:
		# 保护档已在关窗时写好；这里只放弃等待，不再唤醒业务。
		Diagnostics.warn(&"app.shutdown_unwind_timeout", {"frames": waited})
	# 先让所有同帧await返回，再让queue_free和事件栈完成。
	await get_tree().process_frame
	await get_tree().process_frame
	ready_to_quit = true
	prepared.emit()


## 退出或销毁 GameMain 之前（request_quit；测试收尾经 GameMain.prepare_shutdown）：prepare 在非保护点
## 不唤醒业务，流程协程就停在已释放节点的信号上，永远不恢复也不释放，连带整个会话泄漏到进程退出；
## GDScript 清理时按脚本加载顺序析构这些协程，某些顺序下访问已释放的锁，进程退出码 -1073741819
## （玩家看到退出时弹系统错误）。这里在 prepared 之后（保护档早已写好、不再存档）放弃上下文、
## 释放输入，让挂起的协程走完（与 prepare 的保护点展开相同）；旧上下文的 state 已清空，业务改不到存档状态。
func unwind() -> void:
	if not flow_running:
		return
	if _main.session != null and _main.session.phase != GameFlow.Phase.QUIT:
		_main.session.abandon_for_quit()
	_release_inputs()
	var waited: int = 0
	while flow_running and waited < UNWIND_FRAMES:
		await get_tree().process_frame
		_release_inputs()
		waited += 1
	if flow_running:
		Diagnostics.warn(&"app.shutdown_unwind_timeout", {"frames": waited})
	await get_tree().process_frame
	await get_tree().process_frame


func _release_inputs() -> void:
	if _main.combat_host != null:
		_main.combat_host.clear()
	if is_instance_valid(_main.stage):
		var view: Node = _main.stage.get_node_or_null("View")
		if view != null and view.has_method("leave"):
			view.call("leave")
	if _main.ui != null:
		_main.ui.release_for_quit()
	if _main.text_box != null:
		_main.text_box.release_for_quit()


func _can_unwind() -> bool:
	if _main.session == null:
		return true
	var session: GameSession = _main.session
	if session.phase == GameFlow.Phase.TITLE:
		return true
	# 海上与港内（DEC-CITY-SAVE）功能菜单里只有存读档列表是安全点；菜单开着时不会同时在逐步等待。
	if session.phase in [GameFlow.Phase.SEA, GameFlow.Phase.PORT] and session.manual_save_open:
		return _main.ui.is_save_list_open()
	if _main.interaction == null or not _main.interaction.is_waiting_step_input():
		return false
	if _main.combat_host != null:
		if is_instance_valid(_main.combat_host.battle) or is_instance_valid(_main.combat_host.duel):
			return false
	return (
		(session.phase == GameFlow.Phase.PORT and _main.interaction.step_input_kind == &"city")
		or (session.phase == GameFlow.Phase.SEA and _main.interaction.step_input_kind == &"sea")
	)
