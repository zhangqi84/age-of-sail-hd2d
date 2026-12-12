# 需求：REQ-M13-INPUT   验收：无（RC-354 海战三处只能右键退出：再点停住行收起、提示里“关闭”可点、根菜单不可取消；画面不变）
# 主导 11-22 裁定：信号面板再点“信号”行收起；敌舰队名单右上提示的“关闭”可点（悬停变金）、再点“情报”行也关；
# 指令根菜单不可取消，右键只发拒绝音。每处用真实鼠标点击（经视口注入）验证。
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func after_each() -> void:
	get_tree().root.size = _window
	UiScale.configure(1.0, 100)


func test_click_held_signal_row_closes_signal_panel() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var unit: BattleUnit = combat.list_visible_units()[0]
	await _command(view, hud, unit, &"signal")
	var entries: Array[MenuOption] = []
	for index: int in 3:
		entries.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var menu: MenuSpec = MenuSpec.make(&"combat.signal", entries)
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.interaction.choose(menu))
	ask.call()
	await get_tree().process_frame
	assert_true(hud.signals.open, "信号面板打开")
	var row: Button = hud.buttons[CommandRules.ACTIONS.find(&"signal")]
	await _click(row.get_global_rect().get_center())
	assert_eq(answers.size(), 1, "再点“信号”行：作答")
	assert_true(answers[0].cancelled, "等同取消＝收起信号面板")
	assert_false(hud.signals.open)
	host.clear()
	await get_tree().process_frame


func test_fleet_list_closes_by_prompt_and_held_row() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var unit: BattleUnit = combat.list_visible_units()[0]
	await _command(view, hud, unit, &"information")
	var enemy: BattleSide = combat.list_information_fleets()[0]
	var entries: Array[MenuOption] = [MenuOption.make(enemy.index, TextRef.ui("common.yes"))]
	var menu: MenuSpec = MenuSpec.make(&"combat.information.fleets", entries)
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.interaction.choose(menu))
	ask.call()
	await get_tree().process_frame
	var panel: HdBattleFleetList = hud.fleet_list
	assert_true(panel.open)
	var hint: Label = panel.close_hint
	assert_eq(hint.text, "右键关闭", "可点区正好是提示最后一项")
	assert_eq(panel.prompt.text, "指向标出，点击看详情　　右键关闭", "提示字样不变")
	assert_true(panel.prompt.get_global_rect().encloses(hint.get_global_rect()), "位置不变：盖在原字上")
	assert_eq(hint.modulate.a, 0.0, "平时不显出（画面不变）")
	await _move(hint.get_global_rect().get_center())
	assert_eq(hint.modulate.a, 1.0, "悬停变金")
	await _click(hint.get_global_rect().get_center())
	assert_eq(answers.size(), 1, "点“关闭”：作答")
	assert_true(answers[0].cancelled, "等同右键关闭")
	assert_false(panel.open)
	ask.call()
	await get_tree().process_frame
	assert_true(panel.open, "再开一次")
	var row: Button = hud.buttons[CommandRules.ACTIONS.find(&"information")]
	await _click(row.get_global_rect().get_center())
	assert_eq(answers.size(), 2, "再点“情报”行：作答")
	assert_true(answers[1].cancelled, "等同关闭名单")
	host.clear()
	await get_tree().process_frame


func test_root_command_menu_refuses_cancel_with_reject_sound() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var sounds: Array[StringName] = []
	hud.ui_sound.connect(func(kind: StringName) -> void: sounds.append(kind))
	var spec: BattleInputSpec = _root_spec(combat.list_visible_units()[0])
	var done: Array[bool] = [false]
	var ask: Callable = func() -> void:
		await view.request_input(spec)
		done[0] = true
	ask.call()
	await get_tree().process_frame
	assert_true(hud.is_waiting(), "根菜单等作答")
	var rows: int = hud.buttons.size()
	assert_eq(rows, CommandRules.ACTIONS.size(), "根层只列八项，不加返回或取消行（画面不变）")
	await _click(hud.command_panel.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_false(done[0], "右键不退出根菜单")
	assert_true(hud.is_waiting(), "仍在等作答")
	assert_true(sounds.has(&"reject"), "右键发拒绝音")
	await BattleInput.press_action(self, hud, &"wait")
	await get_tree().process_frame
	host.clear()
	await get_tree().process_frame


func _root_spec(unit: BattleUnit) -> BattleInputSpec:
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = unit.id()
	for index: int in CommandRules.ACTIONS.size():
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), true))
	return spec


## 在根菜单选一项（信号、情报），流程随后会把该行停住、打开子面板。
func _command(view: Hd2dBattleView, hud: HdBattleHud, unit: BattleUnit, action: StringName) -> void:
	var spec: BattleInputSpec = _root_spec(unit)
	var done: Array[bool] = [false]
	var ask: Callable = func() -> void:
		await view.request_input(spec)
		done[0] = true
	ask.call()
	await get_tree().process_frame
	await BattleInput.press_action(self, hud, action)
	await get_tree().process_frame
	assert_true(done[0], "指令交回流程")


func _move(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame


func _click(point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await _move(point)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		var mask: MouseButtonMask = (
			MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		)
		event.button_mask = mask if pressed else 0
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
		await get_tree().process_frame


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
