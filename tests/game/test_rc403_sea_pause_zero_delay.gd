# 验收：无（RC-403，RCW-0236 RC18：航海速度设为 0 时在海上点齿轮打开设置，进程访问违例退出）
# 暂停中（设置、退出确认）收到空拍会重新计时；航海速度 0 时原来按 0 秒走延迟调用，当场又交空拍，
# 同一帧无限追加延迟调用，撑爆消息队列后崩溃。改为暂停中至少隔 PAUSED_RECHECK_SECONDS 再计，经时钟走。
# 夹具同 test_hd2d_sea_idle_and_pick（手动时钟，断言不依赖墙上时间）。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func _view() -> Hd2dSeaView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.enter(session.ctx.state)
	return view


func test_zero_sea_delay_pause_rearms_through_clock_not_same_frame() -> void:
	var view: Hd2dSeaView = _view()
	var clock: ManualSeaClock = ManualSeaClock.new()
	view.clock = clock
	view.session.ctx.state.settings.sea_delay = 0
	assert_eq(view.idle_seconds(), 0.0)
	var probe: Array[SeaCommand] = []
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	view.controls.set_paused(true)
	var token: int = view._idle_token
	for frame: int in 5:
		await get_tree().process_frame
	assert_lt(view._idle_token - token, 3, "暂停中不在同一帧里反复重新计时")
	assert_eq(clock.pending(), 1, "暂停中经时钟按下限重新计时")
	assert_eq(probe.size(), 0, "暂停时不交无输入步")
	clock.advance(Hd2dSeaView.PAUSED_RECHECK_SECONDS)
	await get_tree().process_frame
	assert_eq(probe.size(), 0, "仍在暂停：到点后再按下限计一次")
	assert_eq(clock.pending(), 1)
	view.controls.set_paused(false)
	clock.advance(Hd2dSeaView.PAUSED_RECHECK_SECONDS)
	await get_tree().process_frame
	assert_eq(probe.size(), 1, "解除暂停后照常交无输入步")
	assert_true(probe[0].cancelled)
	view.leave()


## 航海速度 0（设置里最快一档；本夹具的 SessionSettings 代码默认值也是 0）。真实新开局读数据 initial_state，
## 是 5，见 test_new_game_real_path_sea_delay（RC-403 更正）。设置页（_open_preferences）与
## 退出确认（_open_quit_prompt）都经 GameUiCoordinator._pause_travel → set_input_paused 暂停海上，两路各走一遍。
func test_zero_sea_delay_survives_preferences_and_quit_prompt() -> void:
	assert_eq(SessionSettings.new().sea_delay, 0, "夹具航海速度为 0（最快一档）")
	for entry: String in ["preferences", "quit_prompt"]:
		var view: Hd2dSeaView = _view()
		assert_eq(view.session.ctx.state.settings.sea_delay, 0, "%s：开局状态未改设置" % entry)
		var clock: ManualSeaClock = ManualSeaClock.new()
		view.clock = clock
		var probe: Array[SeaCommand] = []
		var wait: Callable = func() -> void: probe.append(await view.request_input())
		wait.call()
		view.set_input_paused(true)
		var token: int = view._idle_token
		for frame: int in 5:
			await get_tree().process_frame
		assert_lt(view._idle_token - token, 3, "%s：暂停中不在同一帧里反复重新计时" % entry)
		assert_eq(probe.size(), 0)
		view.set_input_paused(false)
		clock.advance(Hd2dSeaView.PAUSED_RECHECK_SECONDS)
		await get_tree().process_frame
		assert_eq(probe.size(), 1, "%s：关掉后照常交无输入步" % entry)
		view.leave()
