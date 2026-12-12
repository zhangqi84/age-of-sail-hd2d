# 需求：REQ-M13-INPUT   验收：无（A2 海战子层定稿帧 11、12，现代化界面改动：撤退问句改船旁气泡、离场演出）
# 帧 11：点“撤退”后原版问句在船旁气泡里答，默认“否”，指令菜单停在“撤退”行；作答值照旧（是 1、否 0）。
# 帧 12：答“是”后船淡出驶离、左上横幅“N号舰 撤出战场”，可点击跳过；撤出的船不再画在海面上、不计入我方船数。
extends HdReleaseTest


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_retreat_asks_in_bubble_and_ship_sails_off() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var battle: BattleState = combat.get_battle_state()
	var unit: BattleUnit = _player_unit(combat, battle)
	await view.drain_events()
	view.flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	var own: int = hud.state.own_ships
	# 答“否”：键盘取消键；流程拿到 0，船留在原处。
	await _choose_retreat(view, hud, unit)
	var question: TextRef = CombatText.message(776)
	var answers: Array[Choice] = []
	var confirm: Callable = func() -> void: answers.append(await host.interaction.confirm(question))
	confirm.call()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(hud.retreat.asking, "撤退问句在船旁气泡里答")
	assert_true(hud.retreat.bubble.visible)
	assert_false(host.ui.active, "不弹通用确认框")
	assert_true(hud.retreat.no_button.has_focus(), "默认焦点在“否”")
	var bubble: Rect2 = hud.retreat.bubble.get_global_rect()
	assert_false(bubble.intersects(Hd2dBattleRetreat.ship_box(view, unit.id())), "气泡不压撤退的船")
	assert_not_null(hud.state.menu, "指令菜单仍在")
	assert_false(hud.is_waiting(), "指令菜单停在“撤退”行，不再接键")
	Input.parse_input_event(_key(KEY_ESCAPE))
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 0, "取消键答“否”")
	assert_false(hud.retreat.bubble.visible)
	assert_true(view.unit_layer.has_unit(unit.id()))
	# 答“是”：船淡出驶离，横幅写舰号；点击跳过后演出结束，船从海面上移走。
	await _choose_retreat(view, hud, unit)
	confirm.call()
	await get_tree().process_frame
	assert_true(hud.retreat.asking)
	await RealInput.press(self, hud.retreat.yes_button)
	await get_tree().process_frame
	assert_eq(answers.size(), 2)
	assert_eq(answers[1].value, 1, "“是”照旧答 1")
	CommandRules.leave(battle, unit)
	view.refresh()
	view.flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	assert_true(hud.retreat.banner.visible, "撤出横幅")
	assert_eq(view.grid.cursor, Vector2i(-1, -1), "船驶离后原格不留光标")
	assert_not_null(hud.state.menu, "离场演出时指令菜单仍在（定稿帧 12）")
	assert_false(hud.is_waiting(), "演出时菜单不接键")
	assert_eq(hud.retreat.banner_title.text, "%d号舰 撤出战场" % (unit.ordinal + 1))
	assert_true(view.unit_layer.has_unit(unit.id()), "演出放完前船还在画面上")
	assert_eq(hud.state.own_ships, own - 1, "撤出的船不计入我方船数")
	assert_false(unit in combat.list_visible_units(), "撤出的船不再列为可见")
	Input.parse_input_event(_click())
	# RC-471：按下后必须松开，否则 Input 的左键一直按着，污染同分片后面的鼠标用例（UiScale 认为指针按着）。
	var release: InputEventMouseButton = _click()
	release.pressed = false
	Input.parse_input_event(release)
	await view.drain_events()
	assert_false(view.unit_layer.has_unit(unit.id()), "跳过后船已驶离")
	assert_false(hud.retreat.banner.visible, "横幅收起")
	host.clear()
	await get_tree().process_frame


func test_other_confirms_use_the_common_box() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	assert_null(await view.confirm_here(CombatText.message(775)), "不是撤退的确认交通用确认框")
	host.clear()
	await get_tree().process_frame


## 船在画面四边与四角：气泡整块在画面内、不压船身，尖贴在靠船一侧。
func test_bubble_stays_on_screen_and_clear_of_ship() -> void:
	var layer: HdBattleRetreat = HdBattleRetreat.new()
	add_child_autofree(layer)
	await get_tree().process_frame
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(1920, 1080))
	var empty: Array[Rect2] = []
	for ship: Vector2 in [
		Vector2(60, 540),
		Vector2(1860, 540),
		Vector2(960, 60),
		Vector2(960, 1020),
		Vector2(60, 60),
		Vector2(1860, 1020),
	]:
		var box: Rect2 = Rect2(ship - Vector2(60, 110), Vector2(120, 150))
		layer.ask(ship, box, empty, empty, Vector2.LEFT, "真的要撤退吗？", "是", "否")
		var bubble: Rect2 = Rect2(layer.bubble.position, layer.bubble.size)
		assert_true(screen.encloses(bubble), "气泡不出屏：船在 %s" % ship)
		assert_false(bubble.intersects(box), "气泡不压船：船在 %s" % ship)
		layer.close_ask()


## 右侧压到别的船、左侧空着：气泡换到左侧。
func test_bubble_avoids_neighbour_ships() -> void:
	var layer: HdBattleRetreat = HdBattleRetreat.new()
	add_child_autofree(layer)
	await get_tree().process_frame
	var ship: Vector2 = Vector2(960, 540)
	var box: Rect2 = Rect2(ship - Vector2(60, 110), Vector2(120, 150))
	var neighbour: Array[Rect2] = [Rect2(Vector2(1100, 380), Vector2(200, 200))]
	var none: Array[Rect2] = []
	layer.ask(ship, box, neighbour, none, Vector2.LEFT, "真的要撤退吗？", "是", "否")
	assert_eq(layer.placement, 1, "右侧有船，放到左侧")
	assert_false(Rect2(layer.bubble.position, layer.bubble.size).intersects(neighbour[0]))
	layer.close_ask()


## 上方是顶栏：气泡不压界面面板。
func test_bubble_avoids_hud_panels() -> void:
	var layer: HdBattleRetreat = HdBattleRetreat.new()
	add_child_autofree(layer)
	await get_tree().process_frame
	var ship: Vector2 = Vector2(400, 300)
	var box: Rect2 = Rect2(ship - Vector2(60, 110), Vector2(120, 150))
	var neighbour: Array[Rect2] = [Rect2(Vector2(500, 150), Vector2(200, 200))]
	var bar: Array[Rect2] = [Rect2(0, 0, 1920, 56)]
	layer.ask(ship, box, neighbour, bar, Vector2.LEFT, "真的要撤退吗？", "是", "否")
	assert_false(Rect2(layer.bubble.position, layer.bubble.size).intersects(bar[0]), "不压顶栏")
	layer.close_ask()


func test_exit_step_points_off_the_nearest_edge() -> void:
	assert_eq(Hd2dBattleRetreat.exit_step(Vector2i(0, 20)), Vector2i(-1, 0))
	assert_eq(Hd2dBattleRetreat.exit_step(Vector2i(BattleMap.WIDTH - 1, 20)), Vector2i(1, 0))
	assert_eq(Hd2dBattleRetreat.exit_step(Vector2i(20, 0)), Vector2i(0, -1))
	assert_eq(Hd2dBattleRetreat.exit_step(Vector2i(20, BattleMap.HEIGHT - 1)), Vector2i(0, 1))


## 玩家的船挪到战场左缘、视窗贴左缘，撤退可用。
func _player_unit(combat: CombatService, battle: BattleState) -> BattleUnit:
	var unit: BattleUnit = null
	for side: BattleSide in battle.sides:
		if side.is_player:
			unit = side.units[0]
	battle.viewport = Rect2i(0, 10, 13, 12)
	unit.position = Vector2i(0, 15)
	assert_true(combat.list_visible_units().has(unit))
	return unit


func _choose_retreat(view: Hd2dBattleView, hud: HdBattleHud, unit: BattleUnit) -> void:
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = unit.id()
	for index: int in CommandRules.ACTIONS.size():
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), true))
	var done: Array[bool] = [false]
	var ask: Callable = func() -> void:
		await view.request_input(spec)
		done[0] = true
	ask.call()
	await get_tree().process_frame
	await BattleInput.press_action(self, hud, &"retreat")
	await get_tree().process_frame
	assert_true(done[0], "撤退指令交回流程")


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


func _click() -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2(960, 540)
	return event
