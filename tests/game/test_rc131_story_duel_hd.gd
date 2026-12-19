# 验收：无（RC-131 P0：剧情中途开打的单挑被设施剧情底图盖住）
# 现象：HD 皮肤下奥托开局，酒馆马修欢迎会“那么现在就让你承认。”之后只剩背景和齿轮，
# 没有单挑面板，任何输入都推进不了。
# 根因：剧情在设施门口触发时垫的室内底图（FacilityStoryBackdrop，层 7）要到剧情结束才收，
# 剧情中途 E8 开打的单挑（层 6）被整个盖住。面板其实在等指令，只是看不见。
# HD 皮肤、真实 main 与真实交互：奥托新开局后按 王宫→造船厂→港务所→酒馆 走伦敦的设施（进门前发
# city.door，同真实走进门），剧情单挑要出牌桌（RC-475 起与生产同为甲板读招）、不被底图盖住、能打完，流程正常结束。
# 另按区各搭一次严格素材模式下的单挑街道侧景，确认缺图只报错、不打断单挑（面板照常出现）。
extends UiWalkTest

const OTTO: int = 2
const LONDON: int = 29
const LONDON_BUILDINGS: Array[int] = [5, 2, 3, 1]
const PUB: int = 1


func _start_hero(hero_id: int) -> void:
	# 剧情脚本只有会话知道内容目录时才装载（底座没设，剧情钩子不会触发）。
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
	# 同截图夹具：先进城（城市行走状态在），设施访问才会开始。
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(port), port)
	CityActorFlow.initialize(session.ctx, city._walk)
	main.switch_stage(GameFlow.Phase.PORT)
	for frame: int in 30:
		await get_tree().process_frame


func test_otto_pub_story_duel_reaches_command_panel() -> void:
	if not ready_to_walk():
		return
	await _start_hero(OTTO)
	await _enter_city(LONDON)
	var state: GameState = session.ctx.state
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(main.presentation)
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"keyboard")
	var turns: Array[int] = [0]
	var covered: Array[int] = [0]
	var deck: Dictionary = UiDeckWalk.new_log()
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		match w.kind():
			&"deck":
				# RC-475：走查与生产同为甲板读招，剧情单挑出的是牌桌。
				turns[0] += 1
				if backdrop.picture.is_visible_in_tree():
					covered[0] += 1
				return UiDeckWalk.step(w, deck)
			&"combat":
				turns[0] += 1
				if backdrop.picture.is_visible_in_tree():
					covered[0] += 1
				var values: Array[int] = w.combat_values()
				w.where = "剧情单挑/第 %d 手" % turns[0]
				if values.is_empty():
					return {"op": UiWalker.CANCEL}
				return {"op": UiWalker.PICK, "value": values[turns[0] % values.size()]}
			&"confirm":
				return {"op": UiWalker.YES}
			&"name":
				return {"op": UiWalker.NAME, "text": NAME_TEXT}
		return {"op": UiWalker.CANCEL}
	var backdrop_seen: Array[bool] = [false]
	session.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"combat.duel_started":
				backdrop_seen[0] = backdrop.picture.texture != null
	)
	for building: int in LONDON_BUILDINGS:
		if building == PUB:
			# 同 route_otto：欢迎会在酒馆营业时段（tick 24–60）。
			state.calendar.tick = 30
		# 真实游玩走到门口先发 city.door（底图据此取这家店），再开始访问。
		session.events.emit(&"city.door", {"building_id": building})
		var task: Callable = func() -> void: await PortFlow.visit(session.ctx, LONDON, building)
		# 甲板读招单挑动画按真实时间播放；快机器无头帧率不封顶，改按游戏秒计上限（同 test_ui_walk_combat）。
		var ended: bool = await walker.run(task, policy, 0, 333.0)
		report(walker, &"keyboard", ended, "建筑 %d" % building)
		if not ended:
			return
	assert_gt(turns[0], 0, "马修剧情单挑出现过牌桌")
	var result: bool = deck["result"]
	assert_true(result, "剧情单挑打到终局")
	assert_true(backdrop_seen[0], "开打时剧情底图在（复现 RC-131 的前提）")
	assert_eq(covered[0], 0, "单挑期间酒馆底图不盖住单挑画面与面板")
	assert_false(backdrop.picture.visible, "剧情结束底图收起")


## 严格素材模式下各文化区各搭一次剧情单挑的街道侧景：缺图只记录，单挑照常开打、面板出现。
## 同时列出各区侧景缺的素材（按区取材质只有部分区有的情况），供补图参考。
func test_strict_side_framing_each_region_reaches_panel() -> void:
	if not ready_to_walk():
		return
	await _start_hero(OTTO)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var regions: Dictionary = {}
	for row: Dictionary in data.table(&"ports"):
		var port_id: int = row["id"]
		var map: CityMapDef = data.city_map(port_id)
		if map == null or Hd2dCitySideFraming.fight_cell(map).x < 0:
			continue
		var region: StringName = reader.culture_region(data.port(port_id).key)
		if not regions.has(region):
			regions[region] = port_id
	assert_gt(regions.size(), 1, "至少覆盖两个文化区")
	var host: CombatViewHost = main.combat_host
	for region: StringName in regions:
		var port: int = regions[region]
		session.ctx.state.world.current_port_id = port
		var art: ArtResolver = ArtResolver.new(OS.get_environment("NEWKOUKAI2_DATA"))
		assert_true(art.strict, "模拟发布：严格素材模式")
		var street: Node3D = Hd2dCitySideFraming.build(data, session.ctx.state, reader, art)
		assert_not_null(street, "%s（港 %d）搭得出侧景" % [region, port])
		if street != null:
			street.free()
		var missing: Array[String] = []
		for entry: Dictionary in art.strict_report():
			var missing_id: StringName = entry["id"]
			missing.append(String(missing_id))
		gut.p("%s 港 %d 侧景缺图 %s" % [region, port, missing])
		host.on_event(_duel_event())
		var view: Hd2dDuelView = host.duel as Hd2dDuelView
		assert_not_null(view, "%s 单挑视图建好" % region)
		if view == null:
			continue
		await view.drain_events()
		assert_eq(
			String(view.stage_root.name) if view.stage_root != null else "",
			"CitySideFraming",
			"%s 剧情单挑用街道侧景" % region
		)
		assert_true(
			is_instance_valid(host.duel_hud) and host.duel_hud.root.is_visible_in_tree(),
			"%s 单挑面板出现" % region
		)
		host.clear()
		await get_tree().process_frame


func _duel_event() -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = &"combat.duel_started"
	event.data = {
		"player_id": session.ctx.state.player.hero_id,
		"opponent_id": data.id_of(&"original:person:75"),
		"naval": false,
		"mode": 1,
		"player_side": 0
	}
	return event
