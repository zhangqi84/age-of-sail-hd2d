# 需求：只用鼠标能玩通（用户 10-26）；单挑新手引导（新手引导分镜-甲板读招.md）   验收：无（RCW-0170、RC-304、RC-309 回归）
# 出处：RCW-0170（P0）第 11 课“放手打”重新洗牌发牌时，摊开的整副牌点不动，只能按确认键继续：
# 第 11 课开头的气泡点掉后，引导层只清了“等点击”的标记，鼠标过滤仍是 STOP，全屏引导层把点牌堆的点击吞掉。
# 新档首场剧情单挑必经新手引导，鼠标玩家因此卡死。
# 这里起真实的组合根（单挑视图、甲板牌桌、引导层），从第 1 课走到结束页再进正式单挑，
# RC-304：默认窗口下结束页按内容撑高，“开始单挑”“再练一次”被挤出窗口；结束页按可见矩形核两个按钮，再点“开始单挑”。
# RC-309：第 11 课练习和正式单挑开局发牌时把“牌表”按钮随托盘藏起、之后再没亮回；结束页点“再练一次”
# 重走到第 10 课，牌表按钮不见，鼠标完不成这一课（正式单挑里同样没有牌表）。重练两档窗口各走一遍。
# 全程只往视口推真实鼠标事件（移动、按下、松开），不调界面方法、不发信号，避免别的课还有同类卡点。
extends GutTest

const MAX_FRAMES: int = 60000

var _host: CombatViewHost
var _time_scale: float = 1.0
var _window: Vector2i
## 最近一次点击前后的画面状态（卡住时写进失败信息）。
var _diag: String = ""
## 教学进行中（combat.duel_tutorial 的 active）；用来分清第 11 课的洗牌和正式单挑开局的洗牌。
var _in_tutorial: bool = false
## 第 11 课洗牌时改点“跳过教学”（RC-296 第二条）。
var _skip_on_deal: bool = false
var _skip_clicked: bool = false
## 结算卡亮着时课名条淡没了（RC-297）。
var _bar_gave_way: bool = false
## 走到过结束页、核过两个按钮的可见矩形（RC-304）。
var _end_buttons_seen: bool = false
## 收尾换掉上下文服务后，单挑协程可能还没退出；用例自己拿住服务，免得回调里的捕获先被释放。
var _keep: Array = []
## 结束页先点几次“再练一次”再开始单挑（RC-309）。
var _replays_left: int = 0
## 第 10 课等点牌表时，牌表按钮在窗口里看得见的次数（RC-309）。
var _table_lessons: Dictionary = {}
## 正式单挑第一次询问时牌表按钮看得见（RC-309：发牌藏掉后没再亮）。
var _formal_table_shown: bool = false
## 结算卡亮着而课名条没让位的记录（RC-297）：“遍 N L课 步骤 …”。
var _covered: Array[String] = []
var _covered_frames: int = 0
## 第几遍教学（首遍 1，“再练一次”后 2）。
var _round: int = 1


func before_each() -> void:
	_time_scale = Engine.time_scale
	Engine.time_scale = 8.0
	_gut_layer(false)
	# 无头运行视口默认很小，点不到设计稿坐标；按桌面默认窗口 1280×720 摆（RC-304 在这个尺寸下按钮出窗）。
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1280, 720)


func after_each() -> void:
	_keep = []
	_covered.clear()
	_covered_frames = 0
	_round = 1
	Engine.time_scale = _time_scale
	HdDuelDeckPool.auto_hold = 1.0
	_gut_layer(true)
	get_tree().root.size = _window


## GUT 自己的输出面板盖在游戏界面上面，会接走推进视口的鼠标点击；测试期间先藏起来。
func _gut_layer(shown: bool) -> void:
	var layer: CanvasLayer = get_tree().root.get_node_or_null(^"GutRunner/GutLayer") as CanvasLayer
	if layer != null:
		layer.visible = shown


func _start() -> Array:
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var interaction: GameInteraction = GameInteraction.new(ui, text)
	var battle_session: BattleSession = CombatFixture.session([], fail_test, interaction)
	var service: CombatService = battle_session.services.combat as CombatService
	service.duel_rules = CombatService.DUEL_DECK
	service.deck_tutorial = true
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, interaction, battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	_host = CombatViewHost.new()
	_host.views = ViewSet.new(true)
	add_child_autofree(_host)
	_host.configure(session, interaction, ui, null)
	battle_session.ctx.events.emitted.connect(_host.on_event)
	battle_session.ctx.events.emitted.connect(_watch)
	return [battle_session, service]


func _watch(event: GameEvent) -> void:
	if event.type == &"combat.duel_tutorial":
		_in_tutorial = event.data.get("active", false)


func _click(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame
	var hovered: Control = get_viewport().gui_get_hovered_control()
	_diag = "点=%s 指针下=%s" % [point, hovered.get_path() if hovered != null else "无"]
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
		await get_tree().process_frame


func _settle(frames: int = 12) -> void:
	for frame: int in frames:
		await get_tree().process_frame


func _center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


## 这一手要点的牌或圆钮：引导点名的优先，否则第一张开放的。
func _pick(board: HdDuelDeckBoard) -> Control:
	var want: StringName = board.tutorial.focus_key()
	var first: Control = null
	for item: Control in board.hand.items:
		if not item.is_visible_in_tree():
			continue
		var key: StringName = &""
		if item is HdDuelDeckCard:
			var card: HdDuelDeckCard = item as HdDuelDeckCard
			if card.locked:
				continue
			key = card.key
		else:
			key = StringName(str(item.get_meta(&"spot", "")))
		if not board.tutorial.allows(key):
			continue
		if want != &"" and key == want:
			return item
		if first == null:
			first = item
	var spot: String = ""
	for target: Variant in board.tutorial.info.get("target", []):
		if str(target).begins_with("disc:"):
			spot = str(target).get_slice(":", 1)
	if not spot.is_empty():
		for item: Control in board.hand.items:
			if str(item.get_meta(&"spot", "")) == spot and item.is_visible_in_tree():
				return item
	return first


## 亮着整副牌等洗牌：点牌堆（或第 11 课改点“跳过教学”）。
func _deal_step(board: HdDuelDeckBoard) -> String:
	await _settle()
	if not board.deal_waiting:
		return "busy"
	if _in_tutorial and _skip_on_deal:
		var skip: Control = board.tutorial.get(&"_skip")
		await _click(_center(skip))
		_skip_clicked = true
		return "L11deal"
	await _click(_center(board.pool))
	var hit: Control = get_viewport().gui_get_hovered_control()
	for member: StringName in [&"_bubble", &"_bar", &"_explain", &"_end", &"_skip"]:
		var part: Control = board.tutorial.get(member)
		if hit != null and (hit == part or part.is_ancestor_of(hit)):
			_diag += " 挡住的是 %s（可见=%s）" % [member, part.is_visible_in_tree()]
	return "L11deal" if _in_tutorial else "deal"


## 一步：看画面上在等什么，用鼠标点它；返回这一步的说明（用于失败信息），走到正式单挑返回空串。
func _step(view: Hd2dDuelView) -> String:
	var board: HdDuelDeckBoard = view.deck
	if board.deal_waiting and board.pool.waiting:
		return await _deal_step(board)
	if not board.waiting:
		return "busy"
	await _settle()
	var spec: DeckDuelSpec = board.get(&"_spec")
	var info: Dictionary = spec.tutorial
	if info.is_empty():
		_formal_table_shown = board.hand.table_button.is_visible_in_tree()
		return ""
	var step: StringName = info.get("step", &"")
	var where: String = "L%d %s#%d" % [info.get("lesson", 0), step, spec.get_instance_id()]
	var tutorial: HdDuelDeckTutorial = board.tutorial
	if step == DeckDuelTutorial.END:
		var start: Control = tutorial.get(&"_start")
		var again: Control = tutorial.get(&"_again")
		var scroll: Control = tutorial.get(&"_end_scroll")
		var screen: Rect2 = get_viewport().get_visible_rect()
		for button: Control in [start, again, scroll]:
			_end_buttons_seen = true
			assert_true(
				screen.encloses(button.get_global_rect()),
				"结束页按钮整个在窗口里（RC-304）：%s 不在 %s 内" % [button.get_global_rect(), screen]
			)
		if _replays_left > 0:
			_replays_left -= 1
			_round += 1
			await _click(_center(again))
		else:
			await _click(_center(start))
	elif step == DeckDuelTutorial.RESULT or spec.finished != 2:
		var result: Control = board.get(&"_result_button")
		await _click(_center(result))
	elif tutorial.waits_for_table():
		var table: Button = board.hand.table_button
		var shown: bool = (
			table.is_visible_in_tree()
			and get_viewport().get_visible_rect().encloses(table.get_global_rect())
		)
		assert_true(shown, where + "：第 10 课牌表按钮看得见（RC-309）")
		if shown:
			# 按第几遍记（第 10 课里等点牌表的询问不止一个）。
			_table_lessons[_replays_left] = true
		await _click(_center(table))
	elif step == DeckDuelTutorial.ASK:
		var item: Control = _pick(board)
		assert_not_null(item, where + "：没有能点的牌")
		if item == null:
			return where
		await _click(_center(item))
		_diag += (
			" 序号=%d 选中=%d 牌手活动=%s 确认钮=%s"
			% [
				board.hand.items.find(item),
				board.hand.selected,
				board.hand.active,
				board.hand.confirm_button.is_visible_in_tree(),
			]
		)
		await _settle(4)
		if board.waiting and board.hand.confirm_button.is_visible_in_tree():
			await _click(_center(board.hand.confirm_button))
	else:
		# 气泡、讲解条、猜错提示：点它本身继续（玩家看到“点击继续”就点这里）。
		var box: Control = tutorial.get(&"_explain")
		if not box.is_visible_in_tree():
			box = tutorial.get(&"_bubble")
		await _click(_center(box))
		_diag += (
			" 框=%s 引导层=%d 区=%s 牌桌区=%s 视口=%s"
			% [
				box.get_global_rect(),
				tutorial.mouse_filter,
				tutorial.get_global_rect(),
				board.get_global_rect(),
				get_viewport().get_visible_rect(),
			]
		)
	return where


## 从第 1 课起只用鼠标往下走，走到正式单挑的第一次询问为止；返回走过的步骤与是否到了正式单挑。
func _walk() -> Dictionary:
	var started: Array = _start()
	var service: CombatService = started[1]
	var battle_session: BattleSession = started[0]
	_keep = started
	var setup: DuelSetup = DuelSetup.new()
	setup.opponent_id = 1
	var runner: Callable = func() -> void: await service.run_duel(battle_session.ctx, setup)
	runner.call()
	var last: String = ""
	var seen: Dictionary = {}
	var stuck: int = 0
	var reached_formal: bool = false
	var started_at: int = Time.get_ticks_msec()
	var deadline: int = started_at + 240000 * (1 + _replays_left)
	# 每重练一遍多走一整套 11 课，帧数和时间上限按遍数放宽。
	for frame: int in MAX_FRAMES * (1 + _replays_left):
		if Time.get_ticks_msec() > deadline:
			break
		await get_tree().process_frame
		var view: Hd2dDuelView = _host.duel as Hd2dDuelView
		if view == null or view.deck == null:
			continue
		_check_bar(view.deck)
		var where: String = await _step(view)
		if where.is_empty():
			reached_formal = true
			break
		if where == "busy":
			continue
		seen[where.get_slice(" ", 0)] = true
		# 同一个询问（或同一次摊牌）连点多次画面不动就是卡住了。
		stuck = stuck + 1 if where == last else 0
		last = where
		if stuck > 40:
			var board: HdDuelDeckBoard = view.deck
			_diag += (
				" 暂停=%s 等发牌=%s 牌堆等=%s 牌堆忙=%s 等询问=%s 牌手=%s 视图暂停=%s"
				% [
					board.paused,
					board.deal_waiting,
					board.pool.waiting,
					board.pool.busy,
					board.waiting,
					board.hand.active,
					view.overlay.paused,
				]
			)
			break
	if not reached_formal:
		var view_end: Hd2dDuelView = _host.duel as Hd2dDuelView
		var end_board: HdDuelDeckBoard = view_end.deck if view_end != null else null
		_diag += (
			" 用时=%d毫秒 帧上限=%d"
			% [Time.get_ticks_msec() - started_at, MAX_FRAMES * (1 + _replays_left)]
		)
		if end_board != null:
			_diag += (
				" 结束时：等洗牌=%s 发牌中=%s 等询问=%s 牌堆忙=%s 牌堆等=%s 暂停=%s 跳过挂起=%s 引导=%s"
				% [
					end_board.deal_waiting,
					end_board.dealing,
					end_board.waiting,
					end_board.pool.busy,
					end_board.pool.waiting,
					end_board.paused,
					end_board.tutorial.get(&"_skip_pending"),
					_in_tutorial,
				]
			)
			var tweens: Array = end_board.pool.get(&"_tweens")
			var states: Array[String] = []
			for tween: Tween in tweens:
				states.append(
					"%s/%s" % [tween.is_valid(), tween.is_running()] if tween != null else "空"
				)
			_diag += (
				" 牌数=%d 收成摞=%s 速度=%s 补间=%s"
				% [
					end_board.pool.cards.size(),
					end_board.pool.get(&"_piled"),
					end_board.pool.get(&"_speed"),
					",".join(states),
				]
			)
	# 收尾：换掉上下文的服务，流程自建的战斗会话 owns() 转假，等着的询问不再重问。
	battle_session.ctx.services = null
	_host.clear()
	await get_tree().process_frame
	return {"formal": reached_formal, "seen": seen, "last": last.get_slice("#", 0)}


func _check_bar(board: HdDuelDeckBoard) -> void:
	var bar: Control = board.tutorial.get(&"_bar")
	if board.plate.visible and bar.visible and board.tutorial.visible and bar.modulate.a < 0.05:
		_bar_gave_way = true
	# RC-297（RC11 首遍、重练第 8 课各截到一帧）：结算卡一亮课名条就得让开，淡出途中的残影也算，
	# 一帧都不许叠；记下是哪一遍哪一课。
	var lesson: Dictionary = board.tutorial.info
	var covered: bool = board.plate.visible and bar.visible and bar.modulate.a > 0.05
	_covered_frames = _covered_frames + 1 if covered else 0
	if _covered_frames == 1 and not lesson.is_empty():
		(
			_covered
			. append(
				(
					"遍%d L%s %s 卡顶=%d 条底=%d 教学层可见=%s 条透明=%.2f"
					% [
						_round,
						lesson.get("lesson", "?"),
						lesson.get("step", ""),
						int(board.plate.get_global_rect().position.y),
						int(bar.get_global_rect().end.y),
						board.tutorial.visible,
						bar.modulate.a,
					]
				)
			)
		)


func test_whole_tutorial_walks_with_mouse_only() -> void:
	# 摊牌后不自动洗牌，只等鼠标点：正式单挑的 1 秒自动等待在 8 倍速下只剩 0.125 秒，服务器忙时先自动洗了，
	# 用例没点到，“deal”就没记上（#1584 复验）。自动等待由重练两条用例照常走。
	HdDuelDeckPool.auto_hold = 3600.0
	var walk: Dictionary = await _walk()
	var formal: bool = walk["formal"]
	assert_true(formal, "只用鼠标走完新手引导进正式单挑；卡在：%s；%s" % [walk["last"], _diag])
	var seen: Dictionary = walk["seen"]
	for lesson: int in range(1, 12):
		assert_true(seen.has("L%d" % lesson), "第 %d 课用鼠标点过" % lesson)
	assert_true(seen.has("L11deal"), "第 11 课的洗牌发牌用鼠标点过")
	assert_true(seen.has("deal"), "正式单挑开局的洗牌发牌用鼠标点过（结束页不挡牌堆）")
	assert_true(_bar_gave_way, "结算卡亮着时课名条淡出让位（RC-297）")
	assert_eq(_covered, [] as Array[String], "结算卡一亮课名条立刻让开，没有残影帧（RC-297）")
	assert_true(_end_buttons_seen, "走到结束页并核过按钮位置（RC-304）")
	assert_true(_formal_table_shown, "正式单挑开局发完牌，牌表按钮看得见（RC-309）")


## RC-309：结束页点“再练一次”重走，第 10 课牌表按钮仍在、能用鼠标点开；再进正式单挑也有牌表。
func _replay_walk(window: Vector2i) -> void:
	get_tree().root.size = window
	_replays_left = 1
	var walk: Dictionary = await _walk()
	var formal: bool = walk["formal"]
	assert_eq(_replays_left, 0, "结束页点过“再练一次”")
	assert_true(formal, "重练后只用鼠标走进正式单挑；卡在：%s；%s" % [walk["last"], _diag])
	assert_eq(_table_lessons.size(), 2, "首遍和重练的第 10 课都看得见牌表按钮并点开")
	assert_true(_formal_table_shown, "重练后进正式单挑，牌表按钮看得见")
	assert_eq(_covered, [] as Array[String], "结算卡亮着时课名条都让位（RC-297，含重练）")


func test_replay_keeps_table_button_1280() -> void:
	await _replay_walk(Vector2i(1280, 720))


func test_replay_keeps_table_button_1920() -> void:
	await _replay_walk(Vector2i(1920, 1080))


func test_skip_during_lesson_11_shuffle_with_mouse() -> void:
	_skip_on_deal = true
	# 摊牌后不自动洗牌：停在“整副牌摊开、等洗牌”再点“跳过教学”。原来 1 秒在 8 倍速下只剩 0.125 秒，负载高时会错过。
	HdDuelDeckPool.auto_hold = 3600.0
	var walk: Dictionary = await _walk()
	assert_true(_skip_clicked, "第 11 课洗牌时点到了“跳过教学”")
	var formal: bool = walk["formal"]
	assert_true(formal, "洗牌时点“跳过教学”进正式单挑；卡在：%s；%s" % [walk["last"], _diag])
