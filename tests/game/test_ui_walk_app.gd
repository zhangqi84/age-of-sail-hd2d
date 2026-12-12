# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# P0 界面可达性走查（主导 2026-10-26 派单）：HD 皮肤下用真实内容走标题（读档/新游戏/设置/退出）、
# 新游戏（选主角、起名、确认）、海上功能菜单（设置/存档/读档/回标题）、城市侧栏（编成/命令/设置），
# 各用键盘、鼠标走一遍。每个菜单的每个可选项都进一次，再返回；确认题答“否”，数字填 1，名字填“测试”。
# 需要真实内容：服务器 rgut 设 NEWKOUKAI2_DATA；没有时记待定。
extends UiWalkTest

## 这些菜单项会结束当前流程（开始新游戏），放到最后再选。
const LAST: Dictionary = {&"app.title": 1}


func test_title_by_keyboard() -> void:
	await _walk_title(&"keyboard")


func test_title_by_mouse() -> void:
	await _walk_title(&"mouse")


func test_new_game_by_keyboard() -> void:
	await _walk_new_game(&"keyboard")


func test_new_game_by_mouse() -> void:
	await _walk_new_game(&"mouse")


func test_sea_options_by_keyboard() -> void:
	await _walk_sea_options(&"keyboard")


func test_sea_options_by_mouse() -> void:
	await _walk_sea_options(&"mouse")


func test_city_sidebar_by_keyboard() -> void:
	await _walk_city_sidebar(&"keyboard")


func test_city_sidebar_by_mouse() -> void:
	await _walk_city_sidebar(&"mouse")


func test_sea_menu_by_keyboard() -> void:
	await _walk_sea_menu(&"keyboard")


func test_sea_menu_by_mouse() -> void:
	await _walk_sea_menu(&"mouse")


## 海上菜单（自动航行、下锚、入港、登陆、物品、设置）：每项进一次；会离开菜单的项走完再重进。
func _walk_sea_menu(device: StringName) -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	main.switch_stage(GameFlow.Phase.SEA)
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var tried: Dictionary = {}
	for attempt: int in SeaMenuFlow.ACTIONS.size() + 1:
		var task: Callable = func() -> void:
			await SeaMenuFlow.run(session.ctx, session.ctx.services.voyage)
		var ended: bool = await walker.run(task, _explorer(tried))
		assert_true(ended, "%s 海上菜单第 %d 次能退出" % [device, attempt])
		state.voyage.anchored = false
		var done: Array = tried.get(&"sea.29", [])
		if done.size() >= SeaMenuFlow.options(session.ctx).filter(_enabled).size():
			break
	report(walker, device, true, "走过：%s" % tried)
	for value: int in [0, 1, 2, 3, 5]:
		assert_true(_tried(tried, &"sea.29", value), "%s 海上菜单第 %d 项进得去" % [device, value])


static func _enabled(option: MenuOption) -> bool:
	return option.enabled


func _walk_title(device: StringName) -> void:
	if not ready_to_walk():
		return
	session.phase = GameFlow.Phase.TITLE
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var tried: Dictionary = {}
	var task: Callable = func() -> void: await TitleFlow.run(session, SaveEntryFlow.run)
	var ended: bool = await walker.run(task, _explorer(tried))
	report(walker, device, ended, "走过：%s" % tried)
	for value: int in [0, 1, 2, 3]:
		assert_true(_tried(tried, &"app.title", value), "%s 标题第 %d 项进得去" % [device, value])
	assert_gt(walker.settings_opened, 0, "%s 环境设定打开设置面板（RC-260）" % device)


func _walk_new_game(device: StringName) -> void:
	if not ready_to_walk():
		return
	# 底座已提交过开局；新游戏要从空白模板走（与标题选“新游戏”相同）。
	session.adopt(GameState.new_game(data, 0))
	session.phase = GameFlow.Phase.NEW_GAME
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	# 选第一位主角；出航确认面板（方案 A）里名、姓都填“测试”再点“出航”，后面四问由面板自动回答。
	var kinds: Array[StringName] = []
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		w.where = String(w.menu_id())
		kinds.append(w.kind())
		match w.kind():
			&"departure", &"name":
				return {"op": UiWalker.NAME, "text": NAME_TEXT}
			&"confirm":
				return {"op": UiWalker.YES}
		var values: Array[int] = w.enabled_values()
		if values.is_empty():
			return {"op": UiWalker.CANCEL}
		return {"op": UiWalker.PICK, "value": values[0]}
	var result: Array[FlowResult] = [null]
	var task: Callable = func() -> void: result[0] = await NewGameFlow.run(session)
	var ended: bool = await walker.run(task, policy)
	report(walker, device, ended)
	assert_true(result[0] != null and result[0].value != 0, "%s 新游戏走到开局" % device)
	assert_true(&"departure" in kinds, "%s 经过出航确认面板" % device)
	assert_false(&"name" in kinds, "%s 名、姓不再单独一屏" % device)
	assert_false(&"confirm" in kinds, "%s 不再弹是/否框" % device)
	var hero: Person = session.ctx.state.person(session.ctx.state.player.hero_id)
	assert_eq(hero.custom_first_name, NAME_TEXT, "%s 名字写进主角" % device)
	assert_eq(hero.custom_last_name, NAME_TEXT, "%s 姓写进主角" % device)


func _walk_sea_options(device: StringName) -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	main.switch_stage(GameFlow.Phase.SEA)
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var tried: Dictionary = {}
	var task: Callable = func() -> void: await SeaOptionsFlow.run(session)
	var ended: bool = await walker.run(task, _explorer(tried))
	report(walker, device, ended, "走过：%s" % tried)
	for value: int in [0, 1, 2, 3]:
		assert_true(_tried(tried, &"app.sea_options", value), "%s 海上功能第 %d 项进得去" % [device, value])


func _walk_city_sidebar(device: StringName) -> void:
	if not ready_to_walk():
		return
	var lisbon: int = data.id_of(&"original:port:0")
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(lisbon), lisbon)
	CityActorFlow.initialize(session.ctx, city._walk)
	session.ctx.state.world.current_port_id = lisbon
	session.phase = GameFlow.Phase.PORT
	main.switch_stage(GameFlow.Phase.PORT)
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var tried: Dictionary = {}
	for index: int in [1, 2, 3]:
		walker.where = "侧栏 %d" % index
		var task: Callable = func() -> void: await CitySideMenuFlow.run(session.ctx, index)
		var ended: bool = await walker.run(task, _explorer(tried))
		assert_true(ended, "%s 侧栏第 %d 项能退出" % [device, index])
	report(walker, device, true, "走过：%s" % tried)


## 探索策略：每个菜单的每个可选项各进一次（LAST 里的放最后），都试过就返回；
## 确认题答“否”，数字填 1，名字填“测试”。tried 记 {菜单 id: [选过的值]}。
func _explorer(tried: Dictionary) -> Callable:
	return func(w: UiWalker) -> Dictionary:
		var id: StringName = w.menu_id()
		match w.kind():
			&"confirm":
				return {"op": UiWalker.NO}
			&"number":
				return {"op": UiWalker.NUMBER, "value": 1}
			&"name":
				return {"op": UiWalker.NAME, "text": NAME_TEXT}
		var done: Array = tried.get_or_add(id, [])
		var values: Array[int] = w.enabled_values()
		if w.is_table() and values.is_empty():
			values = [0]
		var last: int = LAST.get(id, -1)
		for value: int in values:
			if value != last and value != 255 and value not in done:
				done.append(value)
				w.where = "%s/%d" % [id, value]
				return {"op": UiWalker.PICK, "value": value}
		if last in values and last not in done:
			done.append(last)
			w.where = "%s/%d" % [id, last]
			return {"op": UiWalker.PICK, "value": last}
		return {"op": UiWalker.CANCEL}


func _tried(tried: Dictionary, id: StringName, value: int) -> bool:
	var done: Array = tried.get(id, [])
	return value in done
