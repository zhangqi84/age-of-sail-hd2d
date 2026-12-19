# 验收：无（A4 新-09 开场章题卡在场期间舞台不响应移动，收卡当帧放开；主导 2026-11-15）
# 上半用合成城市视图验证“锁住时按住方向键主角格坐标不变”；下半用真实主场景验证章题卡确实上锁、收卡解锁。
extends UiWalkTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")


func test_held_direction_does_not_move_hero_while_stage_is_locked() -> void:
	GameInputActions.register()
	var synthetic: GameData = GameData.load_from(SyntheticData.write_package())
	var title: GameSession = GameSession.new(
		synthetic, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(title.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	title.ctx.services.city._walk = walk
	var port: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(port)
	var view: Hd2dCityView = port.get_node("View")
	view.configure(title, ArtResolver.new("user://missing-hd2d"), 1000.0)
	view.idle_frames = false
	view.enter(0, walk)
	var start: Vector2i = walk.position()
	view.set_input_paused(true)
	var probe: Array[CityCommand] = []
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame
	view.controls._unhandled_input(_arrow(true))
	for frame: int in 6:
		await get_tree().process_frame
	assert_true(probe.is_empty(), "锁住时按住方向键不发移动指令")
	assert_eq(view.controls.move_vector(), Vector2.ZERO)
	assert_eq(walk.position(), start, "主角格坐标不变")
	view.set_input_paused(false)
	view.controls._unhandled_input(_arrow(true))
	for frame: int in 6:
		await get_tree().process_frame
	assert_false(probe.is_empty(), "放开后同一个键就能走")
	view.controls._unhandled_input(_arrow(false))
	view.leave()


func test_chapter_card_locks_stage_until_it_closes() -> void:
	if main == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	main._chapter.instant = false
	var hero_id: int = session.ctx.state.player.hero_id
	session.events.emit(&"app.game_started", {"hero": hero_id})
	assert_true(main._chapter.is_open(), "点“出航”后亮出章题卡")
	session.events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.PORT})
	var view: Node = main.stage.get_node_or_null("View")
	assert_not_null(view)
	if view == null:
		return
	var controls: TravelInput = view.get("controls")
	assert_true(controls.paused, "章题卡在场：舞台输入锁住")
	# 港口建城与章题卡淡出（FADE_OUT = 0.45 秒）均按真实时间推进，快机器无头改按游戏时间设上限。
	var ready_budget: GameTimeBudget = GameTimeBudget.new(20.0)
	while ready_budget.left():
		await get_tree().process_frame
		ready_budget.spend(main)
		if main._chapter._stage_ready:
			break
	assert_true(main._chapter._stage_ready, "港口舞台就绪")
	assert_true(main._chapter.is_open(), "没停够时间，章题卡还在")
	assert_true(controls.paused, "舞台就绪后、收卡之前仍然锁着")
	main._chapter._skip = true
	var close_budget: GameTimeBudget = GameTimeBudget.new(10.0)
	while close_budget.left():
		await get_tree().process_frame
		close_budget.spend(main)
		if not main._chapter.is_open():
			break
	assert_false(main._chapter.is_open())
	assert_false(controls.paused, "收卡当帧放开")


func _arrow(pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_RIGHT
	event.physical_keycode = KEY_RIGHT
	event.pressed = pressed
	return event
