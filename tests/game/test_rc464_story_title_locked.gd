# 验收：无（RC-464／RCW-0257 RC26 3/3：奥托伦敦酒馆马修对白中齿轮“返回标题画面”→“是”，回不到标题，进了单挑教程）
# 根因：剧情跑在设施会话建立之前（进门的建筑剧情），协调器在剧情开始时置位 _facility_story_active，但每帧投影
# “无设施”又把它清回 false，“返回标题”只灰一帧；答“是”后逐层退回把对白一页页翻过去，剧情走进了教程。
# 真实 main 与真实交互：奥托新开局按 王宫→造船厂→港务所→酒馆 走伦敦（进门前发 city.door），王宫晋见、酒馆马修等
# 剧情的每一页对白上“返回标题”都灰掉（修前王宫晋见同样没灰）；在马修第一句上直接确认返回（模拟问句开着时局面变了），
# 不排命令、不翻页。剧情结束后恢复可用。
extends UiWalkTest

const OTTO: int = 2
const LONDON: int = 29
const LONDON_BUILDINGS: Array[int] = [5, 2, 3, 1]
const PUB: int = 1


func _start_hero(hero_id: int) -> void:
	session.content_directory = OS.get_environment("NEWKOUKAI2_DATA")
	session.adopt(GameState.new_game(data, 0))
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	main.presentation.attach_session(session)
	session.phase = GameFlow.Phase.PORT
	await get_tree().process_frame


func _enter_city(port: int) -> void:
	session.ctx.state.world.current_port_id = port
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(port), port)
	CityActorFlow.initialize(session.ctx, city._walk)
	main.switch_stage(GameFlow.Phase.PORT)
	for frame: int in 30:
		await get_tree().process_frame


func test_matthew_pub_story_locks_return_title() -> void:
	if not ready_to_walk():
		return
	await _start_hero(OTTO)
	await _enter_city(LONDON)
	var state: GameState = session.ctx.state
	var leave: LeaveGame = main.presentation.leave_game
	var runner: EventRunner = session.ctx.services.story.runner
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"keyboard")
	var queued: Array[StringName] = []
	leave.queue_action = func(action: StringName) -> void: queued.append(action)
	var pages: Array[int] = [0]
	var allowed_pages: Array[String] = []
	var story_pages: Array[int] = [0]
	var tried: Array[bool] = [false]
	walker.on_wait = func(w: UiWalker) -> void:
		if not main.text_box.active:
			return
		pages[0] += 1
		if runner.running <= 0:
			return
		story_pages[0] += 1
		var allowed: bool = leave.state().get("title_allowed", true)
		if allowed:
			allowed_pages.append(w.where)
		if not tried[0] and w.where == "建筑 %d" % PUB:
			# 实机：问句开着时（或置灰失效时）答“是”。剧情演出中不排 return_title、不逐层翻对白。
			tried[0] = true
			leave.start_return()
			assert_eq(leave._unwinding, 0, "剧情中确认返回：不逐层退回")
			assert_false(queued.has(&"return_title"), "剧情中确认返回：不排 return_title")
	var deck: Dictionary = UiDeckWalk.new_log()
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		match w.kind():
			&"deck":
				return UiDeckWalk.step(w, deck)  # RC-475：剧情单挑与生产同为甲板读招
			&"combat":
				var values: Array[int] = w.combat_values()
				if values.is_empty():
					return {"op": UiWalker.CANCEL}
				return {"op": UiWalker.PICK, "value": values[0]}
			&"confirm":
				return {"op": UiWalker.YES}
			&"name":
				return {"op": UiWalker.NAME, "text": NAME_TEXT}
		return {"op": UiWalker.CANCEL}
	for building: int in LONDON_BUILDINGS:
		if building == PUB:
			state.calendar.tick = 30
		walker.where = "建筑 %d" % building
		session.events.emit(&"city.door", {"building_id": building})
		var task: Callable = func() -> void: await PortFlow.visit(session.ctx, LONDON, building)
		# 含马修甲板读招单挑，按游戏秒计上限防无头高帧率先用尽帧数（同 test_ui_walk_combat）。
		var ended: bool = await walker.run(task, policy, 0, 333.0)
		report(walker, &"keyboard", ended, "建筑 %d" % building)
		if not ended:
			return
	assert_true(tried[0], "走到过剧情对白（马修欢迎会）")
	assert_gt(story_pages[0], 3, "剧情对白不止一页")
	assert_eq(allowed_pages, [] as Array[String], "剧情每一页“返回标题”都灰掉")
	assert_eq(runner.running, 0, "剧情结束后执行器归零")
	var after: bool = leave.state().get("title_allowed", false)
	assert_true(after, "剧情结束后“返回标题”恢复可用")
	assert_eq(session.phase, GameFlow.Phase.PORT, "没有回标题，仍在港内")
