# 验收：无（初版可玩冲刺 playtest-r1 夹具，非 GUT）。
# 装配真实 GameMain（发布特性、HD 皮肤、HD-2D 视图），只经输入层（键盘或鼠标事件）从标题新开一局：
# 选主角→命名→首港各设施逛一遍→交易所买卖一次→港务所补给出港→航行到邻港靠港→海上存档→读档
# →再航行等一次海战（打或撤）。观察界面状态决定按什么键，不直调规则流程；寻路只读城市与世界地图。
# 每一步写里程碑，卡住（长时间无进展）、未预期菜单、占位文案、引擎/诊断错误记为问题，最后输出 JSON。
# 一局走查是一台连续的状态机，按剧情门槛逐条加分支；寻路、点击遮挡等纯函数已拆到 playtest_paths.gd。
# gdlint: disable=max-file-lines
# 用法：godot --headless --path . -s res://tests/support/playtest_driver.gd -- --data <data目录>
#   [--hero 0] [--out user://playtest.json] [--minutes 20] [--input keyboard|mouse]
# --input mouse：全程只用鼠标（左键点按钮、格子、海面，右键取消/开菜单），点不动的地方记为卡点。
extends SceneTree

const Paths := preload("res://tests/support/playtest_paths.gd")
const PLACEHOLDERS: Array[String] = ["此提示尚未完成原文绑定", "航行中发生了新的情况"]
## 无进展多久记一次卡住（毫秒）；连续卡住这么多次就结束本局。
const NIGHT_TICK: int = 66
const SUPPLY_CELLS: Array[int] = [0, 1]
const NIGHT_FILLERS: Array[int] = [10, 8]
## 里斯本公爵府的门（建筑 7）。
const DUKE_MANSION: int = 7
const SHIPYARD: int = 2
const STUCK_MS: int = 20000
const STUCK_LIMIT: int = 3
## 城市方向 0 上 1 右 2 下 3 左；海上 8 向 0 上起顺时针。
const CITY_KEYS: Array[int] = [KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_LEFT]
const SEA_KEYS: Array[int] = [KEY_8, KEY_9, KEY_6, KEY_3, KEY_2, KEY_1, KEY_4, KEY_7]
const MARKET: int = 0
const HARBOR: int = 3

var _main: GameMain
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _hero: int = 0
var _out: String = "user://playtest.json"
var _minutes: int = 20
var _started: int = 0
## 当前目标：newgame → visit → harbor → sail → depart → saveload → battle → done
var _goal: StringName = &"newgame"
var _milestones: Array[Dictionary] = []
var _issues: Array[Dictionary] = []
var _texts: Dictionary = {}
var _menus: Dictionary = {}
var _events: Array[String] = []
var _bound: GameSession
## 首港要逛的门（building_id），逛过的划掉。
var _doors: Array[int] = []
## 剧情约定夜里去的设施（若昂：酒馆转告“晚上 10 点到 12 点之间去公爵府”）；-1 表示没有。
var _night_door: int = -1
var _night_filler: int = 0
var _night_done: bool = false
var _supply_picks: int = 0
var _depart_tries: int = 0
var _need_ship: bool = false
var _slid: int = 0
var _pub_sent: bool = false
var _bounces: int = 0
var _click_best: int = -1
var _idle_clicks: int = 0
var _short_hops: bool = false
var _refusals: int = 0
var _door_target: int = -1
var _in_building: int = -1
var _bought: bool = false
var _sold: bool = false
var _supplied: bool = false
var _home_port: int = -1
var _target_port: int = -1
var _arrived_port: int = -1
var _saved: bool = false
var _loaded: bool = false
var _battles: int = 0
var _sea_days: int = 0
var _path: Array[Vector2i] = []
var _last_print: int = 0
var _fingerprint: String = ""
var _progress_at: int = 0
var _stuck: int = 0
var _menu_presses: int = 0
var _menu_seen: String = ""
var _held: InputEvent
var _mouse: bool = false
var _cooldown: int = 0
var _last_cell: Vector2i = Vector2i(-999, -999)
var _last_press_at: int = 0
var _expected_cell: Vector2i = Vector2i(-999, -999)
var _blocked: Dictionary = {}
var _nav_key: int = KEY_DOWN
var _picked: Dictionary = {}
var _last_text: String = ""
var _passes: int = 0
var _depart_blocked: bool = false
var _slept: bool = false
var _recruited: bool = false
var _need_crew: bool = false
var _last_clicked: String = ""
## --until city：进入首港城市即截图结束（导出包带窗口冒烟“进新游戏”用）。
var _until: String = ""
var _shot: String = ""
var _clicked_cell: Vector2i = Vector2i(-999, -999)
var _same_clicks: int = 0
## 鼠标路线里点不动、只好用一次键盘补上的次数。
var _fallbacks: int = 0
var _last_focus: Control


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in range(0, args.size() - 1, 2):
		match args[index]:
			"--data":
				_data = args[index + 1]
			"--hero":
				_hero = int(args[index + 1])
			"--out":
				_out = args[index + 1]
			"--minutes":
				_minutes = int(args[index + 1])
			"--input":
				_mouse = args[index + 1] == "mouse"
			"--until":
				_until = args[index + 1]
			"--shot":
				_shot = args[index + 1]
	# 与 GUT 启动钩子一样隔离 user://，不碰玩家真实存档（导出包带窗口跑时同样适用）。
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-playtest/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	var release: Callable = _release_feature
	ArtResolver.feature_probe = release
	ViewSet.feature_probe = release
	UiSkin.feature_probe = release
	_run.call_deferred()


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


func _run() -> void:
	# 走查按跑速走（城市默认走、按住 Shift 跑）：键盘全程按住 app_run，鼠标在城市用右键点地。
	GameInputActions.register()
	Input.action_press(&"app_run")
	if DisplayServer.get_name() == "headless":
		# 无头窗口默认 64×64，菜单按钮放不下会一直停在“先滚到可见再确认”，按桌面窗口尺寸布局。
		root.size = Vector2i(1280, 800)
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	if not _data.is_empty():
		_main.content_directory = _data
	root.add_child(_main)
	_started = Time.get_ticks_msec()
	_progress_at = _started
	Diagnostics.clear()
	var deadline: int = _started + _minutes * 60000
	while Time.get_ticks_msec() < deadline and _goal != &"done":
		await process_frame
		_release_held()
		_bind_events()
		_watch_progress()
		if _stuck >= STUCK_LIMIT:
			_issue("abort", "连续 %d 次长时间无进展，结束本局" % STUCK_LIMIT)
			break
		if _cooldown > 0:
			_cooldown -= 1
			continue
		_step()
	if _goal != &"done":
		_issue("timeout", "到时未完成，停在目标 %s" % _goal)
	_finish()


## 每帧决定一个输入；没有可做的事就等。
func _step() -> void:
	if _main.session == null or _main.presentation.loading.visible:
		return
	var ui: GameUi = _main.ui
	if _main.text_box.active:
		_read_text(_main.text_box.rendered)
		var shown: String = _main.text_box.rendered.strip_edges().left(40)
		if shown != _last_text:
			_last_text = shown
			_note("text %s" % shown.replace("\n", " "))
		if _mouse:
			var next: Control = _main.text_box._next
			if next.is_visible_in_tree():
				_click_control(next, 4)
			else:
				_click(root.get_visible_rect().get_center(), MOUSE_BUTTON_LEFT, 4)
		else:
			_press(KEY_ENTER, 2)
		return
	if ui.active:
		_answer_ui(ui)
		return
	var interaction: GameInteraction = _main.interaction
	if interaction.is_waiting_step_input():
		match interaction.step_input_kind:
			&"city":
				_city_step()
			&"sea":
				_sea_step()
		return
	if _main.combat_host.is_menu_waiting():
		# 战斗面板自己的菜单：先确认默认项，结果看日志再细化。
		_confirm(6)


# —— 界面应答 ——


func _answer_ui(ui: GameUi) -> void:
	match ui._kind:
		&"menu":
			if is_instance_valid(ui.hero_select) and ui.hero_select.visible:
				_answer_hero(ui.hero_select)
				return
			if not ui.is_menu_ready():
				return
			_answer_menu(ui)
		&"confirm":
			if is_instance_valid(ui.hero_select) and ui.hero_select.is_confirming():
				if _mouse:
					_click_control(ui.hero_select._accept, 6)
				else:
					_press(KEY_ENTER, 6)
				return
			_answer_confirm(ui)
		&"number":
			_answer_number(ui)
		&"name":
			if _mouse:
				_click_control(_confirm_button(ui), 6)
			else:
				_press(KEY_ENTER, 6)
		_:
			_issue("ui", "未知输入类型 %s" % ui._kind)
			_cancel(10)


func _answer_hero(view: HeroSelectView) -> void:
	if _mouse:
		# 鼠标点头像只是选中，开始要点“确认”。
		if view.selected_index() != _hero:
			_click_control(view._cells[_hero], 10)
		else:
			_click_control(view._accept, 10)
		return
	# 头像每行 COLUMNS 个，左右只在行内循环：先上下换行，再左右。
	var here: int = view.selected_index()
	var row: int = floori(float(here) / HeroSelectView.COLUMNS)
	var goal_row: int = floori(float(_hero) / HeroSelectView.COLUMNS)
	if row < goal_row:
		_press(KEY_DOWN, 4)
	elif row > goal_row:
		_press(KEY_UP, 4)
	elif here < _hero:
		_press(KEY_RIGHT, 4)
	elif here > _hero:
		_press(KEY_LEFT, 4)
	else:
		_press(KEY_ENTER, 6)


## 期望的选项值；-1 表示取消（Esc）。
func _want(menu: StringName) -> int:
	var count: int = _menus.get(String(menu), 0)
	_menus[String(menu)] = count + 1
	var saveload: bool = _goal == &"saveload"
	var harbor: int = -1
	if _goal == &"harbor" and not _supplied:
		harbor = 1
	elif _goal in [&"harbor", &"depart"]:
		harbor = 0
	var table: Dictionary = {
		&"app.title": 1,
		&"app.heroes": _hero,
		&"facility.market": 0 if not _bought else (1 if not _sold else -1),
		&"facility.harbor": harbor,
		# 没有船的主角（港务所说“如果不去造船厂买船”）：造船厂选“二手船”。
		&"facility.shipyard": 1 if _need_ship else -1,
		# 补给网格首项是“补给/丢弃”切换（值 -2），其后第一艘船的水（0）、粮食（1）。
		&"harbor.supply":
		SUPPLY_CELLS[_supply_picks] if _supply_picks < SUPPLY_CELLS.size() else -1,
		# 出航还是灰的（船没造好）就去旅馆就寝让日子过去；有船后在酒馆招一次水手。
		&"facility.lodge": 2 if _depart_blocked and (not _slept or _night()) else -1,
		&"facility.pub":
		(
			0
			if (
				(_depart_blocked or _need_crew)
				and not _recruited
				and Paths.pub_recruit_enabled(_main.session.ctx)
			)
			else -1
		),
		&"sea.29": 2 if _goal == &"sail" and _adjacent_target() else (5 if saveload else -1),
		&"app.sea_options": (1 if not _saved else (2 if not _loaded else -1)) if saveload else -1,
		# 第一次遭遇照打，之后撤退。
		&"combat.encounter": 0 if _battles == 0 else 1,
	}
	# 剧情里的选择取第一个可用项（通常是“接受”）；买二手船取当前一艘（单件画面首项为“是”）。
	if String(menu).begins_with("dos-zh:") or menu == ShipDetailSpec.MENU:
		var first: Button = Paths.first_option(_main.ui)
		if first != null:
			_note("%s 取第一项：%s" % [menu, first.text])
			return Paths.option_of(first).value
	if String(menu).begins_with("facility.") and not table.has(menu):
		# 只是路过的设施：看一眼就退出。
		return -1
	return table.get(menu, -2)


func _answer_menu(ui: GameUi) -> void:
	var menu: StringName = ui.menu_id
	if menu == &"facility.harbor":
		_bounces = 0
	var key: String = "%s#%d" % [menu, ui._buttons.size()]
	var fresh: bool = key != _menu_seen
	if fresh:
		_menu_seen = key
		_menu_presses = 0
	if _answer_list(ui, menu):
		if fresh:
			_note("menu %s（列表）" % menu)
		return
	var want: int = _want(menu)
	if fresh:
		_note(
			"menu %s want=%d（%s）blocked=%s" % [menu, want, Paths.option_labels(ui), _depart_blocked]
		)
	if want == -2:
		_issue("menu", "未预期的菜单 %s（%s），按 Esc" % [menu, Paths.option_labels(ui)])
		want = -1
	var target: Button
	for button: Button in ui._buttons:
		var candidate: MenuOption = Paths.option_of(button)
		if candidate != null and candidate.value == want and not button.disabled:
			target = button
	if want == -1:
		_cancel(8)
	elif target == null and menu == &"facility.harbor" and want == 1:
		_note("补给选项不可用（满载），直接出港")
		_supplied = true
	elif target == null and menu == &"facility.harbor" and want == 0 and _goal == &"harbor":
		# 开局剧情没走完时出航是灰的（若昂要先见公爵、再去酒馆）：像玩家一样再逛一轮。
		_depart_blocked = true
		if _passes >= 6:
			_issue("softlock", "逛了 %d 轮设施，港务所“出航”仍不可用" % _passes)
			_goal = &"done"
		else:
			_milestone("出航不可用，剧情未推进，第 %d 轮再逛设施" % (_passes + 1))
			_queue_doors(_main.session.ctx.services.city.get_walk_state())
			_goal = &"visit"
		_cancel(8)
	elif target == null:
		_issue("menu", "菜单 %s 的选项 %d 不可用（%s），按 Esc" % [menu, want, Paths.option_labels(ui)])
		_cancel(8)
	elif _mouse or root.gui_get_focus_owner() == target:
		if menu == &"facility.harbor" and want == 1:
			_supplied = true
			_supply_picks = 0
		if menu == &"harbor.supply":
			_supply_picks += 1
		_need_ship = _need_ship and menu != ShipDetailSpec.MENU
		if menu == &"facility.harbor" and want == 0:
			_depart_tries += 1
			if _depart_tries > 6:
				_issue("softlock", "港务所连按 %d 次出航仍没出港（tick=%d）" % [_depart_tries, _tick()])
				_goal = &"done"
		_slept = _slept or (menu == &"facility.lodge" and want == 2)
		_recruited = _recruited or (menu == &"facility.pub" and want == 0)
		if _mouse:
			_click_control(target, 8)
		else:
			_press(KEY_ENTER, 8)
	else:
		_navigate(ui, menu, want)


## 选第一项的列表：买卖货物、补给各选一次，之后退出；存档列表与其余表格同理。处理了返回 true。
func _answer_list(ui: GameUi, menu: StringName) -> bool:
	var picks: Dictionary = {
		&"market.buy.goods": &"bought",
		&"market.sell.goods": &"sold",
		&"pub.crew.ship": &"crew_ship",
	}
	var table: bool = is_instance_valid(ui._table_panel) and ui._buttons.is_empty()
	if not (picks.has(menu) or ui.is_save_list_open() or table):
		return false
	var flag: StringName = picks.get(menu, &"")
	var take: bool = ui.is_save_list_open() or (not flag.is_empty() and not _picked.has(flag))
	if take and not flag.is_empty():
		_picked[flag] = true
		_bought = _bought or flag == &"bought"
		_sold = _sold or flag == &"sold"
	if not take:
		_cancel(8)
	elif _mouse:
		var holder: Node = ui._table_panel
		if ui.is_save_list_open():
			holder = ui._slot_list
		var row: Button = Paths.first_button(holder)
		if row == null:
			_issue("mouse", "列表 %s 找不到可点的行" % menu)
			_cancel(8)
		else:
			_click_control(row, 8)
	else:
		_press(KEY_ENTER, 8)
	return true


## 键盘：按“下”移焦点到目标项；焦点没动（横排按钮）就改按“右”。
func _navigate(ui: GameUi, menu: StringName, want: int) -> void:
	var focus: Control = root.gui_get_focus_owner()
	if _menu_presses > 0 and focus == _last_focus:
		_nav_key = KEY_RIGHT if _nav_key == KEY_DOWN else KEY_DOWN
	_last_focus = focus
	_menu_presses += 1
	if _menu_presses > 2 * ui._buttons.size() + 4:
		_issue("menu", "菜单 %s 移不到选项 %d（%s），按 Esc" % [menu, want, Paths.option_labels(ui)])
		_menu_presses = 0
		_cancel(8)
		return
	_press(_nav_key, 3)


func _answer_confirm(ui: GameUi) -> void:
	var question: String = ui._title.text
	_read_text(question)
	_note("confirm %s" % question.left(40))
	# 一律选“是”（默认焦点）；出港、入港、存读档都要“是”。
	if _mouse:
		_click_control(ui._buttons[0], 8)
	else:
		_press(KEY_ENTER, 8)


func _answer_number(ui: GameUi) -> void:
	var edit: LineEdit = ui._number.get_line_edit()
	# 补给只取三成（水填满舱位就装不下粮食），其余（招水手等）尽量多。
	var share: float = 0.3 if _menu_seen.begins_with("harbor.supply") else 1.0
	if _mouse:
		# 鼠标不打字：HD 数量面板在滑条上点到对应比例，再点确认。
		var slider: HSlider = Paths.find_slider(ui._list)
		if slider != null and _slid != ui._number.get_instance_id():
			_slid = ui._number.get_instance_id()
			var rect: Rect2 = slider.get_global_rect()
			var x: float = rect.position.x + maxf(2.0, rect.size.x * share - 2.0)
			_click(Vector2(x, rect.get_center().y), MOUSE_BUTTON_LEFT, 4)
			return
		_click_control(_confirm_button(ui), 8)
		return
	var amount: String = str(maxi(1, floori(ui._number.max_value * share)))
	if edit.text != amount:
		edit.select_all()
		_type_text(amount)
		return
	_press(KEY_ENTER, 8)


## 数额、命名的“确认”按钮：按文字找，找不到取最后一个可用按钮。
func _confirm_button(ui: GameUi) -> Button:
	var caption: String = ui.label(TextRef.ui("common.confirm"))
	var fallback: Button
	for button: Button in ui._buttons:
		if button.disabled or not button.is_visible_in_tree():
			continue
		if button.text == caption:
			return button
		fallback = button
	return fallback


# —— 城市 ——


func _city_step() -> void:
	var city: CityService = _main.session.ctx.services.city
	var walk: CityWalkState = city.get_walk_state()
	var port: int = _main.session.ctx.state.world.current_port_id
	if _in_building >= 0:
		_note("left building %d" % _in_building)
		_in_building = -1
		_path.clear()
	match _goal:
		&"newgame":
			_home_port = port
			_milestone("进入首港城市 port=%d" % port)
			_queue_doors(walk)
			_goal = &"visit"
			if _until == "city":
				_goal = &"until"
				for frame: int in 120:
					await process_frame
				if not _shot.is_empty() and DisplayServer.get_name() != "headless":
					root.get_texture().get_image().save_png(_shot)
					_note("截图 %s" % _shot)
				_goal = &"done"
		&"visit":
			if _doors.is_empty() and _night_door >= 0:
				_wait_night(city, walk)
				return
			if _doors.is_empty():
				_milestone("首港设施逛完 买=%s 卖=%s" % [_bought, _sold])
				_goal = &"harbor"
				return
			_walk_to(city, walk, _doors[0])
		&"until":
			return
		&"harbor", &"depart":
			if _goal == &"depart" and _arrived_port < 0:
				_arrived_port = port
				_milestone("靠港 port=%d" % port)
			_walk_to(city, walk, HARBOR)
		_:
			_issue("flow", "目标 %s 时意外回到城市 port=%d" % [_goal, port])
			_goal = &"depart"


## 一天 72 tick，22:00–24:00 是 tick 66–71；没到就在教会与银行之间来回走（不进旅馆，免得一觉睡过头）。
func _wait_night(city: CityService, walk: CityWalkState) -> void:
	var tick: int = _main.session.ctx.state.calendar.tick
	if tick >= NIGHT_TICK:
		_walk_to(city, walk, _night_door)
		return
	_walk_to(city, walk, NIGHT_FILLERS[_night_filler % NIGHT_FILLERS.size()])


## 把本港除港务所外的设施排进待逛队列（FF 坐标是原版占位，不是出口）。
func _queue_doors(walk: CityWalkState) -> void:
	_doors.clear()
	for door: Dictionary in walk.map.doors:
		var building: int = door["building_id"]
		var x: int = door["x"]
		if building != HARBOR and not _doors.has(building) and x != 255:
			_doors.append(building)
	_doors.sort()
	_passes += 1


## 走向某设施的门：BFS 出路径，按方向键逐格走；走到门上由游戏自己进设施。
## 一步要走完才接下一次输入，所以只在位置变了或上次按键已过 400 毫秒时再按。
func _walk_to(city: CityService, walk: CityWalkState, building: int) -> void:
	var start: Vector2i = walk.position()
	# 上一步没走到预期格（被人物挤开）就重新规划。
	if start != _last_cell and _expected_cell != Vector2i(-999, -999):
		if start != _expected_cell:
			_path.clear()
		_expected_cell = Vector2i(-999, -999)
	var index: int = _path.find(start)
	if _door_target != building or index < 0:
		if _door_target != building:
			_short_hops = false
		_click_best = -1
		_idle_clicks = 0
		_door_target = building
		_blocked.clear()
		# 白天人物占住周围 3×3，撞上会被挤开；绕开人物，绕不开就等人物走开。
		if walk.daylight:
			for actor: CityActor in walk.actors:
				for dy: int in range(-1, 2):
					for dx: int in range(-1, 2):
						_blocked[actor.position + Vector2i(dx, dy)] = true
		_path = Paths.city_path(city, walk.map, start, building, _blocked)
		if _path.is_empty():
			# 人物只在玩家走动时才动，原地等没用：不管人物照走，被挤开再重算。
			_blocked.clear()
			_path = Paths.city_path(city, walk.map, start, building, _blocked)
		if _path.is_empty():
			_issue("city", "走不到设施 %d（从 %s）" % [building, start])
			_doors.erase(building)
			_door_target = -1
			return
		_note("city path to %d from %s: %d steps" % [building, start, _path.size()])
		index = 0
	if index + 1 >= _path.size():
		return
	if start == _last_cell and Time.get_ticks_msec() - _last_press_at < 400:
		return
	if _mouse:
		_city_click(start, index)
		return
	var delta: Vector2i = _path[index + 1] - start
	var direction: int = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT].find(delta)
	_last_cell = start
	_expected_cell = _path[index + 1]
	_last_press_at = Time.get_ticks_msec()
	_press(CITY_KEYS[direction], 1)


## 鼠标：点路径上最远一个在屏幕内的格子，由游戏自己寻路走过去；终点是门。
## 走动中（位置在变）不再点；停了 1.5 秒还没到就再点一次，同一格点三次不动记卡点。
func _city_click(start: Vector2i, index: int) -> void:
	if start != _last_cell:
		_last_cell = start
		_last_press_at = Time.get_ticks_msec()
		_same_clicks = 0
		if _last_press_at > 0 and _clicked_cell != Vector2i(-999, -999):
			return
	if Time.get_ticks_msec() - _last_press_at < 1500 and _clicked_cell != Vector2i(-999, -999):
		return
	var view: CityViewBase = _main.interaction.city_view
	var screen: Rect2 = root.get_visible_rect()
	# 游戏的点选寻路只看地形不避人物：点远处会撞上门前的人、侧滑后又被拉回，原地来回。
	# 连点三次路径进度不前，记一次卡点，改按避人路线每次只点前面两格（像玩家那样绕过去）。
	if index > _click_best:
		_click_best = index
		_idle_clicks = 0
	elif _clicked_cell != Vector2i(-999, -999):
		_idle_clicks += 1
		if _idle_clicks == 3 and not _short_hops:
			_issue("mouse", "点远处格子主角原地来回（在 %s，多半被门前人物挡住），改为短距离点击" % start)
			_short_hops = true
			_path.clear()
			_click_best = -1
			_idle_clicks = 0
			return
	var target: int = index + 1
	if _short_hops:
		target = mini(index + 2, _path.size() - 1)
	for k: int in range(_path.size() - 1 if not _short_hops else target, index, -1):
		var point: Vector2 = view.call("cell_screen_position", _path[k])
		if screen.grow(-8).has_point(point) and not Paths.covered(_main, point, screen):
			target = k
			break
	var cell: Vector2i = _path[target]
	if cell == _clicked_cell:
		_same_clicks += 1
		if _same_clicks == 3:
			var door: bool = target == _path.size() - 1
			_issue("mouse", "城市里点 %s 三次角色不动（%s，在 %s）" % [cell, "设施门格" if door else "路面格", start])
		if _same_clicks >= 3:
			# 记完卡点后用一次方向键补上这一步，让后面的流程继续。
			var delta: Vector2i = _path[index + 1] - start
			var direction: int = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT].find(
				delta
			)
			_fallbacks += 1
			_press(CITY_KEYS[direction], 1)
			_last_press_at = Time.get_ticks_msec()
			return
	else:
		_same_clicks = 0
	_clicked_cell = cell
	_last_press_at = Time.get_ticks_msec()
	var point: Vector2 = view.call("cell_screen_position", cell)
	_click(point, MOUSE_BUTTON_RIGHT, 2)


# —— 海上 ——


func _sea_step() -> void:
	var ctx: FlowContext = _main.session.ctx
	var voyage: VoyageService = ctx.services.voyage
	var here: Vector2i = voyage.get_player_position()
	match _goal:
		&"harbor":
			_milestone("出港 day=%d" % ctx.state.calendar.tick)
			_depart_tries = 0
			_goal = &"sail"
			_path.clear()
		&"depart":
			_milestone("再次出港")
			_goal = &"saveload"
	match _goal:
		&"sail":
			if _adjacent_target():
				_cancel(10)
				return
			if _path.is_empty() or not _path.has(here):
				var found: Dictionary = Paths.sea_path(ctx, here, _home_port)
				_path = found["path"]
				_target_port = found["port"]
				if _path.is_empty():
					_issue("sea", "找不到能靠的邻港（从 %s）" % here)
					_goal = &"done"
					return
				_note("sea target port %d, %d steps" % [_target_port, _path.size()])
			var index: int = _path.find(here)
			if _mouse:
				_sea_click(here, index)
			elif index >= 0 and index + 1 < _path.size():
				var direction: int = Paths.SEA_STEPS.find(_path[index + 1] - here)
				_press(SEA_KEYS[direction], 4)
		&"saveload":
			if _saved and _loaded:
				_milestone("海上存档并读档")
				_goal = &"battle"
				_sea_days = ctx.state.calendar.tick
				return
			_cancel(10)
		&"battle":
			if ctx.state.calendar.tick - _sea_days > 60:
				_milestone("海上航行 60 天未遇海战")
				_goal = &"done"
				return
			# 往回首港方向随便开，靠时间等遭遇。
			if _mouse:
				_path = [here, here + Paths.SEA_STEPS[(ctx.state.calendar.tick >> 3) % 8] * 6]
				_sea_click(here, 0)
			else:
				_press(SEA_KEYS[(ctx.state.calendar.tick >> 3) % 8], 30)


## 鼠标：点路径上最远一个落在选框（PICK_SPAN）内的海面格，游戏自动航行过去。
func _sea_click(here: Vector2i, index: int) -> void:
	if here != _last_cell:
		_last_cell = here
		_last_press_at = Time.get_ticks_msec()
		return
	if Time.get_ticks_msec() - _last_press_at < 2000:
		return
	var view: SeaViewBase = _main.interaction.sea_view
	var origin: Vector2i = view.get("origin")
	var span: int = Hd2dSeaView.PICK_SPAN
	var box: Rect2i = Rect2i(origin, Vector2i(span, span))
	var target: Vector2i = Vector2i(-1, -1)
	for k: int in range(_path.size() - 1, maxi(index, 0), -1):
		if box.has_point(_path[k]):
			target = _path[k]
			break
	if target.x < 0:
		_issue("mouse", "海上路径没有落在可点选框里的格子（船在 %s，选框 %s）" % [here, box])
		_last_press_at = Time.get_ticks_msec() + 10000
		return
	_last_press_at = Time.get_ticks_msec()
	var point: Vector2 = view.call("cell_screen_position", target)
	_click(point, MOUSE_BUTTON_LEFT, 4)


func _adjacent_target() -> bool:
	if _target_port < 0 or _main.session == null:
		return false
	var ctx: FlowContext = _main.session.ctx
	return (
		Paths.port_near(ctx, ctx.services.voyage.get_player_position(), _home_port) == _target_port
	)


# —— 观察与记录 ——


func _bind_events() -> void:
	if _main.session == null or _main.session == _bound:
		return
	_bound = _main.session
	_main.session.events.emitted.connect(_event)


func _event(event: GameEvent) -> void:
	var line: String = "%dms %s %s" % [_elapsed(), event.type, str(event.data).left(100)]
	_events.append(line)
	if _events.size() > 200:
		_events.remove_at(0)
	match event.type:
		&"city.door":
			_in_building = event.data.get("building_id", -1)
			_note("enter building %d" % _in_building)
			if _in_building == HARBOR and _goal in [&"harbor", &"depart"]:
				_bounce()
			if _goal == &"visit":
				_doors.erase(_in_building)
				if _night_door >= 0 and _doors.is_empty():
					if _in_building == _night_door:
						_milestone("夜里进了设施 %d（tick=%d）" % [_in_building, _tick()])
						_night_door = -1
						_night_done = true
					else:
						_night_filler += 1
		&"combat.started":
			_battles += 1
			_milestone("海战开始（第 %d 次）" % _battles)
		&"combat.ended":
			_milestone("海战结束")
			if _goal == &"battle":
				_goal = &"done"
		&"persist.saved":
			if _goal == &"saveload" and not _saved:
				_saved = true
				_milestone("海上手动存档")
		&"app.loaded":
			if _goal == &"saveload":
				_loaded = true
				_milestone("读档完成")
		&"voyage.arrived":
			if _goal == &"sail":
				_goal = &"depart"


func _watch_progress() -> void:
	if _main.session == null:
		return
	var ui: GameUi = _main.ui
	var ctx: FlowContext = _main.session.ctx
	var position: String = ""
	if ctx != null and ctx.services != null:
		if (
			_main.interaction.step_input_kind == &"city"
			and ctx.services.city.get_walk_state() != null
		):
			position = str(ctx.services.city.get_walk_state().position())
		elif ctx.services.voyage != null:
			position = str(ctx.services.voyage.get_player_position())
	var print_now: bool = Time.get_ticks_msec() - _last_print > 5000
	var state: String = (
		"goal=%s phase=%s ui=%s/%s/%s text=%s step=%s pos=%s events=%d"
		% [
			_goal,
			_main.session.phase,
			ui.active,
			ui._kind,
			ui.menu_id,
			_main.text_box.active,
			_main.interaction.step_input_kind,
			position,
			_events.size(),
		]
	)
	if print_now:
		_last_print = Time.get_ticks_msec()
		print("NK2_PLAY %dms %s" % [_elapsed(), state])
	if state != _fingerprint:
		_fingerprint = state
		_progress_at = Time.get_ticks_msec()
	elif Time.get_ticks_msec() - _progress_at > STUCK_MS:
		_stuck += 1
		_progress_at = Time.get_ticks_msec()
		_issue("stuck", "%.0f 秒无进展：%s" % [STUCK_MS * 0.001, state])
		_cancel(30)


func _read_text(text: String) -> void:
	# 出航被拒（多半缺水手）：先去酒馆招水手，回港务所补给后再出航。
	if _goal == &"harbor" and text.contains("酒馆") and not _pub_sent:
		# 港务所剧情把人打发去酒馆（找人、招水手）：先去酒馆，顺便招水手。
		_pub_sent = true
		_need_crew = true
		_doors = [1]
		_goal = &"visit"
		_milestone("港务所提示去酒馆：%s" % text.left(40))
	if text.contains("造船厂买船") and not _need_ship:
		_need_ship = true
		_doors = [SHIPYARD]
		_goal = &"visit"
		_milestone("没有船，先去造船厂买二手船")
	if text.contains("晚上１０点到１２点之间去公爵府") and _night_door < 0 and not _night_done:
		_night_door = DUKE_MANSION
		_milestone("酒馆转告夜里 10–12 点去公爵府，等到 tick %d 再去" % NIGHT_TICK)
	if _goal == &"harbor" and text.contains("这样可走不了") and _need_crew:
		_refusals += 1
		if _refusals >= 3:
			_issue("softlock", "补给和招水手后出航仍被拒（tick=%d）" % _tick())
			_goal = &"done"
	if _goal == &"harbor" and text.contains("这样可走不了") and not _need_crew:
		_need_crew = true
		_supplied = false
		_doors = [1]
		_goal = &"visit"
		_milestone("出航被拒（“这样可走不了”），先去酒馆招水手再补给")
	for marker: String in PLACEHOLDERS:
		if text.contains(marker) and not _texts.has(text):
			_texts[text] = true
			_issue("text", "占位文案：%s" % text.left(80))


## 进港务所没出菜单就被送出来（剧情没走完）：连续 3 次就再逛一轮设施，逛到第 6 轮判软锁。
func _bounce() -> void:
	_bounces += 1
	if _bounces < 3:
		return
	_bounces = 0
	if _passes >= 6:
		_issue("softlock", "港务所反复不出菜单，已逛 %d 轮设施" % _passes)
		_goal = &"done"
		return
	_milestone("港务所不出菜单，第 %d 轮再逛设施" % (_passes + 1))
	_queue_doors(_main.session.ctx.services.city.get_walk_state())
	_goal = &"visit"


## 18:00 到次日 6:00（一天 72 tick）：设施多半关门，出航不可用时进旅馆就再睡一觉。
func _night() -> bool:
	return _tick() >= 54 or _tick() < 18


func _tick() -> int:
	return _main.session.ctx.state.calendar.tick


func _milestone(message: String) -> void:
	print("NK2_PLAY_MILESTONE %dms %s" % [_elapsed(), message])
	_milestones.append({"t": _elapsed(), "goal": String(_goal), "what": message})


func _issue(kind: String, message: String) -> void:
	print("NK2_PLAY_ISSUE %dms [%s] %s" % [_elapsed(), kind, message])
	(
		_issues
		. append(
			{
				"t": _elapsed(),
				"kind": kind,
				"goal": String(_goal),
				"what": message,
				"recent_events": _events.slice(-8),
			}
		)
	)


func _note(message: String) -> void:
	print("NK2_PLAY_NOTE %dms %s" % [_elapsed(), message])


func _elapsed() -> int:
	return Time.get_ticks_msec() - _started


# —— 输入 ——


## 发按下，下一帧发松开；cooldown 帧内不再发别的。
func _press(keycode: int, cooldown: int) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	root.push_input(event, true)
	_held = event
	_cooldown = cooldown


func _release_held() -> void:
	if _held == null:
		return
	var event: InputEvent = _held.duplicate()
	event.set(&"pressed", false)
	_held = null
	root.push_input(event, true)


## 确认：键盘 Enter；鼠标点当前焦点控件，没有就点屏幕中央。
func _confirm(cooldown: int) -> void:
	if not _mouse:
		_press(KEY_ENTER, cooldown)
		return
	var focus: Control = root.gui_get_focus_owner()
	if focus != null and focus.is_visible_in_tree():
		_click_control(focus, cooldown)
	else:
		_click(root.get_visible_rect().get_center(), MOUSE_BUTTON_LEFT, cooldown)


## 取消：键盘 Esc；鼠标右键（app_cancel 认右键）。
func _cancel(cooldown: int) -> void:
	if _mouse:
		_click(root.get_visible_rect().get_center(), MOUSE_BUTTON_RIGHT, cooldown)
	else:
		_press(KEY_ESCAPE, cooldown)


func _click_control(control: Control, cooldown: int) -> void:
	if control == null or not control.is_visible_in_tree():
		_issue("mouse", "要点的控件不在屏幕上")
		_cancel(cooldown)
		return
	var label: String = "%s %s" % [control.get_class(), control.name]
	if label != _last_clicked:
		_last_clicked = label
		_note("click %s at %s" % [label, control.get_global_rect()])
	_click(control.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, cooldown)


## 先移过去再按下，下一帧松开（与按键共用 _held）。
func _click(position: Vector2, button: MouseButton, cooldown: int) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	root.push_input(motion, true)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.position = position
	event.global_position = position
	event.button_mask = (
		MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	)
	event.pressed = true
	root.push_input(event, true)
	_held = event
	_cooldown = cooldown


func _type_text(text: String) -> void:
	for character: String in text:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = OS.find_keycode_from_string(character)
		event.unicode = character.unicode_at(0)
		event.pressed = true
		root.push_input(event, true)
	_cooldown = 3


func _finish() -> void:
	var errors: Array = Paths.diagnostics(false)
	var strict: Array = Paths.diagnostics(true)
	var report: Dictionary = {
		"hero": _hero,
		"input": "mouse" if _mouse else "keyboard",
		"keyboard_fallbacks": _fallbacks,
		"goal_reached": String(_goal),
		"elapsed_ms": _elapsed(),
		"milestones": _milestones,
		"issues": _issues,
		"menus_seen": _menus,
		"diagnostic_errors": errors,
		"strict_missing": strict,
		"last_events": _events.slice(-40),
	}
	var file: FileAccess = FileAccess.open(_out, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "  ", false) + "\n")
		file.close()
	print(
		(
			"NK2_PLAY_RESULT hero=%d goal=%s milestones=%d issues=%d errors=%d strict=%d"
			% [_hero, _goal, _milestones.size(), _issues.size(), errors.size(), strict.size()]
		)
	)
	ToolQuit.quit(self, 0 if _goal == &"done" else 1)
