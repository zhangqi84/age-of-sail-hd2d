# 验收：无（RC-385：海上被袭对白、三选在屏上时点“返回标题画面”→“是”，退层替玩家选了交战，进了海战）
# 遭遇一开始（战前对白、三选、撤离、投降、我方开战、交涉敌意句）到战后结算，“返回标题”都灰掉；
# RC-393：不开战的敌意句（埋伏、“浑蛋”）与主动开战问句也灰掉。
# 已经答“是”、正在逐层退回时遇到来袭，停手，不翻对白、不替玩家选。结束后恢复可用。
extends GutTest


class MemoryPlatform:
	extends DesktopPlatformServices
	var backend: MemorySaveBackend = MemorySaveBackend.new()

	func storage() -> SaveBackend:
		return backend


var _main: GameMain
var _leave: LeaveGame
var _events: Array[StringName] = []
var _done: bool = false
var _size: Vector2i


func before_each() -> void:
	_size = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	_events.clear()
	_done = false
	_main = GameMain.new()
	_main.views = ViewSet.new()
	_main.content_directory = CityFixture.package()
	_main.injected_data = GameData.load_from(_main.content_directory)
	_main.platform = MemoryPlatform.new()
	# 生产流程停在标题；下面自建会话，界面用生产的 interaction，遭遇时没有别的流程在等输入（同海上 tick 里来袭）。
	_main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(_main)
	await wait_process_frames(6)
	var session: GameSession = GameSession.new(
		_main.injected_data, _main.interaction, EventBus.new()
	)
	session.adopt(GameState.from_dict(_main.injected_data.initial_state()))
	session.phase = GameFlow.Phase.SEA
	_main.session = session
	_main.presentation.attach_session(session)
	_leave = _main.presentation.leave_game
	session.events.emitted.connect(func(event: GameEvent) -> void: _events.append(event.type))


func after_each() -> void:
	if is_instance_valid(_main):
		await _main.prepare_shutdown()
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)


func _enemy() -> Fleet:
	var state: GameState = _main.session.ctx.state
	state.calendar.tick = 20
	state.person(state.player.hero_id).luck = 200
	var player: Fleet = state.player_fleet()
	player.world_x = 40
	player.world_y = 40
	var enemy: Fleet = Fleet.from_dict(player.to_dict())
	enemy.uid = state.alloc_uid()
	enemy.slot = 15
	enemy.admiral_id = 1
	enemy.world_x = 41
	enemy.status_condition_0 = true
	for row: FleetShip in enemy.ships:
		var ship: Ship = Ship.from_dict(state.ship(row.ship_uid).to_dict())
		ship.uid = state.alloc_uid()
		ship.slot = 35 + enemy.ships.find(row)
		state.ships.append(ship)
		row.uid = state.alloc_uid()
		row.ship_uid = ship.uid
	state.fleets.append(enemy)
	var person: Person = state.person(1)
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = enemy.uid
	person.raw_fleet_index = enemy.slot
	person.nation_id = 1
	return enemy


func _fight(enemy: Fleet, ambush: bool) -> void:
	var ctx: FlowContext = _main.session.ctx
	var player: Fleet = ctx.state.player_fleet()
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = enemy.uid if ambush else player.uid
	setup.defender_fleet_uid = player.uid if ambush else enemy.uid
	setup.terrain_samples.resize(36)
	var run: Callable = func() -> void:
		await (ctx.services.combat as CombatService).run_battle(ctx, setup)
		_done = true
	run.call()


func _wait(ready: Callable) -> bool:
	for frame: int in 240:
		await get_tree().process_frame
		var hit: bool = ready.call()
		if hit:
			return true
	return false


func _wait_text() -> bool:
	return await _wait(func() -> bool: return _main.text_box.active)


func _wait_menu() -> bool:
	return await _wait(
		func() -> bool: return _main.ui.active and _main.ui.menu_id == &"combat.encounter"
	)


func _locked(words: String) -> void:
	var state: Dictionary = _leave.state()
	var allowed: bool = state["title_allowed"]
	assert_false(allowed, words + "：返回标题灰掉")
	var quit_allowed: bool = state["quit_allowed"]
	assert_true(quit_allowed, words + "：退出游戏照常")


## 问句在遭遇前就开着、现在答“是”：不翻、不选、不进海战。
func _answer_yes() -> void:
	_leave.ask_title()
	await wait_process_frames(6)
	await RealInput.click_control(get_tree(), _main.presentation.quit_prompt.yes_button())
	await wait_process_frames(60)
	assert_does_not_have(_events, &"combat.started", "没有替玩家进海战")


func test_ambush_line_and_choice_are_locked_and_never_answered() -> void:
	_fight(_enemy(), true)
	assert_true(await _wait_text(), "出被袭开场白")
	_locked("被袭开场白")
	await _answer_yes()
	assert_true(_main.text_box.active, "开场白还在屏上")
	# 第一下把没打完的字显示完，再一下才翻过去。
	for page: int in 6:
		if _main.ui.active:
			break
		_main.text_box.advance()
		await wait_process_frames(20)
	assert_true(await _wait_menu(), "出三选")
	_locked("被袭三选")
	await _answer_yes()
	assert_eq(_main.ui.menu_id, &"combat.encounter", "三选还在等玩家")
	assert_true(_main.ui.active)
	_main.ui.submit(Choice.answer(1))
	assert_true(await _wait_text(), "撤离结果")
	_locked("撤离结果对白")
	for page: int in 6:
		if _done:
			break
		_main.text_box.advance()
		await wait_process_frames(20)
	assert_true(_done, "撤离成功收尾")
	assert_does_not_have(_events, &"combat.started")
	var state: Dictionary = _leave.state()
	var allowed: bool = state["title_allowed"]
	assert_true(allowed, "结束后恢复可用")


func test_own_attack_dialogue_is_locked() -> void:
	_fight(_enemy(), false)
	assert_true(await _wait_text(), "开战前对白")
	_locked("我方开战对白")
	await _answer_yes()
	assert_true(_main.text_box.active, "对白没被翻掉")


func test_ambush_during_unwind_stops_it() -> void:
	var enemy: Fleet = _enemy()
	_leave.start_return()
	_fight(enemy, true)
	await wait_process_frames(90)
	assert_does_not_have(_events, &"combat.started", "退层途中来袭，不替玩家进海战")
	assert_true(_main.text_box.active, "开场白留给玩家")
	assert_eq(_main.interaction._queued_step_action, &"", "没用上的排队命令已清")


func test_hostile_negotiation_line_is_locked() -> void:
	var enemy: Fleet = _enemy()
	var ctx: FlowContext = _main.session.ctx
	enemy.objective = 11
	assert_eq(SeaScoutRules.negotiate_mode(ctx.state, enemy), SeaScoutRules.HOSTILE)
	var run: Callable = func() -> void:
		await SeaNegotiateFlow.talk(ctx, enemy)
		_done = true
	run.call()
	assert_true(await _wait_text(), "敌意句")
	_locked("交涉敌意句")
	await _answer_yes()
	assert_true(_main.text_box.active, "敌意句没被翻掉")


## RC-393：不开战的两句敌意句（3 埋伏、4“浑蛋，知道我是谁吗！”）也灰掉，说完恢复。
func test_rc393_non_battle_hostile_lines_are_locked() -> void:
	var ctx: FlowContext = _main.session.ctx
	var enemy: Fleet = _enemy()
	for mode: int in [3, 4]:
		_done = false
		enemy.objective = mode
		var run: Callable = func() -> void:
			await SeaNegotiateFlow.talk(ctx, enemy)
			_done = true
		run.call()
		assert_true(await _wait_text(), "敌意句 %d" % mode)
		_locked("交涉敌意句 %d" % mode)
		for page: int in 6:
			if _done:
				break
			_main.text_box.advance()
			await wait_process_frames(20)
		assert_true(_done, "敌意句 %d 说完收尾" % mode)
		var state: Dictionary = _leave.state()
		var allowed: bool = state["title_allowed"]
		assert_true(allowed, "敌意句 %d 说完恢复可用" % mode)
	assert_does_not_have(_events, &"combat.started", "这两句不开战")


## RC-393：主动开战“向某某开战吗？”问句期间灰掉；答“否”后恢复。
func test_rc393_own_attack_confirm_is_locked() -> void:
	var ctx: FlowContext = _main.session.ctx
	var enemy: Fleet = _enemy()
	var run: Callable = func() -> void:
		await SeaAttackFlow.engage(ctx, enemy)
		_done = true
	run.call()
	var info: bool = await _wait(
		func() -> bool: return _main.ui.active and _main.ui.menu_id == &"sea.attack.person"
	)
	assert_true(info, "先出人物窗")
	var state: Dictionary = _leave.state()
	var open: bool = state["title_allowed"]
	assert_true(open, "人物窗时还没问开战")
	_main.ui.submit(Choice.answer(0))
	var combat: CombatService = ctx.services.combat as CombatService
	var asked: bool = await _wait(func() -> bool: return _main.ui.active and combat.about_to_fight)
	assert_true(asked, "出开战问句")
	_locked("主动开战问句")
	_main.ui.submit(Choice.answer(0))
	assert_true(await _wait(func() -> bool: return _done), "答否收尾")
	assert_does_not_have(_events, &"combat.started", "答否不开战")
	state = _leave.state()
	var allowed: bool = state["title_allowed"]
	assert_true(allowed, "答否后恢复可用")
