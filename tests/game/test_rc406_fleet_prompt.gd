# 需求：REQ-M13-INPUT   验收：无（RC-406：海战舰队卡鼠标提示与行为不符，主导 11-26 定改提示不改行为）
# 舰队卡鼠标悬停即标出、单击看详情（桌面的自然用法）；提示按最近输入设备给：鼠标写“指向标出，点击看详情”，
# 键盘、手柄保持“选舰队、确认看详情”。全程真实输入、发布配置。
extends HdReleaseTest


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_hover_marks_click_answers_and_prompt_follows_device() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	# 夹具只有一支敌舰队：再把玩家一方当第二张卡，只验界面。
	var enemy: BattleSide = combat.list_information_fleets()[0]
	var mine: BattleSide = null
	for side: BattleSide in combat.get_battle_state().sides:
		if side.is_player:
			mine = side
	var entries: Array[MenuOption] = [
		MenuOption.make(enemy.index, TextRef.ui("common.yes")),
		MenuOption.make(mine.index, TextRef.ui("common.yes")),
	]
	var menu: MenuSpec = MenuSpec.make(&"combat.information.fleets", entries)
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.interaction.choose(menu))
	ask.call()
	await get_tree().process_frame
	var panel: HdBattleFleetList = hud.fleet_list
	assert_eq(panel.cards.size(), 2)
	var ships: Array[BattleUnit] = Hd2dBattleFleets.ships(combat, enemy)
	assert_gt(ships.size(), 0)
	# 键盘：提示保持“选舰队、确认看详情”。
	Input.parse_input_event(_key(KEY_SHIFT))
	await get_tree().process_frame
	assert_eq(panel.prompt.text, "←→ 选舰队　　Enter 看详情　　Esc 关闭", "键盘提示不变")
	# 鼠标指向另一张：只标出、不作答，提示换成鼠标说法。
	await move(panel.cards[1].get_global_rect().get_center())
	assert_eq(panel.prompt.text, "指向标出，点击看详情　　右键关闭", "鼠标提示照实写")
	assert_eq(answers.size(), 0, "悬停不作答")
	assert_eq(view.grid.mark_at(ships[0].position, 2), 0, "悬停换选：旧舰队标记清掉")
	# 单击：看详情（作答值同原版 side.index）。
	await RealInput.press(self, panel.cards[1])
	await get_tree().process_frame
	assert_eq(answers.size(), 1, "单击即看详情")
	if answers.size() == 1:
		assert_eq(answers[0].value, mine.index)
	assert_false(panel.visible)
	host.clear()
	await get_tree().process_frame


func _key(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event


func _combat_host() -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, ArtResolver.new())
	host.speed = 1.0
	var message: GameEvent = GameEvent.new()
	message.type = &"combat.started"
	host.on_event(message)
	return host
