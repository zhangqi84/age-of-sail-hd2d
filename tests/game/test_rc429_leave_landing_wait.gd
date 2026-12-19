# 验收：无（RC-429 实机缺陷回归，RC19 RCW-0244，无对应验收编号）
# 村落登陆选“等待”后，用现代界面的出口开船离开，左下仍写“登陆待机”，航海子菜单“委任”“靠港”灰着。
# 原版唯一出口是回登陆菜单选“出航”；现代界面多出的根层“停船/出航”钮、方向键、点海面都只清锚不清登陆待机，
# 进港也不清。DEC-MODERNIZE：船离开待机或进港时一并清掉登陆待机，四个入口各一条，尽量真实点击。
# 读 RC19 若昂自然进度存档（1526-10-17，拉普拉塔北支巨嘴鸟村旁，已在登陆待机），真实内容（NEWKOUKAI2_DATA）。
extends HdReleaseTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


const SAVE: String = "res://tests/fixtures/saves/rc429_laplata_village_wait.json"
const SEA_MENUS: Array[StringName] = [&"sea.29", &"sea.46"]
const LANDING: int = 3
## 拉普拉塔北支附近的港（1956,906），离存档船位 16 格。
const PORT: int = 128
const WAIT: int = 4
const YES: int = 1
const SEA_KEYS: Array[int] = [KEY_8, KEY_9, KEY_6, KEY_3, KEY_2, KEY_1, KEY_4, KEY_7]
const STEPS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(1, 0),
	Vector2i(1, 1),
	Vector2i(0, 1),
	Vector2i(-1, 1),
	Vector2i(-1, 0),
	Vector2i(-1, -1)
]

var _mains: Array[GameMain] = []


func after_each() -> void:
	for main: GameMain in _mains:
		if is_instance_valid(main):
			await main.prepare_shutdown()
	_mains.clear()
	await super.after_each()


func test_root_sail_button_leaves_landing_wait() -> void:
	var main: GameMain = await _waiting_at_village()
	if main == null:
		return
	var hud: GameHud = main.presentation.hud
	await RealInput.press(self, hud.sea_menu.button)
	assert_true(
		await _until(func() -> bool: return hud.anchor_button.is_visible_in_tree()), "指令列展开"
	)
	assert_eq(hud.anchor_button.text, "出航", "待机时根层钮写出航")
	await RealInput.press(self, hud.anchor_button)
	await _assert_left(main, "根层“出航”")


func test_direction_key_leaves_landing_wait() -> void:
	var main: GameMain = await _waiting_at_village()
	if main == null:
		return
	var direction: int = _open_direction(main)
	assert_gte(direction, 0, "船旁有能开的方向")
	for step: int in 3:
		await _press(SEA_KEYS[direction])
		await _until(func() -> bool: return _moved(main))
	await _assert_left(main, "方向键")


func test_sea_click_leaves_landing_wait() -> void:
	var main: GameMain = await _waiting_at_village()
	if main == null:
		return
	var direction: int = _open_direction(main)
	assert_gte(direction, 0, "船旁有能开的方向")
	var view: SeaViewBase = main.interaction.sea_view
	var here: Vector2i = main.session.ctx.services.voyage.get_player_position()
	var origin: Vector2i = view.get("origin")
	var box: Rect2i = Rect2i(origin, Vector2i(Hd2dSeaView.PICK_SPAN, Hd2dSeaView.PICK_SPAN))
	var target: Vector2i = here
	for distance: int in range(1, 7):
		var cell: Vector2i = here + STEPS[direction] * distance
		if not box.has_point(cell) or not main.session.ctx.services.voyage.is_passable(cell):
			break
		target = cell
	assert_ne(target, here, "选框里有能点的海面")
	var point: Vector2 = view.call("cell_screen_position", target)
	await RealInput.click(get_tree(), get_viewport(), point)
	await _assert_left(main, "点海面")


## 线 6 实机：待机中点港口旁的“靠港”红锚进港，登陆待机也要清掉（以前进港、再出航仍写“登陆待机”）。
## 船挪到 128 号港旁，待机仍指向远处的 54 号村落（同实机“离开登陆点后”）。
func test_port_call_leaves_landing_wait() -> void:
	var main: GameMain = await _waiting_at_village(PORT)
	if main == null:
		return
	var dock: Button = main.sea_quick.dock
	if await _until(func() -> bool: return dock.is_visible_in_tree(), 300):
		await RealInput.press(self, dock)
	else:
		# 港名牌没显示时“靠港”钮不出（名牌随镜头淡入），走它按下后的同一出口（SeaQuickLink._dock_pressed）。
		gut.p("RC-429 靠港钮未显示，改发同一出口 port_call")
		var sea: Hd2dSeaView = main.presentation.view as Hd2dSeaView
		sea.controls.queue_command(&"port_call", 0)
	assert_true(
		await _until(
			func() -> bool: return main.session.ctx.state.world.current_port_id == PORT, 900
		),
		"进港"
	)
	# 港号先写上、进港流程（靠港确认、舞台切换）走完才回到航行循环收尾；靠港确认卡真实点“是”。
	for attempt: int in 3:
		if await _until(func() -> bool: return _menu_is(main, &"confirm.card"), 300):
			await RealInput.press(self, main.ui.confirm_card._yes)
		if main.session.phase == GameFlow.Phase.PORT:
			break
	await _until(func() -> bool: return main.session.phase == GameFlow.Phase.PORT, 900)
	await _until(func() -> bool: return main.session.ctx.state.voyage.landing_kind == 0, 300)
	gut.p("RC-429 进港后阶段 %s，界面菜单 %s" % [main.session.phase, main.ui.menu_id])
	var voyage: VoyageControl = main.session.ctx.state.voyage
	assert_eq(voyage.landing_kind, 0, "进港清掉登陆待机")
	assert_eq(voyage.current_landing_site_id, -1, "进港清掉登陆地点")
	assert_eq(voyage.current_landing_water, -1, "进港清掉登陆水域")
	assert_eq(main.session.ctx.services.voyage.landing_site, -1)


## 读档到海上 → 真实点击“航海”→“登陆”→村落菜单“等待”，回到海上的登陆待机。
## near_port ≥ 0 时先把船挪到这个港旁边的海面（待机仍指向原来的村落）。
func _waiting_at_village(near_port: int = -1) -> GameMain:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return null
	var data: GameData = GameData.load_from(directory)
	var platform: MemoryPlatform = MemoryPlatform.new()
	var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	var saved: Dictionary = document["state"]
	var state: GameState = GameState.from_dict(saved)
	assert_ne(state.voyage.landing_kind, 0, "存档停在登陆待机")
	if near_port >= 0 and not _place_near_port(state, data, near_port):
		fail_test("找不到 %d 号港旁能停船的海面" % near_port)
		return null
	var store: SaveStore = SaveStore.new(platform.backend, data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 1, &"manual", &"sea")), OK)
	var main: GameMain = GameMain.new()
	_mains.append(main)
	main.views = ViewSet.new()
	main.content_directory = directory
	main.injected_data = data
	main.platform = platform
	add_child_autofree(main)
	assert_true(await _until(func() -> bool: return _menu_is(main, &"app.title"), 300), "启动到标题")
	var index: int = _slot_index(main, "slot_01")
	assert_gte(index, 0, "读档列表里有存档")
	await _choose(main, &"app.title", 0)
	await _choose(main, &"app.load", index)
	await _choose(main, &"", YES)
	await _at_sea(main)
	var hud: GameHud = main.presentation.hud
	await RealInput.press(self, hud.sea_menu.button)
	var sail_index: int = GameHud.ACTIONS.find(&"menu")
	assert_true(
		await _until(func() -> bool: return hud.command_buttons[sail_index].is_visible_in_tree())
	)
	await RealInput.press(self, hud.command_buttons[sail_index])
	assert_true(
		await _until(func() -> bool: return main.ui.active and main.ui.menu_id in SEA_MENUS),
		"航海子菜单"
	)
	await _choose(main, main.ui.menu_id, LANDING)
	assert_true(await _until(func() -> bool: return _menu_is(main, &"world.village")), "村落菜单")
	await _choose(main, &"world.village", WAIT)
	await _at_sea(main)
	var voyage: VoyageControl = main.session.ctx.state.voyage
	assert_eq(voyage.landing_kind, 3, "选“等待”后在村落登陆待机")
	assert_true(voyage.anchored)
	return main


## 开离之后：状态条不写“登陆待机”，航海子菜单“委任”“靠港”可用，登陆待机的地点与水域都清掉。
func _assert_left(main: GameMain, way: String) -> void:
	var ctx: FlowContext = main.session.ctx
	# 让视图照常无输入走步（_at_sea 为等输入关掉了），船才会自己开出去。
	main.presentation.view.set("idle_steps", true)
	assert_true(await _until(func() -> bool: return _moved(main), 900), "%s：船开走了" % way)
	await _at_sea(main)
	var voyage: VoyageControl = ctx.state.voyage
	assert_eq(voyage.landing_kind, 0, "%s：清掉登陆待机" % way)
	assert_eq(voyage.current_landing_site_id, -1, "%s：清掉登陆地点" % way)
	assert_eq(voyage.current_landing_water, -1, "%s：清掉登陆水域" % way)
	assert_eq(ctx.services.voyage.landing_site, -1, "%s：航行服务的地点" % way)
	assert_eq(ctx.services.voyage.landing_water, -1, "%s：航行服务的水域" % way)
	var hud: GameHud = main.presentation.hud
	for tag: Array in hud.fleet_bar._tag_texts.filter(
		func(row: Variant) -> bool: return row is Array
	):
		var text: String = str(tag[0])
		assert_false(text.contains("登陆待机"), "%s：状态条不写登陆待机" % way)
	var options: Array[MenuOption] = SeaMenuFlow.options(ctx)
	assert_true(options[0].enabled, "%s：委任可用" % way)
	assert_true(options[2].enabled, "%s：靠港可用" % way)
	await RealInput.press(self, hud.sea_menu.button)
	var sail_index: int = GameHud.ACTIONS.find(&"menu")
	if await _until(func() -> bool: return hud.command_buttons[sail_index].is_visible_in_tree()):
		await RealInput.press(self, hud.command_buttons[sail_index])
		if await _until(func() -> bool: return main.ui.active and main.ui.menu_id in SEA_MENUS):
			var shown: Dictionary = {}
			for button: Button in main.ui._buttons:
				if button.has_meta(&"option"):
					var option: MenuOption = button.get_meta(&"option")
					shown[option.value] = button.disabled
			var auto_off: bool = shown.get(0, true)
			var port_off: bool = shown.get(2, true)
			assert_false(auto_off, "%s：子菜单“委任”按钮可点" % way)
			assert_false(port_off, "%s：子菜单“靠港”按钮可点" % way)
			# 线 6 实机：开离后“登陆”不能直接重开远处那个村落的面板（应回到选邻格）。
			await _choose(main, main.ui.menu_id, LANDING)
			for frame: int in 60:
				await get_tree().process_frame
			assert_false(_menu_is(main, &"world.village"), "%s：“登陆”不再重开远处村落" % way)
			if main.ui.active:
				main.ui.submit(Choice.cancel())


## 把舰队挪到港旁一格能停船、能出“靠港”钮的海面（ArrivalRules.PORT_NEIGHBORS 认得到这个港）。
func _place_near_port(state: GameState, data: GameData, port_id: int) -> bool:
	var port: PortDef = data.port(port_id)
	var ports: Array[PortDef] = []
	for identifier: int in data.ids(&"ports"):
		ports.append(data.port(identifier))
	var known: Array[int] = []
	for location: PortLocation in state.port_locations:
		if location.id == port_id:
			location.known = true
		if location.known:
			known.append(location.id)
	var map: WorldMapDef = data.world_map()
	for radius: int in range(1, 5):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var cell: Vector2i = Vector2i(port.world_x + dx, port.world_y + dy)
				if not MoveRules.passable(map, cell):
					continue
				for offset: Vector2i in ArrivalRules.PORT_NEIGHBORS:
					if ArrivalRules.port_at(cell + offset, map, ports, known) == port_id:
						var fleet: Fleet = state.player_fleet()
						fleet.world_x = cell.x
						fleet.world_y = cell.y
						return true
	return false


func _moved(main: GameMain) -> bool:
	var here: Vector2i = main.session.ctx.services.voyage.get_player_position()
	return here != Vector2i(1940, 894)


func _open_direction(main: GameMain) -> int:
	var voyage: VoyageService = main.session.ctx.services.voyage
	var here: Vector2i = voyage.get_player_position()
	# 背着村落（东边）开，先试西侧；八个方向里取头一个连着两格都能走的。
	for direction: int in [6, 5, 7, 4, 0, 3, 1, 2]:
		var clear: bool = true
		for distance: int in range(1, 3):
			if not voyage.is_passable(here + STEPS[direction] * distance):
				clear = false
		if clear:
			return direction
	return -1


func _press(keycode: int) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = down
		get_viewport().push_input(event, true)
		for frame: int in 3:
			await get_tree().process_frame


func _menu_is(main: GameMain, menu_id: StringName) -> bool:
	return main.session != null and main.ui.active and main.ui.menu_id == menu_id


## 等界面弹出指定菜单（空串表示任意，例如是/否框），真实点击对应选项。
func _choose(main: GameMain, menu_id: StringName, value: int) -> void:
	var ready: bool = await _until(
		func() -> bool: return main.ui.active and (menu_id == &"" or main.ui.menu_id == menu_id),
		600
	)
	assert_true(ready, "等到 %s" % menu_id)
	for button: Button in main.ui._buttons:
		if button.has_meta(&"option") and button.is_visible_in_tree():
			var option: MenuOption = button.get_meta(&"option")
			if option.value == value:
				await RealInput.press(self, button)
				return
	# 是/否框等没有选项按钮的界面：照原样交答案（只用于读档确认）。
	main.ui.submit(Choice.answer(value))


func _slot_index(main: GameMain, slot: String) -> int:
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(main.session, true)
	for index: int in menu.slots.size():
		if menu.slots[index].slot == slot:
			return index
	return -1


## 等到海上、视图在等逐步输入；关掉无输入步，让视图停下等输入（同 RC-302 用例）。
func _at_sea(main: GameMain) -> void:
	await _until(
		func() -> bool:
			return (
				main.session.phase == GameFlow.Phase.SEA
				and main.interaction.is_waiting_step_input()
				and not main.ui.active
			),
		900
	)
	assert_eq(main.session.phase, GameFlow.Phase.SEA, "在海上")
	main.presentation.view.set("idle_steps", false)
	var controls: TravelInput = main.presentation.view.get("controls")
	var waited: float = 0.0
	while controls != null and not controls.waiting and waited < 5.0:
		await get_tree().process_frame
		waited += get_process_delta_time()


func _until(ready: Callable, frames: int = 240) -> bool:
	for frame: int in frames:
		if ready.call():
			return true
		await get_tree().process_frame
	return ready.call()
