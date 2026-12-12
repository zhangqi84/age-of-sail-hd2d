# 验收：无（A4 按键设置页、帮助页、航海日志实拍，供“定稿帧｜实机”对照；主导 2026-11-19：
# 给用户看的图必须是正式装配——从真实的一局里经正式入口打开，背景是真实画面的压暗模糊）。
# 装配真实 GameMain（发布配置 art_release 特性、HD 皮肤、HD-2D 视图），自建一局放到海上，然后：
#   按键设置：点齿轮 → 设置面板“操作”页“按键设置 ›” → 拍常态、最长格、等待、冲突、恢复默认问句 → 返回；
#   帮助：设置面板底部“帮助” → 拍操作页（键盘、手柄）、存档、致谢、许可证 → 返回；
#   航海日志：情报菜单 → “航海日志” → 拍最近一摊、前一摊 → 返回；
#   航海图：情报菜单 → “航海图” → 拍自动取景、放大写港名、细图 → 返回。
# 每条路径的返回都核对一遍（回到设置面板／情报菜单、焦点落回入口），结果打印成 NK2_A4_CHECK 行。
# 一个进程连续拍完全部帧与各档尺寸；只截图，不写偏好（user:// 隔离）、不存档。
# 用法（要窗口，不能无头；窗口起在屏幕外、不抢焦点）：
#   godot --path <repo> --position 6000,4000 --resolution 1920x1080 \
#     -s res://tests/visual/capture_a4_live.gd -- \
#     --data <内容目录> --outpath <目录> [--sizes 1920x1080,1280x720] [--pages keys,help,log]
extends SceneTree

const Scripted := preload("res://tests/flows/app/scripted_interaction.gd")


## 标题流程的交互：所有问句一律挂起不答（空应答表的 ScriptedInteraction 会直接 quit）。
class _Hold:
	extends Scripted
	signal never_answered

	func _next(_expected: String) -> Dictionary:
		await never_answered
		return {"cancelled": true}


var _main: GameMain
var _session: GameSession
var _data: GameData
var _out: String = ""
var _size: Vector2i = Vector2i(1920, 1080)
var _failures: int = 0


func _initialize() -> void:
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-a4live/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	var release: Callable = _release_feature
	ArtResolver.feature_probe = release
	ViewSet.feature_probe = release
	UiSkin.feature_probe = release
	create_timer(900.0, true, false, true).timeout.connect(func() -> void: ToolQuit.quit(self, 3))
	_run.call_deferred()


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


func _arg(key: String, fallback: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find(key)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else fallback


func _run() -> void:
	_out = _arg("--outpath", "user://a4live")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.views = ViewSet.new()
	_main.content_directory = _arg("--data", _main.content_directory)
	_data = GameData.load_from(_main.content_directory)
	_main.injected_data = _data
	# 标题菜单挂起不答：本夹具自建会话，不走标题流程。
	_main.injected_interaction = _Hold.new([], func(_message: String) -> void: pass)
	root.add_child(_main)
	await _wait(6)
	var pages: PackedStringArray = _arg("--pages", "keys,help,log,chart").split(",")
	for item: String in _arg("--sizes", "1920x1080,1280x720").split(","):
		var parts: PackedStringArray = item.split("x")
		_size = Vector2i(int(parts[0]), int(parts[1]))
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(_size)
		root.size = _size
		await _wait(6)
		await _new_session()
		await _to_sea()
		if "keys" in pages:
			await _keys()
		if "help" in pages:
			await _help()
		if "log" in pages:
			await _log()
		if "chart" in pages:
			await _chart()
	print("NK2_A4_DONE failures=%d" % _failures)
	ToolQuit.quit(self, 0 if _failures == 0 else 1)


## 与 capture_ui_consistency 相同：用 main 的真实交互自建一局，按新游戏流程提交开局。
func _new_session() -> void:
	var events: EventBus = EventBus.new()
	events.emitted.connect(_main._event)
	_session = GameSession.new(_data, _main.interaction, events)
	_session.adopt(GameState.new_game(_data, 0))
	var hero: Dictionary = _data.selectable_heroes()[0]
	var hero_id: int = hero["id"]
	_session.ctx.state.player.hero_id = hero_id
	_session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(_session)
	_session.supports_quit = true
	_session.music_can_toggle = func() -> bool: return true
	_session.save_store = SaveStore.new(MemorySaveBackend.new(), _data, EventBus.new())
	_session.ending_presenter = _main._present_ending
	_main.session = _session
	_main.presentation.attach_session(_session)
	await process_frame


func _to_sea() -> void:
	_session.ctx.state.world.current_port_id = -1
	_session.phase = GameFlow.Phase.SEA
	_main.switch_stage(GameFlow.Phase.SEA)
	# 等海上视图加载、HUD 摆好再拍（背景要是真实画面）。
	await _wait(120)


func _keys() -> void:
	var coordinator: GameUiCoordinator = _main.presentation
	coordinator.preference_button.pressed.emit()
	await _wait(8)
	var preferences: PreferencesPanel = coordinator.preferences_panel
	_check(preferences.visible, "齿轮打开设置面板")
	preferences._show_page(PreferencesPanel.PAGES.find("controls"))
	await _wait(2)
	preferences._bindings_button.pressed.emit()
	await _wait(10)
	var page: HdBindingPage = preferences._hd_bindings
	_check(page != null and page.visible, "“按键设置 ›”打开按键页")
	if page == null:
		return
	await _shot("key02_normal")
	page._focus_cell(page._order.find(&"app_sidebar_2"), 0)
	await _shot("key08b_longest_cell")
	page._focus_cell(page._order.find(&"app_stop"), 0)
	page.cell(&"app_stop", "keyboard").pressed.emit()
	await _shot("key03_waiting")
	_key(KEY_TAB)
	await _shot("key04_conflict")
	_key(KEY_ESCAPE)
	await _wait(2)
	_check(page.waiting_action() == &"", "Esc 取消改键")
	page._pager.go(0)
	page._reset.grab_focus()
	page._reset.pressed.emit()
	await _shot("key06_reset_confirm")
	page._answer_reset(false)
	await _wait(2)
	page._back.pressed.emit()
	await _wait(6)
	_check(not page.visible and preferences.visible, "按键页“返回”回到设置面板")
	_check(preferences._bindings_button.has_focus(), "焦点回到“按键设置”行")
	preferences._close()
	await _wait(6)
	_check(not preferences.visible, "设置面板关掉回到海上")


func _help() -> void:
	var coordinator: GameUiCoordinator = _main.presentation
	coordinator.preference_button.pressed.emit()
	await _wait(8)
	var preferences: PreferencesPanel = coordinator.preferences_panel
	var footer: Button = preferences.find_child("HelpFooter", true, false) as Button
	_check(footer != null and footer.is_visible_in_tree(), "设置面板底部有“帮助”钮")
	if footer == null:
		return
	footer.pressed.emit()
	await _wait(10)
	var help: HdHelpPage = coordinator.help_panel as HdHelpPage
	_check(help != null and help.visible, "“帮助”钮打开帮助页")
	if help == null:
		return
	help.set_device(&"keyboard")
	await _shot("help02_controls_keyboard")
	help.set_device(&"controller")
	await _shot("help03_controls_gamepad")
	help.set_device(&"keyboard")
	help.turn_page(1)
	await _shot("help04_save")
	help.turn_page(3)
	await _shot("help05_credits")
	help.turn_page(1)
	await _wait(6)
	help._pager.go(60)
	await _shot("help06_licenses")
	help._done.pressed.emit()
	await _wait(8)
	_check(not help.visible and preferences.visible, "帮助“返回”回到设置面板")
	var again: Button = preferences.find_child("HelpFooter", true, false) as Button
	_check(again != null and again.has_focus(), "焦点回到“帮助”钮")
	preferences._close()
	await _wait(6)


func _log() -> void:
	_fill_log(30)
	var task: Callable = func() -> void: await InfoMenuFlow.run(_session.ctx)
	task.call()
	await _wait(8)
	var ui: GameUi = _main.ui
	_check(ui.active and ui.menu_id == &"fleet.information", "情报菜单打开")
	ui.submit(Choice.answer(8))
	await _wait(10)
	var view: VoyageLogView = ui.voyage_log
	_check(view.visible, "“航海日志”打开日志本")
	await _shot("log02_full")
	view.turn(-1)
	await _shot("log04_previous")
	view._back.pressed.emit()
	await _wait(6)
	_check(not view.visible and ui.active and ui.menu_id == &"fleet.information", "返回回到情报菜单")
	ui.cancel()
	await _wait(6)


## 航海图：情报菜单 → “航海图” → 拍自动取景、放大写港名、细图（光标停在船所在的块）→ 回全图 → 返回情报菜单。
## 开局只测绘了伊比利亚一带；再测绘欧洲到黑海西岸一块、港口 0..11 设为已知，
## 东边留出未测绘区，近似定稿帧 图-02 的进度与留白。
func _chart() -> void:
	var state: GameState = _session.ctx.state
	for row: int in range(6, 19):
		for column: int in range(4, 21):
			ChartRules.mark(state.world, Vector2i(column, row), false)
	for port: int in 12:
		var location: PortLocation = NationDomain.location(state, port)
		if location != null:
			location.known = true
	var task: Callable = func() -> void: await InfoMenuFlow.run(_session.ctx)
	task.call()
	await _wait(8)
	var ui: GameUi = _main.ui
	_check(ui.active and ui.menu_id == &"fleet.information", "情报菜单打开（航海图）")
	ui.submit(Choice.answer(7))
	await _wait(12)
	var view: SeaChartView = ui.sea_chart
	_check(view.visible and not view.is_detail(), "“航海图”打开全图")
	await _shot("chart02_fit")
	view.zoom_by(SeaChartCamera.STEP)
	view.zoom_by(SeaChartCamera.STEP)
	await _wait(4)
	_check(view.shows_labels(), "放大后写港名")
	await _shot("chart03_zoom")
	view._submit()
	await _wait(12)
	_check(view.visible and view.is_detail(), "确认后进细图")
	await _shot("chart06_detail")
	view._submit()
	await _wait(8)
	_check(view.visible and not view.is_detail(), "细图任意键回全图")
	view._go_back()
	await _wait(8)
	_check(not view.visible and ui.active and ui.menu_id == &"fleet.information", "返回回到情报菜单")
	ui.cancel()
	await _wait(6)


## 写 n 条日志：出航、发现、入港、购买、海战轮流，日期逐日往后。海战取全部组合里成句最长的，
## 入港、出航取名字最长的港、三位数天数（主导 2026-11-19：用最长的那类记事验证换行顺延）。
func _fill_log(count: int) -> void:
	var state: GameState = _session.ctx.state
	var world: WorldService = _session.ctx.services.world
	var goods: Array[Dictionary] = _data.table(&"goods")
	var battle: Vector2i = _longest_battle()
	var port: int = _longest_port()
	state.voyage_log.clear()
	for index: int in count:
		state.calendar.month = 3 + floori(index / 28.0)
		state.calendar.day = index % 28
		match index % 5:
			0:
				world.append_voyage_log(VoyageLogRules.KIND_DEPARTURE, 120 + index, port)
			1:
				world.append_voyage_log(VoyageLogRules.KIND_PORT_FOUND, (index + 3) % 8)
			2:
				world.append_voyage_log(VoyageLogRules.KIND_ARRIVAL, 100 + index, port)
			3:
				var price: int = 1180 + index * 37
				var goods_id: int = goods[index % goods.size()]["id"]
				world.append_voyage_log(
					VoyageLogRules.KIND_PURCHASE,
					goods_id,
					price >> 16,
					price & 0xffff,
					60 + index * 9
				)
			_:
				world.append_voyage_log(VoyageLogRules.KIND_BATTLE, battle.x, battle.y)


## 海战句（国别 × 船队类别 × 结果）里显示最长的一组 [subject, detail]。
func _longest_battle() -> Vector2i:
	var best: Vector2i = Vector2i(11, 0)
	var longest: int = 0
	for nation: int in CombatText.NATION_OFFSETS.size():
		for unit: int in 10:
			for result: int in VoyageLogFlow.BATTLE_RESULTS.size():
				var entry: VoyageLogEntry = VoyageLogEntry.new()
				entry.kind = VoyageLogRules.KIND_BATTLE
				entry.subject = nation * 10 + unit
				entry.detail = result
				var ref: TextRef = VoyageLogFlow.entry_text(_session.ctx, entry)
				var shown: int = 0 if ref == null else _main.ui.label(ref).length()
				if shown > longest:
					longest = shown
					best = Vector2i(entry.subject, result)
	return best


## 名字最长的港口编号。
func _longest_port() -> int:
	var best: int = 0
	var longest: int = 0
	for port: int in 256:
		var entry: VoyageLogEntry = VoyageLogEntry.new()
		entry.kind = VoyageLogRules.KIND_PORT_FOUND
		entry.subject = port
		var ref: TextRef = VoyageLogFlow.entry_text(_session.ctx, entry)
		var shown: int = 0 if ref == null else _main.ui.label(ref).length()
		if shown > longest:
			longest = shown
			best = port
	return best


func _check(ok: bool, what: String) -> void:
	print("NK2_A4_CHECK %s %s %s" % ["ok" if ok else "FAIL", _size, what])
	if not ok:
		_failures += 1


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _wait(frames: int) -> void:
	for index: int in frames:
		await process_frame


func _shot(name: String) -> void:
	await _wait(12)
	var path: String = _out.path_join("%s_%dx%d.png" % [name, _size.x, _size.y])
	root.get_texture().get_image().save_png(path)
	print("NK2_A4_SHOT %s" % path)
