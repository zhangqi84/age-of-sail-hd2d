# 需求：REQ-M13-INPUT   验收：无（A2 海战子层定稿帧 06，现代化界面改动：信号菜单改底部分段钮面板）
# 信号菜单在 HD 皮肤下不弹通用菜单，改成底部面板三组分段钮；点另一项＝切换那一组（作答组号，同原版），
# 点当前项不作答；取消键收起（作答取消）；每切一组出“已下达信号：X”短讯；指令菜单停在“信号”行、不接键。
extends HdReleaseTest


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_signal_panel_toggles_groups_and_closes_on_cancel() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	await view.drain_events()
	var unit: BattleUnit = combat.list_visible_units()[0]
	# 撤离关、集结、守势。
	unit.orders = (unit.orders & ~0x0d) | 4
	await _choose_signal(view, hud, unit)
	var answers: Array[Choice] = []
	var ask: Callable = func() -> void: answers.append(await host.interaction.choose(_menu()))
	ask.call()
	await get_tree().process_frame
	var panel: HdBattleSignals = hud.signals
	assert_true(panel.open and panel.panel.visible, "底部信号面板")
	assert_false(host.ui.active, "不弹通用菜单")
	assert_eq(panel.state, [false, true, false] as Array[bool], "三组当前状态取自下令的船")
	assert_not_null(hud.state.menu, "指令菜单仍在")
	assert_false(hud.is_waiting(), "指令菜单停在“信号”行，不接键")
	var texts: Array[String] = Hd2dBattleSignals.texts(view)
	assert_eq(panel.buttons[2].text, UiSkinHd.tighten(texts[6]), "队形组第一项是原版“集结”")
	assert_eq(panel.note.text, "对全舰队生效")
	await RealInput.press(self, panel.buttons[2])
	await get_tree().process_frame
	assert_eq(answers.size(), 0, "点当前项不作答")
	await RealInput.press(self, panel.buttons[4])
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 2, "点“攻势”＝切换姿态组（作答 2，同原版）")
	assert_true(panel.toast.visible)
	assert_eq(panel.toast.text, Hd2dBattleSignals.issued(view, 2, true), "短讯写切换后的姿态")
	assert_true(panel.toast.text.begins_with("已下达信号："))
	# 流程切换后再问：面板仍开着，状态刷新；取消键收起。
	CommandRules.signal_toggle(unit, 2)
	ask.call()
	await get_tree().process_frame
	assert_eq(panel.state, [false, true, true] as Array[bool])
	Input.parse_input_event(_key(KEY_ESCAPE))
	await get_tree().process_frame
	assert_eq(answers.size(), 2)
	assert_true(answers[1].cancelled, "取消键收起＝退出信号菜单")
	assert_false(panel.panel.visible)
	view.flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	assert_null(hud.state.menu, "收起后指令菜单交还流程")
	host.clear()
	await get_tree().process_frame


func test_retreat_signal_toast_and_other_menus() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	assert_eq(Hd2dBattleSignals.issued(view, 0, false), "已下达信号：取消撤离")
	assert_ne(Hd2dBattleSignals.issued(view, 1, true), Hd2dBattleSignals.issued(view, 1, false))
	var other: MenuSpec = MenuSpec.make(&"combat.orders", [])
	assert_null(await view.choose_here(other), "别的菜单交通用菜单")
	host.clear()
	await get_tree().process_frame


func _menu() -> MenuSpec:
	var entries: Array[MenuOption] = []
	for index: int in 3:
		entries.append(MenuOption.make(index, TextRef.ui("common.yes")))
	return MenuSpec.make(&"combat.signal", entries)


func _choose_signal(view: Hd2dBattleView, hud: HdBattleHud, unit: BattleUnit) -> void:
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
	await BattleInput.press_action(self, hud, &"signal")
	await get_tree().process_frame
	assert_true(done[0], "信号指令交回流程")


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
