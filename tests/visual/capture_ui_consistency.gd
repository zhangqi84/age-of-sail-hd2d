# 验收：无（界面风格一致性检查用的整屏截图，不由 GUT 自动执行；带窗口运行，结论由主导与用户判断）。
# 主导 2026-10-26 派单（用户原话“检查一下游戏里面所有菜单的设计风格是不是一致”）：沿 UiWalker 的走法，
# HD 皮肤、1920×1080，在每个新出现的菜单、面板、对话、战斗指令处各拍一张整屏：标题、设置/按键/帮助、
# 回想画廊、新游戏（介绍卡、选主角、命名）、存读档、城市侧栏、12 种设施的根菜单与各命令面板、海上菜单与
# 功能菜单、航海日志、海战与单挑指令、结局。文件名按“序号_位置_菜单”命名，另写 index.txt。
# 用法：godot --path . -s res://tests/visual/capture_ui_consistency.gd -- <输出目录> <数据目录>
extends SceneTree

const NAME_TEXT: String = "测试"
## 同一菜单每种类型只拍一张；文字框按所在位置各拍一张。
const LIMIT_PER_PLACE: int = 1
## 设施走查每个命令的步数上限，防流程里的循环（如议价）把截图拖住。
const STEP_LIMIT: int = 24
## 探索式走查（城市侧栏、海上菜单等）每段的总步数上限。
const EXPLORE_LIMIT: int = 120
## 进城后等 3D 城市加载完再拍（10-28：前几张只拍到纯蓝底）。
const CITY_SETTLE_FRAMES: int = 240

var output: String = ""
var main: GameMain
var session: GameSession
var data: GameData
var index: Array[String] = []
var _taken: Dictionary = {}
var _place: String = ""
var _walkers: Array[UiWalker] = []


func _initialize() -> void:
	create_timer(1800.0, true, false, true).timeout.connect(func() -> void: ToolQuit.quit(self, 3))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("ui-shots")
	DirAccess.make_dir_recursive_absolute(output)
	run.call_deferred()


func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	main.content_directory = args[1] if args.size() > 1 else main.content_directory
	data = GameData.load_from(main.content_directory)
	main.injected_data = data
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(_message: String) -> void: pass
	)
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	# 无头时窗口尺寸设不上，直接定根视口，鼠标坐标与版面才一致（同走查底座）。
	root.size = Vector2i(1920, 1080)
	for frame: int in 4:
		await process_frame
	await _new_session()
	for part: String in ["title", "preferences", "gallery", "new_game"]:
		if _wants(part):
			await call("_" + part)
			_report()
	await _new_session()
	for part: String in ["city", "facilities", "sea", "combat", "ending"]:
		if _wants(part):
			await call("_" + part)
			_report()
	var file: FileAccess = FileAccess.open(output.path_join("index.txt"), FileAccess.WRITE)
	file.store_string("\n".join(index) + "\n")
	file.close()
	print("UI_SHOTS ", index.size())
	ToolQuit.quit(self, 0)


## 可选参数 --only=title,facilities…只跑列出的段；--facility=market 只走列出的设施（按钮分档对比用）。
func _option(name: String) -> PackedStringArray:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % name):
			return argument.trim_prefix("--%s=" % name).split(",", false)
	return PackedStringArray()


func _wants(part: String) -> bool:
	var only: PackedStringArray = _option("only")
	return only.is_empty() or part in only


## 与走查底座相同：用 main 的真实交互自建会话，按新游戏流程提交开局，事件接到 main。
func _new_session() -> void:
	var events: EventBus = EventBus.new()
	events.emitted.connect(main._event)
	session = GameSession.new(data, main.interaction, events)
	session.adopt(GameState.new_game(data, 0))
	var hero: Dictionary = data.selectable_heroes()[0]
	var hero_id: int = hero["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	session.supports_quit = true
	session.music_can_toggle = func() -> bool: return true
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, EventBus.new())
	session.ending_presenter = main._present_ending
	main.session = session
	main.presentation.attach_session(session)
	main.combat_host.configure(
		session, main.interaction, main.ui, ArtResolver.new(main.content_directory)
	)
	main.combat_host.speed = 0.0
	session.ctx.state.player.money = 50000
	# 主导 10-26：夹具给一艘现役船（若昂开局船还在造船厂），交易、补给、雇人等命令才拍得到可用态。
	var state: GameState = session.ctx.state
	if not state.player_fleet().ships.any(func(ship: FleetShip) -> bool: return ship.activity == 1):
		var uid: int = ShipRules.acquire(state, data, 10)
		for ship: FleetShip in state.player_fleet().ships:
			if ship.ship_uid == uid:
				ship.crew = 20
	await process_frame


func _walker() -> UiWalker:
	var walker: UiWalker = UiWalker.new(main, self, &"mouse")
	walker.on_wait = _shoot_step
	_walkers.append(walker)
	return walker


## 每段走完打印走查记录尾部与问题，便于无头排查卡在哪里。
func _report() -> void:
	for walker: UiWalker in _walkers:
		print("WALK ", _place, " issues=", walker.issues, " trail=", walker.trail.slice(-4))
	_walkers.clear()


## 走查器每停一步：按“位置 + 菜单 + 类型”去重后拍一张。
func _shoot_step(w: UiWalker) -> void:
	var what: String = "text" if main.text_box.active else "%s_%s" % [w.menu_id(), w.kind()]
	var key: String = "%s|%s" % [_place, what]
	if main.text_box.active:
		key = "%s|text|%s" % [_place, w.where]
	if _taken.get(key, 0) >= LIMIT_PER_PLACE:
		return
	_taken[key] = _taken.get(key, 0) + 1
	await shot("%s_%s" % [_place, what])


func shot(label: String) -> void:
	print("STEP ", _place, " ", label)
	for frame: int in 8:
		await process_frame
	if main.text_box.active:
		main.text_box.tick(30.0)
	for frame: int in 12:
		await process_frame
	var name: String = "%03d_%s" % [index.size(), _safe(label)]
	index.append(name)
	print("SHOT ", name)
	# 无头运行时渲染器取不到画面，只走流程、记清单。
	if DisplayServer.get_name() == "headless":
		return
	# 窗口被遮挡或在后台时 macOS 不刷新画面，取到的是旧帧；取图前强制画一帧。
	RenderingServer.force_draw(false)
	var image: Image = root.get_texture().get_image()
	if image == null or image.save_png(output.path_join(name + ".png")) != OK:
		push_warning("截图失败：" + name)


static func _safe(label: String) -> String:
	var result: String = label.replace("&", "").replace('"', "")
	for bad: String in ["/", ":", " ", "|", "<", ">", "?", "*"]:
		result = result.replace(bad, "_")
	return result.left(80)


## 探索：每个菜单的每个可选项各进一次（ends 里的放最后），确认答“否”，数字 1，名字“测试”。
## 同设施走查：同一数量框只答一次（再弹出就取消），总步数到 EXPLORE_LIMIT 后一律取消，
## 免得流程反复弹同一个数量框时原地打转（10-28 城市侧栏水手编组卡住）。
func _explorer(tried: Dictionary, last: Dictionary = {}) -> Callable:
	var counts: Dictionary = {}
	return func(w: UiWalker) -> Dictionary:
		var id: StringName = w.menu_id()
		counts["steps"] = counts.get("steps", 0) + 1
		var over: bool = counts["steps"] > EXPLORE_LIMIT
		if w.kind() == &"confirm":
			# 退出确认（如积载分配“可以吗？”）答“否”会回到上一菜单再问；同一处第二次起答“是”离开，
			# 超过步数上限后也答“是”，取消等于答“否”出不去（10-28 走查在这里打转）。
			var asked: String = "confirm:%s" % w.where
			counts[asked] = counts.get(asked, 0) + 1
			return {"op": UiWalker.YES if over or counts[asked] > 1 else UiWalker.NO}
		if over:
			return {"op": UiWalker.CANCEL}
		match w.kind():
			&"number":
				var key: String = "number:%s" % w.where
				counts[key] = counts.get(key, 0) + 1
				if counts[key] > 1:
					return {"op": UiWalker.CANCEL}
				return {"op": UiWalker.NUMBER, "value": 1}
			&"name":
				return {"op": UiWalker.NAME, "text": NAME_TEXT}
		var done: Array = tried.get_or_add(id, [])
		var values: Array[int] = w.enabled_values()
		if w.is_table() and values.is_empty():
			values = [0]
		var final: int = last.get(id, -1)
		for value: int in values:
			if value != final and value != 255 and value not in done:
				done.append(value)
				w.where = "%s/%d" % [id, value]
				return {"op": UiWalker.PICK, "value": value}
		if final in values and final not in done:
			done.append(final)
			return {"op": UiWalker.PICK, "value": final}
		return {"op": UiWalker.CANCEL}


func _title() -> void:
	_place = "title"
	session.phase = GameFlow.Phase.TITLE
	main.switch_stage(GameFlow.Phase.TITLE)
	var walker: UiWalker = _walker()
	var task: Callable = func() -> void: await TitleFlow.run(session, SaveEntryFlow.run)
	await walker.run(task, _explorer({}, {&"app.title": 1}))


func _preferences() -> void:
	_place = "prefs"
	var coordinator: GameUiCoordinator = main.presentation
	var walker: UiWalker = _walker()
	var task: Callable = func() -> void: await TitleFlow.run(session, SaveEntryFlow.run)
	var steps: Array[int] = [0]
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		steps[0] += 1
		if steps[0] > 1:
			return {"op": UiWalker.PICK, "value": 1}
		return {"op": UiWalker.CALL, "call": _preferences_tour.bind(w, coordinator)}
	await walker.run(task, policy)


## 设置页、按键设置、帮助两页各拍一张后逐层退回。写成具名方法：字典里的多行 lambda 会让
## gdformat 误解析，把文件头注释整段复制进函数体。
func _preferences_tour(w: UiWalker, coordinator: GameUiCoordinator) -> void:
	await w.click(coordinator.preference_button)
	await shot("prefs_panel")
	var panel: PreferencesPanel = coordinator.preferences_panel
	var bindings: Button = panel.find_child("InputBindings", true, false) as Button
	await w.press(bindings)
	await shot("prefs_bindings")
	await w.key(&"app_cancel")
	await w.press(panel.find_child("Help", true, false) as Button)
	await shot("prefs_help")
	await w.key(&"app_page_down")
	await shot("prefs_help_page2")
	await w.key(&"app_cancel")
	await w.key(&"app_cancel")


func _gallery() -> void:
	_place = "gallery"
	var coordinator: GameUiCoordinator = main.presentation
	var walker: UiWalker = _walker()
	var task: Callable = func() -> void: await TitleFlow.run(session, SaveEntryFlow.run)
	var steps: Array[int] = [0]
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		steps[0] += 1
		if steps[0] > 1:
			return {"op": UiWalker.PICK, "value": 1}
		return {"op": UiWalker.CALL, "call": _gallery_tour.bind(w, coordinator)}
	await walker.run(task, policy)


func _gallery_tour(w: UiWalker, coordinator: GameUiCoordinator) -> void:
	coordinator._open_gallery()
	await shot("gallery")
	await w.key(&"app_cancel")
	if coordinator.gallery_busy() or coordinator.gallery.visible:
		coordinator.gallery.close()


func _new_game() -> void:
	_place = "newgame"
	session.adopt(GameState.new_game(data, 0))
	session.phase = GameFlow.Phase.NEW_GAME
	main.switch_stage(GameFlow.Phase.NEW_GAME)
	var walker: UiWalker = _walker()
	var confirms: Array[int] = [0]
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		match w.kind():
			&"confirm":
				confirms[0] += 1
				return {"op": UiWalker.YES}
			&"departure", &"name":
				return {"op": UiWalker.NAME, "text": NAME_TEXT}
		var values: Array[int] = w.enabled_values()
		return (
			{"op": UiWalker.PICK, "value": values[0]}
			if not values.is_empty()
			else {"op": UiWalker.CANCEL}
		)
	var task: Callable = func() -> void: await NewGameFlow.run(session)
	await walker.run(task, policy)


func _enter_lisbon() -> int:
	var lisbon: int = data.id_of(&"original:port:0")
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(lisbon), lisbon)
	CityActorFlow.initialize(session.ctx, city._walk)
	session.ctx.state.world.current_port_id = lisbon
	session.phase = GameFlow.Phase.PORT
	main.switch_stage(GameFlow.Phase.PORT)
	return lisbon


func _city() -> void:
	_enter_lisbon()
	for frame: int in CITY_SETTLE_FRAMES:
		await process_frame
	_place = "city"
	await shot("city_idle")
	# L1 乙：右下入口唤出命令列；子菜单拍摄时对应命令保持高亮。
	var hud: GameHud = main.presentation.hud
	if hud != null:
		hud.set_menu_open(true)
		await shot("city_menu_open")
	for row: int in [1, 2, 3]:
		_place = "city_sidebar%d" % row
		if hud != null:
			hud.set_menu_open(true)
			hud.active_command = row
			hud.set_phase(GameFlow.Phase.PORT)
		var walker: UiWalker = _walker()
		var task: Callable = func() -> void: await CitySideMenuFlow.run(session.ctx, row)
		await walker.run(task, _explorer({}))


func _facilities() -> void:
	var lisbon: int = _enter_lisbon()
	var picked: PackedStringArray = _option("facility")
	for facility: StringName in FacilityMenuFlow.COMMANDS:
		if not picked.is_empty() and String(facility) not in picked:
			continue
		var commands: Array = FacilityMenuFlow.COMMANDS[facility]
		var port: int = lisbon
		if facility == &"supply_port":
			for location: PortLocation in session.ctx.state.port_locations:
				if NationDomain.ordinal(data, location.id) >= NationDomain.REGULAR_PORTS:
					port = location.id
					break
		var state: Dictionary = {"next": 0, "picked": false, "depth": 0}
		for attempt: int in commands.size() + 2:
			if state["next"] >= commands.size():
				break
			session.ctx.state.world.current_port_id = port
			_place = "fac_%s" % facility
			var walker: UiWalker = _walker()
			var task: Callable = func() -> void:
				await FacilityMenuFlow.run(session.ctx, facility, port)
			var policy: Callable = func(w: UiWalker) -> Dictionary:
				return _facility_step(w, facility, commands, state)
			await walker.run(task, policy)
			if state["picked"]:
				state["next"] += 1
				state["picked"] = false


func _facility_step(
	w: UiWalker, facility: StringName, commands: Array, state: Dictionary
) -> Dictionary:
	if w.menu_id() == StringName("facility." + facility):
		return _facility_root(w, facility, commands, state)
	var action: Dictionary = {"op": UiWalker.CANCEL}
	# 每个命令只答一次数量、最多走 STEP_LIMIT 步：交易所买入答“否”会进议价，出价 1 永远低于门槛，
	# 卖方反复还价、走查器反复出价 1，画面在同一商品上来回刷新像卡死。第二次数量输入改为取消。
	var steps: int = state.get("steps", 0)
	state["steps"] = steps + 1
	if steps >= STEP_LIMIT:
		return action
	match w.kind():
		&"confirm":
			action = {"op": UiWalker.NO}
		&"number":
			var numbers: int = state.get("numbers", 0)
			state["numbers"] = numbers + 1
			if numbers == 0:
				action = {"op": UiWalker.NUMBER, "value": 1}
		&"name":
			action = {"op": UiWalker.NAME, "text": NAME_TEXT}
		_:
			var depth: int = state["depth"]
			var values: Array[int] = w.enabled_values()
			if depth < 1 and (w.is_table() or not values.is_empty()):
				state["depth"] = depth + 1
				action = {"op": UiWalker.PICK, "value": 0 if w.is_table() else values[0]}
	return action


func _facility_root(
	w: UiWalker, facility: StringName, commands: Array, state: Dictionary
) -> Dictionary:
	var next: int = state["next"]
	if state["picked"]:
		state["picked"] = false
		next += 1
	while next < commands.size() and next not in w.enabled_values():
		next += 1
	state["next"] = next
	if next >= commands.size():
		return {"op": UiWalker.CANCEL}
	state["picked"] = true
	state["depth"] = 0
	state["steps"] = 0
	state["numbers"] = 0
	_place = "fac_%s_%s" % [facility, commands[next]]
	return {"op": UiWalker.PICK, "value": next}


func _to_sea() -> void:
	session.ctx.state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	main.switch_stage(GameFlow.Phase.SEA)
	for frame: int in 30:
		await process_frame


func _sea() -> void:
	await _to_sea()
	_place = "sea"
	await shot("sea_idle")
	for flow: String in ["options", "menu", "info"]:
		_place = "sea_%s" % flow
		var walker: UiWalker = _walker()
		var task: Callable
		match flow:
			"options":
				task = func() -> void: await SeaOptionsFlow.run(session)
			"menu":
				task = func() -> void:
					await SeaMenuFlow.run(session.ctx, session.ctx.services.voyage)
			_:
				task = func() -> void: await InfoMenuFlow.run(session.ctx)
		await walker.run(task, _explorer({}, {&"sea.29": 0}))


func _combat() -> void:
	await _to_sea()
	var state: GameState = session.ctx.state
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	ShipRules.inventory(state, uid).captain_id = state.player.hero_id
	fleet.descriptor(uid).crew = state.ship(uid).crew_capacity
	var target: Fleet = null
	for candidate: Fleet in state.fleets:
		if candidate != state.player_fleet() and not candidate.ships.is_empty():
			target = candidate
			break
	if target != null:
		state.player_fleet().world_x = target.world_x
		state.player_fleet().world_y = target.world_y
		var setup: BattleSetup = BattleSetup.new()
		setup.attacker_fleet_uid = state.player_fleet().uid
		setup.defender_fleet_uid = target.uid
		_place = "battle"
		var walker: UiWalker = _walker()
		var inputs: Array[int] = [0]
		var policy: Callable = func(w: UiWalker) -> Dictionary:
			inputs[0] += 1
			if inputs[0] > 12:
				w.stopped = true
				return {"op": UiWalker.CANCEL}
			if w.kind() == &"combat":
				var values: Array[int] = w.combat_values()
				var pick: int = (
					values[IntOps.div_trunc(inputs[0], 2) % values.size()]
					if not values.is_empty()
					else 0
				)
				return (
					{"op": UiWalker.PICK, "value": pick}
					if inputs[0] % 2 == 1
					else {"op": UiWalker.CANCEL}
				)
			return {"op": UiWalker.NO} if w.kind() == &"confirm" else {"op": UiWalker.CANCEL}
		var task: Callable = func() -> void:
			await (session.ctx.services.combat as CombatService).run_battle(session.ctx, setup)
		await walker.run(task, policy, 6000)
		main.combat_host.clear()
	var opponent: int = -1
	for person: Person in state.persons:
		if person.id != state.player.hero_id and not state.party.person_ids.has(person.id):
			opponent = person.id
			break
	var duel: DuelSetup = DuelSetup.new()
	duel.mode = 1
	duel.naval = false
	duel.opponent_id = opponent
	_place = "duel"
	var duel_walker: UiWalker = _walker()
	var turns: Array[int] = [0]
	var duel_policy: Callable = func(w: UiWalker) -> Dictionary:
		turns[0] += 1
		var values: Array[int] = w.combat_values()
		if w.kind() == &"combat" and not values.is_empty():
			return {"op": UiWalker.PICK, "value": values[turns[0] % values.size()]}
		return {"op": UiWalker.YES} if w.kind() == &"confirm" else {"op": UiWalker.CANCEL}
	var duel_task: Callable = func() -> void:
		await (session.ctx.services.combat as CombatService).run_duel(session.ctx, duel)
	await duel_walker.run(duel_task, duel_policy, 6000)
	main.combat_host.clear()


## 退休结局（0x10）：生涯画面没有菜单可等，按时间拍几张，再一路确认到结束。
func _ending() -> void:
	_place = "ending"
	session.phase = GameFlow.Phase.ENDING
	var trigger: FlowResult = FlowResult.make(FlowResult.Kind.GAME_OVER, 0x10)
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await EndingFlow.run(session, trigger)
		done[0] = true
	task.call()
	var walker: UiWalker = UiWalker.new(main, self, &"mouse")
	var shots: int = 0
	for step: int in 3000:
		if done[0]:
			break
		await process_frame
		if main.text_box.active:
			await shot("ending_text_%d" % shots)
			shots += 1
			await walker.key(&"app_confirm")
		elif main.ui.active:
			await shot("ending_%s_%s" % [main.ui.menu_id, main.ui._kind])
			shots += 1
			await walker.key(&"app_cancel")
		elif step % 300 == 150 and shots < 12:
			await shot("ending_screen_%d" % shots)
			shots += 1
			await walker.key(&"app_confirm")
