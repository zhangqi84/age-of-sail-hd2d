# 需求：REQ-M13-INPUT   验收：无（A2 海战子层定稿帧 08，现代化界面改动：个别下令改指令面板原位的“命令·N号舰”面板）
# 选船后的三行开关菜单在 HD 皮肤下改成原位面板：切换先记在界面草稿；“完成”按原版逐项作答提交（对象锁定的
# 选敌由草稿自动作答），“返回”整份丢弃、流程只收到一次取消、规则状态与随机序列都不动（DEC-MODERNIZE，主导 11-16）。
extends HdReleaseTest


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_back_discards_draft_and_rules_untouched() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var unit: BattleUnit = _mine(combat)
	var enemy: BattleUnit = _theirs(combat)
	unit.orders &= ~0x92
	unit.target_uid = -1
	var before: Dictionary = _fields(unit)
	var seed: int = host.session.ctx.rng.main.seed_state
	var answers: Array[Choice] = await _open(host, view, unit)
	var panel: HdBattleOrders = hud.orders
	assert_true(panel.open and panel.panel.visible, "原位下令面板")
	assert_false(host.ui.active, "不弹通用菜单")
	assert_false(hud.command_panel.visible, "面板开着时指令面板收起")
	assert_eq(panel.title.text, "命令·%d号舰" % (unit.ordinal + 1))
	assert_eq(panel.done_button.text, "完成")
	assert_eq(panel.back_button.text, "返回")
	await RealInput.move(get_tree(), get_viewport(), panel.rows[1].get_global_rect().get_center())
	assert_true(panel.rows[1].has_focus(), "鼠标移到第二行时同步切换命令焦点")
	assert_true(answers.is_empty(), "悬停不执行命令")
	# 改三项：策略、战术、对象（对象锁定要在地图上选敌船）。
	await RealInput.press(self, panel.rows[0])
	await get_tree().process_frame
	await RealInput.press(self, panel.rows[1])
	await get_tree().process_frame
	await RealInput.press(self, panel.rows[2])
	await get_tree().process_frame
	await BattleInput.click_cell(self, view, enemy.position)
	await get_tree().process_frame
	assert_eq(view._orders.draft.orders & 0x92, 0x92, "草稿三项都改了")
	assert_eq(answers.size(), 0, "改动只在草稿里，流程还没收到作答")
	assert_eq(_fields(unit), before, "规则状态未动")
	await RealInput.press(self, panel.back_button)
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled, "返回：流程只收到一次取消")
	assert_eq(_fields(unit), before, "返回后规则状态与进入前逐字段相等")
	assert_eq(host.session.ctx.rng.main.seed_state, seed, "随机序列未前进")
	assert_false(panel.panel.visible)
	host.clear()
	await get_tree().process_frame


func test_done_commits_draft_through_flow_in_original_order() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var battle: BattleState = combat.get_battle_state()
	var unit: BattleUnit = _mine(combat)
	var enemy: BattleUnit = _theirs(combat)
	unit.orders &= ~0x92
	unit.target_uid = -1
	var seed: int = host.session.ctx.rng.main.seed_state
	var ship: MapPickSpec = MapPickSpec.new()
	ship.id = &"combat.orders.ship"
	view._orders.note_pick(ship, Choice.answer(unit.id()))
	# 照 PlayerOrderFlow.individual 的循环：每次作答切换一行，对象切上锁定再选敌船，取消退出。
	var log: Array[int] = []
	var finished: Array[bool] = [false]
	var flow: Callable = func() -> void:
		while true:
			var menu: MenuSpec = MenuSpec.make(
				&"combat.orders", PlayerOrderFlow.order_entries(battle, unit)
			)
			var choice: Choice = await host.interaction.choose(menu)
			if choice.cancelled:
				break
			log.append(choice.value)
			CommandRules.order_toggle(unit, choice.value)
			if choice.value == 2 and (unit.orders & 0x80):
				var pick: MapPickSpec = MapPickSpec.new()
				pick.id = &"combat.orders.target"
				pick.options.append(MenuOption.make(enemy.id(), TextRef.ui("common.yes")))
				var target: Choice = await host.interaction.pick_on_map(pick)
				unit.target_uid = target.value if not target.cancelled else -1
		finished[0] = true
	flow.call()
	await get_tree().process_frame
	var panel: HdBattleOrders = hud.orders
	await RealInput.press(self, panel.rows[1])
	await get_tree().process_frame
	await RealInput.press(self, panel.rows[2])
	await get_tree().process_frame
	await BattleInput.click_cell(self, view, enemy.position)
	await get_tree().process_frame
	assert_eq(log.size(), 0, "完成前流程没收到作答")
	await RealInput.press(self, panel.done_button)
	for frame: int in 30:
		if finished[0]:
			break
		await get_tree().process_frame
	assert_true(finished[0])
	assert_eq(log, [1, 2] as Array[int], "完成：按行序逐项提交改了的两行")
	assert_eq(unit.orders & 0x90, 0x90, "战术、对象已生效")
	assert_eq(unit.target_uid, enemy.id(), "对象锁定由草稿选好的敌船自动作答")
	assert_eq(host.session.ctx.rng.main.seed_state, seed, "下令不取随机")
	assert_false(panel.panel.visible)
	host.clear()
	await get_tree().process_frame


func test_commits_cover_target_changes() -> void:
	var origin: BattleUnit = BattleUnit.new()
	var wanted: BattleUnit = BattleUnit.new()
	wanted.orders = 0x12
	assert_eq(Hd2dBattleOrders.commits(origin, wanted), [0, 1] as Array[int])
	origin.orders = 0x80
	origin.target_uid = 5
	wanted.orders = 0x80
	wanted.target_uid = 7
	assert_eq(Hd2dBattleOrders.commits(origin, wanted), [2, 2] as Array[int], "换目标：先切掉再切上")
	wanted.orders = 0
	assert_eq(Hd2dBattleOrders.commits(origin, wanted), [2] as Array[int], "取消锁定")


## 打开面板：记下选的船，问一次下令菜单（不等作答），返回作答收集表。
func _open(host: CombatViewHost, view: Hd2dBattleView, unit: BattleUnit) -> Array[Choice]:
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.orders.ship"
	view._orders.note_pick(pick, Choice.answer(unit.id()))
	var battle: BattleState = (host.session.ctx.services.combat as CombatService).get_battle_state()
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void:
		var menu: MenuSpec = MenuSpec.make(
			&"combat.orders", PlayerOrderFlow.order_entries(battle, unit)
		)
		answers.append(await host.interaction.choose(menu))
	ask.call()
	await get_tree().process_frame
	return answers


func _mine(combat: CombatService) -> BattleUnit:
	for unit: BattleUnit in combat.list_visible_units():
		if combat.is_player_camp_unit(unit):
			return unit
	return null


func _theirs(combat: CombatService) -> BattleUnit:
	for unit: BattleUnit in combat.list_visible_units():
		if not combat.is_player_camp_unit(unit):
			return unit
	return null


func _fields(unit: BattleUnit) -> Dictionary:
	return {
		"orders": unit.orders,
		"target_uid": unit.target_uid,
		"position": unit.position,
		"direction": unit.direction,
		"crew": unit.crew,
		"durability": unit.durability,
	}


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
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	host.speed = 1.0
	var message: GameEvent = GameEvent.new()
	message.type = &"combat.started"
	host.on_event(message)
	return host


func _key(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event
