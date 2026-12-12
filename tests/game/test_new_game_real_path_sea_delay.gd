# 需求：REQ-M13-INPUT   验收：无（RC-403 补证：真实新开局路径下航海速度的取值，查有没有被 0 覆盖或被上一局带过来）
# 走和玩家一样的路径：标题“新游戏”→选主角→确认→两段姓名→进港口城市，全程真实点击；
# 进城后立即读 state.settings.sea_delay。另走“标题改设置别的项→新游戏”“上一局改成 0→回标题→新游戏”。
# 用真实内容（NEWKOUKAI2_DATA）与发布配置。
extends HdReleaseTest

## 等进城的帧数上限。
const CITY_FRAMES: int = 3000


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


var _data: GameData
var _initial_delay: int = -1


func before_each() -> void:
	await super.before_each()
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		return
	_data = GameData.load_from(directory)
	var initial: Dictionary = _data.initial_state()
	var defaults: Dictionary = initial["settings"]
	_initial_delay = SessionSettings.from_dict(defaults).sea_delay


func test_each_hero_new_game_keeps_data_default() -> void:
	if _data == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var heroes: int = _data.selectable_heroes().size()
	assert_eq(heroes, 6, "六位主角")
	for hero: int in heroes:
		var main: GameMain = await _new_main()
		var reached: bool = await _title_to_city(main, hero)
		assert_true(reached, "第 %d 位主角进城" % hero)
		var delay: int = main.session.ctx.state.settings.sea_delay
		gut.p("NK2_SEA_DELAY 主角 %d 新开局进城 sea_delay=%d（数据默认 %d）" % [hero, delay, _initial_delay])
		assert_eq(delay, _initial_delay, "第 %d 位主角新开局照数据默认值" % hero)
		await _close(main)


func test_title_preferences_other_row_then_new_game() -> void:
	if _data == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var main: GameMain = await _new_main()
	assert_true(await _menu(main, &"app.title"), "标题菜单")
	_key(KEY_F12)
	var panel: PreferencesPanel = main.presentation.preferences_panel
	assert_true(await _until(func() -> bool: return panel.visible), "标题打开设置")
	var settings: SessionSettings = main.session.ctx.state.settings
	var follow_before: int = settings.scroll_range
	var follow: Button = panel.find_child("SeaFollow", true, false) as Button
	var row_shown: bool = follow != null and follow.is_visible_in_tree()
	gut.p("NK2_SEA_DELAY 标题设置页有存档项行：%s" % row_shown)
	if row_shown:
		follow.grab_focus()
		await get_tree().process_frame
		_key(KEY_RIGHT)
		await get_tree().process_frame
	gut.p(
		(
			"NK2_SEA_DELAY 标题改镜头跟船 %d→%d，sea_delay=%d"
			% [follow_before, settings.scroll_range, settings.sea_delay]
		)
	)
	await RealInput.press(self, panel.back_button())
	assert_true(await _until(func() -> bool: return not panel.visible), "关掉设置")
	assert_true(await _title_to_city(main, 0), "改设置后新游戏进城")
	var state: GameState = main.session.ctx.state
	gut.p(
		(
			"NK2_SEA_DELAY 标题改别的项后新开局 sea_delay=%d scroll_range=%d"
			% [state.settings.sea_delay, state.settings.scroll_range]
		)
	)
	assert_eq(state.settings.sea_delay, _initial_delay, "标题改别的项不动航海速度")
	await _close(main)


func test_previous_game_zero_then_title_new_game() -> void:
	if _data == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var main: GameMain = await _new_main()
	assert_true(await _title_to_city(main, 0), "第一局进城")
	# 上一局（等同读了一份 0 的旧档）：航海速度为 0。
	main.session.ctx.state.settings.sea_delay = 0
	main.presentation.leave_game.ask_title()
	await RealInput.press(self, main.presentation.quit_prompt.yes_button())
	assert_true(await _menu(main, &"app.title"), "回到标题")
	gut.p("NK2_SEA_DELAY 回标题后 sea_delay=%d" % main.session.ctx.state.settings.sea_delay)
	assert_true(await _title_to_city(main, 0), "回标题后新游戏进城")
	var delay: int = main.session.ctx.state.settings.sea_delay
	gut.p("NK2_SEA_DELAY 上一局 0→回标题→新开局 sea_delay=%d" % delay)
	assert_eq(delay, _initial_delay, "上一局的航海速度不带进新开局")
	await _close(main)


## 走生产关机的 prepare_shutdown 放弃上下文、释放输入，让挂起的流程协程走完再释放；
## 直接 queue_free 会把流程协程泄漏到进程退出，退出析构时偶发崩溃（l7-stack-full 的 gut3 分片退出码 0xC0000005）。
func _close(main: GameMain) -> void:
	if not is_instance_valid(main):
		return
	await main.prepare_shutdown()
	main.queue_free()
	await get_tree().process_frame


func _new_main() -> GameMain:
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	main.content_directory = OS.get_environment("NEWKOUKAI2_DATA")
	main.injected_data = _data
	main.platform = MemoryPlatform.new()
	add_child_autofree(main)
	for frame: int in 6:
		await get_tree().process_frame
	return main


## 标题→新游戏→选第 hero 位主角→确认→两段姓名照默认→确认→进港口城市逐步输入，全程真实点击。
func _title_to_city(main: GameMain, hero: int) -> bool:
	var host: GameUi = main.ui
	var heroes_done: bool = false
	var picked: bool = false
	for frame: int in CITY_FRAMES:
		await get_tree().process_frame
		if (
			main.session.phase == GameFlow.Phase.PORT
			and main.interaction.is_waiting_step_input()
			and not host.active
		):
			return true
		if main.text_box.active and not host.active:
			main.text_box.advance()
			continue
		var view: HeroSelectView = host.hero_select
		var target: Button = null
		if is_instance_valid(view) and view.is_visible_in_tree():
			heroes_done = true
			if view._departure.visible:
				target = view._departure.go
			elif (
				not picked and hero < view._cells.size() and view._cells[hero].is_visible_in_tree()
			):
				target = view._cells[hero]
				picked = true
			elif view._accept.is_visible_in_tree() and not view._accept.disabled:
				target = view._accept
			else:
				continue
		elif not host.active or not host.is_menu_ready() or host._buttons.is_empty():
			continue
		elif host.menu_id == &"app.title":
			if heroes_done:
				return false
			target = host._buttons[1]
		else:
			target = host._buttons[0]
		await RealInput.press(self, target)
		for wait: int in 4:
			await get_tree().process_frame
	gut.p("NK2_SEA_DELAY 没进城：阶段 %s 菜单 %s" % [main.session.phase, host.menu_id])
	return false


func _menu(main: GameMain, id: StringName) -> bool:
	return await _until(
		func() -> bool: return main.ui.active and main.ui.menu_id == id and main.ui.is_menu_ready()
	)


func _until(done: Callable, frames: int = 600) -> bool:
	for frame: int in frames:
		var now: bool = done.call()
		if now:
			return true
		await get_tree().process_frame
	var last: bool = done.call()
	return last


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
