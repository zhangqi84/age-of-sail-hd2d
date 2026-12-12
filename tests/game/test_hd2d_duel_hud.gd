# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 线1（ui-hd2d.md §6.9）：HD 皮肤下单挑视图把状态整份转给线 4 的 HdDuelHud，旧面板隐藏、画面铺满整屏；
# 面板的指令走视图原来的 _selected，暂停、等待与避让区域都改看面板。classic 皮肤不挂面板。
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func after_each() -> void:
	get_tree().root.size = _window
	UiScale.configure(1.0, 100)


func test_duel_view_forwards_plates_round_and_hides_old_panels() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 1}
		)
	)
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	var hud: HdDuelHud = host.duel_hud
	assert_not_null(hud, "HD 皮肤下宿主挂上单挑面板")
	assert_eq(view.hud, hud)
	await view.drain_events()
	assert_true(hud.root.visible, "视图已转发状态")
	for control: Control in [view.overlay.panel, view.overlay.status, view.balance]:
		assert_false(control.visible, "旧面板隐藏：" + control.name)
	assert_false(view.panels.info.visible)
	assert_eq(view.board.size, Vector2(1920, 1080), "画面铺满整屏")
	assert_eq(hud.state.player.person_id, 0)
	assert_eq(hud.state.opponent.person_id, 1)
	assert_eq(hud.state.exchange, 0)
	assert_false(hud.round_plate.visible, "未交锋时回合牌隐藏")
	assert_eq(hud.state.player.value + hud.state.opponent.value, DuelFlow.MAX_BALANCE, "两边体力互补")
	host.on_event(
		_event(
			&"combat.duel_round",
			{"exchange": 0, "balance": 60, "actor": 1, "actions": [0, 2], "damage": 40}
		)
	)
	await view.drain_events()
	assert_eq(hud.state.exchange, 1)
	assert_true(hud.round_plate.visible)
	# 玩家在规则层第 1 方：显示体力 = 200 − 60。
	assert_eq(hud.state.player.value, DuelFlow.MAX_BALANCE - 60)
	assert_eq(hud.state.opponent.value, 60)
	assert_false(hud.state.message.is_empty(), "最近一次交锋的文字")
	assert_false(view.protected_ui_rects().is_empty(), "避让区域取面板")
	host.clear()
	await get_tree().process_frame


func test_duel_menu_goes_through_hud_and_answers_once() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	var hud: HdDuelHud = host.duel_hud
	var spec: DuelInputSpec = DuelInputSpec.new()
	spec.id = &"duel.attack"
	for index: int in 3:
		spec.options.append(MenuOption.make(index, TextRef.of(StringName("ui:common.cancel"))))
	var answers: Array[DuelCommand] = []
	var ask: Callable = func() -> void: answers.append(await view.request_input(spec))
	ask.call()
	await get_tree().process_frame
	assert_true(view.is_menu_waiting(), "等待改看面板")
	assert_false(view.overlay.waiting, "有面板时不开旧菜单")
	assert_eq(hud.state.menu.options.size(), 3)
	var icons: Array[String] = []
	for option: CombatHudOption in hud.state.menu.options:
		icons.append(option.icon_key)
	assert_eq(icons, ["duel.attack", "duel.attack", "duel.charge"])
	view.set_input_paused(true)
	assert_true(hud.paused, "暂停同步给面板")
	hud._emit(&"choice", 2)
	assert_true(answers.is_empty(), "暂停时不作答")
	view.set_input_paused(false)
	hud._emit(&"choice", 2)
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].value, 2)
	assert_false(answers[0].cancelled)
	assert_null(hud.state.menu, "作答后菜单收起")
	assert_false(view.is_menu_waiting())
	hud._emit(&"choice", 1)
	assert_eq(answers.size(), 1, "面板停止接键后不再作答")
	host.clear()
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
	return host


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message
