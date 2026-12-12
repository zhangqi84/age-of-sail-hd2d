# 验收：无（退出崩溃回归夹具，由 test_quit_facility_menu 在新进程里运行，非 GUT）
# 城里开着设施菜单（非保护点）时走正式退出 GameShutdown.request_quit，进程应以 0 正常结束。
# 先引用 UiSkin，复现 GUT 分片里先加载界面皮肤、后建 GameMain 的脚本加载顺序：
# 这个顺序下，泄漏到退出的流程协程在 GDScript 清理时访问违例（Windows 退出码 -1073741819）。
extends SceneTree


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


var _main: GameMain
var _session: WeakRef


func _initialize() -> void:
	GodotSubprocess.isolate_user_dir("quit-probe")
	GodotSubprocess.arm_watchdog(self, 90.0, "NK2_QUIT_PROBE")
	_main = GameMain.new()
	_main.views = ViewSet.new()
	_main.content_directory = CityFixture.package()
	_main.injected_data = GameData.load_from(_main.content_directory)
	_main.platform = MemoryPlatform.new()
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	for frame: int in 4:
		await process_frame
	_main.session.events.emitted.connect(_fix_origin)
	for choice: Choice in [
		Choice.answer(1),
		Choice.answer(0),
		Choice.answer(1),
		Choice.cancel(),
		Choice.cancel(),
		Choice.answer(1)
	]:
		await _wait_menu()
		_main.ui.submit(choice)
	for frame: int in 120:
		await process_frame
		if _main.interaction.is_waiting_step_input():
			break
	if not _main.interaction.is_waiting_step_input():
		print("NK2_QUIT_PROBE 没进城")
		quit(2)
		return
	(_main.interaction.city_view as Hd2dCityView).controls.answered.emit(&"move", 0)
	await _wait_menu()
	if not _main.ui.active:
		print("NK2_QUIT_PROBE 设施菜单没打开")
		quit(3)
		return
	print("NK2_QUIT_PROBE menu=", _main.ui.menu_id)
	_session = weakref(_main.session)
	_main.platform.notify_suspend()
	_main.shutdown.request_quit()


func _wait_menu() -> void:
	for frame: int in 120:
		await process_frame
		if _main.ui.active:
			return


## 合成模板的未知海上原点不是可存范围；同 test_shutdown 夹具补合法值。
func _fix_origin(event: GameEvent) -> void:
	if event.type == &"app.phase_changed" and event.data.get("phase") == GameFlow.Phase.PORT:
		_main.session.ctx.state.world.current_port_id = 0
		_main.session.ctx.state.world.saved_sea_x = 0
		_main.session.ctx.state.world.saved_sea_y = 0


func _finalize() -> void:
	print("NK2_QUIT_PROBE session_alive=", _session != null and _session.get_ref() != null)
