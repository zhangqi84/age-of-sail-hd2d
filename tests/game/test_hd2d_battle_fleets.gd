# 需求：REQ-M13-INPUT   验收：无（A2 海战子层定稿帧 17，现代化界面改动：选舰队列表改底部舰队卡）
# 原版多支舰队时列提督名，选一支看面板。HD 皮肤下改成底部舰队卡：光标移上或点一下在地图上标出该舰队（实线亮圈），
# 再点或按确认才作答（值同原版：side.index），右键或取消＝取消；用户 11-16 定不画总耐久条。不取随机。
extends HdReleaseTest


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_list_hides_enemy_panel_until_closed() -> void:
	# RC-373：定稿帧 17 右侧只露地图，没有敌舰栏；指过敌船后再开名单也一样，关闭后恢复。
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var enemy: BattleSide = combat.list_information_fleets()[0]
	view._enemy_uid = enemy.units[0].id()
	view._push_hud()
	view.flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	assert_true(hud.enemy_panel.visible, "前提：指过敌船，敌舰栏在场")
	var menu: MenuSpec = MenuSpec.make(
		&"combat.information.fleets", [MenuOption.make(enemy.index, TextRef.ui("common.yes"))]
	)
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.interaction.choose(menu))
	ask.call()
	await get_tree().process_frame
	assert_true(hud.fleet_list.open, "名单打开")
	assert_false(hud.enemy_panel.visible, "名单打开期间没有敌舰栏")
	view._push_hud()
	assert_false(hud.enemy_panel.visible, "打开期间刷新状态也不冒出来")
	Input.parse_input_event(_key(KEY_ESCAPE))
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_true(hud.enemy_panel.visible, "关闭后恢复")
	host.clear()


func test_fleet_cards_mark_then_answer() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var seed: int = host.session.ctx.rng.main.seed_state
	var battle: BattleState = combat.get_battle_state()
	# 夹具只有一支敌舰队：再把玩家一方当第二张卡（画成友军），只验界面。
	var enemy: BattleSide = combat.list_information_fleets()[0]
	var mine: BattleSide = null
	for side: BattleSide in battle.sides:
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
	assert_true(panel.open and panel.visible, "底部舰队卡")
	assert_false(host.ui.active, "不弹通用列表")
	assert_eq(panel.cards.size(), 2)
	assert_false(hud.hint_strip.visible, "不用深底提示条压羊皮纸通栏")
	assert_eq(panel.prompt.text, "指向标出，点击看详情　　右键关闭", "提示写在通栏右上角，按设备给键位")
	var strip_box: Rect2 = panel.strip.get_global_rect()
	assert_true(strip_box.encloses(panel.prompt.get_global_rect()), "提示在通栏之内")
	assert_gt(panel.prompt.get_global_rect().get_center().x, strip_box.get_center().x, "靠右")
	Input.parse_input_event(_key(KEY_SHIFT))
	await get_tree().process_frame
	assert_true(panel.prompt.text.begins_with("←→"), "换键盘后改说法")
	var ships: Array[BattleUnit] = Hd2dBattleFleets.ships(combat, enemy)
	assert_gt(ships.size(), 0)
	assert_eq(view.grid.mark_at(ships[0].position, 2), 3, "首张选中：地图上标出该舰队")
	var data: Dictionary = Hd2dBattleFleets.entry(view, combat, enemy)
	assert_eq(str(data["side"]), "敌方")
	assert_eq(str(data["count"]), "%d 艘" % ships.size())
	assert_false(data.has("durability"), "不画总耐久条")
	assert_eq(str(Hd2dBattleFleets.entry(view, combat, mine)["side"]), "友军")
	# 键盘走一遍“标出再作答”；鼠标是悬停即标出、单击看详情（RC-406，用例见 test_rc406_fleet_prompt）。
	Input.parse_input_event(_key(KEY_RIGHT))
	await get_tree().process_frame
	assert_eq(answers.size(), 0, "换到另一张：只选中、标出")
	assert_eq(view.grid.mark_at(ships[0].position, 2), 0, "换选后旧标记清掉")
	Input.parse_input_event(_key(KEY_ENTER))
	await get_tree().process_frame
	assert_eq(answers.size(), 1, "确认：作答")
	assert_eq(answers[0].value, mine.index, "作答值同原版（side.index）")
	assert_false(panel.visible)
	ask.call()
	await get_tree().process_frame
	Input.parse_input_event(_key(KEY_ESCAPE))
	await get_tree().process_frame
	assert_eq(answers.size(), 2)
	assert_true(answers[1].cancelled, "取消键关闭名单")
	assert_eq(view.grid.mark_at(ships[0].position, 2), 0, "关闭后不留标记")
	assert_eq(host.session.ctx.rng.main.seed_state, seed, "不取随机")
	host.clear()
	await get_tree().process_frame


## 艘数按舰队在场的全部船计：视窗外的也算；沉没与已离脱（orders 0x40）的不算。
func test_ship_count_includes_ships_outside_viewport() -> void:
	var battle: BattleState = BattleState.new()
	battle.viewport.position = Vector2i(0, 0)
	var side: BattleSide = battle.sides[1]
	for spot: Array in [
		[Vector2i(3, 3), 80, 0],
		[Vector2i(45, 40), 70, 0],
		[Vector2i(4, 4), 0, 0],
		[Vector2i(5, 5), 60, 0x40]
	]:
		var unit: BattleUnit = BattleUnit.new()
		unit.side = side.index
		unit.position = spot[0]
		unit.durability = spot[1]
		unit.orders = spot[2]
		side.units.append(unit)
	var outside: Vector2i = side.units[1].position
	assert_false(battle.viewport.has_point(outside), "第 2 艘在视窗外")
	var ships: Array[BattleUnit] = Hd2dBattleFleets.ships(null, side)
	assert_eq(ships.size(), 2, "视窗内外各一艘；沉没、离脱不计")
	assert_true(ships.has(side.units[1]), "视窗外的船也计入")


## 船全沉／全撤出的舰队：照原版仍列出，卡片压暗、写“0 艘”，仍可选中作答；地图上不画圈。
func test_empty_fleet_card_dimmed_but_answerable() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var enemy: BattleSide = combat.list_information_fleets()[0]
	var cells: Array[Vector2i] = []
	for unit: BattleUnit in enemy.units:
		cells.append(unit.position)
		unit.durability = 0
	var data: Dictionary = Hd2dBattleFleets.entry(view, combat, enemy)
	assert_eq(str(data["count"]), "0 艘")
	var flag: Variant = data["empty"]
	var empty: bool = false
	if flag is bool:
		empty = flag
	assert_true(empty, "全沉：压暗")
	var mine: BattleSide = null
	for side: BattleSide in combat.get_battle_state().sides:
		if side.is_player:
			mine = side
	var menu: MenuSpec = (
		MenuSpec
		. make(
			&"combat.information.fleets",
			(
				[
					MenuOption.make(enemy.index, TextRef.ui("common.yes")),
					MenuOption.make(mine.index, TextRef.ui("common.yes")),
				]
				as Array[MenuOption]
			)
		)
	)
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.interaction.choose(menu))
	ask.call()
	await get_tree().process_frame
	var panel: HdBattleFleetList = hud.fleet_list
	var line: Control = panel.cards[0].get_child(0) as Control
	assert_eq(line.modulate, HdBattleItems.TEXT_DISABLED, "空舰队卡压暗（同道具灰行）")
	assert_eq((panel.cards[1].get_child(0) as Control).modulate, Color.WHITE)
	for cell: Vector2i in cells:
		assert_eq(view.grid.mark_at(cell, 2), 0, "没有船可圈：不画圈")
	await RealInput.press(self, panel.cards[0])
	await get_tree().process_frame
	assert_eq(answers.size(), 1, "仍可作答")
	assert_eq(answers[0].value, enemy.index, "作答路径同原版")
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
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	host.speed = 1.0
	var message: GameEvent = GameEvent.new()
	message.type = &"combat.started"
	host.on_event(message)
	return host
