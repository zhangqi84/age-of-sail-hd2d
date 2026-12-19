# 需求：REQ-M13-INPUT   验收：无（A2 海战子层定稿帧 05，现代化界面改动：移动后取消攻击先在船旁确认）
# 原版移动后选敌时取消，直接结束这艘船的行动。HD 皮肤下先在船旁气泡问“不攻击，结束行动？”（默认否）：
# 答是照原样把取消交回流程，答否重新选敌；不是移动后的选敌（直接点“炮击”）取消时照旧不问。不取随机。
extends HdReleaseTest


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_cancel_after_move_asks_then_repicks_or_ends() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var unit: BattleUnit = _player_unit(combat, combat.get_battle_state())
	await view.drain_events()
	var seed: int = host.session.ctx.rng.main.seed_state
	await _command(view, hud, unit, &"move")
	var answers: Array[Choice] = []
	var pick: Callable = func() -> void:
		answers.append(await host.interaction.pick_on_map(_attack()))
	pick.call()
	await get_tree().process_frame
	await BattleInput.key(self, KEY_ESCAPE)
	await get_tree().process_frame
	assert_true(hud.retreat.asking, "移动后取消选敌：船旁气泡先问")
	assert_eq(hud.retreat.question.text, "不攻击，结束行动？")
	assert_true(hud.retreat._arrow.is_empty(), "只问不画撤退箭头")
	assert_true(hud.retreat.no_button.has_focus(), "默认焦点在“否”")
	assert_false(host.ui.active, "不弹通用确认框")
	assert_eq(answers.size(), 0)
	await RealInput.press(self, hud.retreat.no_button)
	await get_tree().process_frame
	assert_false(hud.retreat.bubble.visible)
	assert_eq(answers.size(), 0, "答否：流程还没收到作答")
	assert_not_null(view._pick, "答否：重新选敌")
	await BattleInput.key(self, KEY_ESCAPE)
	await get_tree().process_frame
	assert_true(hud.retreat.asking, "再取消再问")
	await RealInput.press(self, hud.retreat.yes_button)
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled, "答是：取消照原样交回流程，结束这艘船")
	assert_eq(host.session.ctx.rng.main.seed_state, seed, "不取随机")
	host.clear()
	await get_tree().process_frame


func test_direct_attack_cancel_does_not_ask() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var unit: BattleUnit = _player_unit(combat, combat.get_battle_state())
	await view.drain_events()
	await _command(view, hud, unit, &"attack")
	var answers: Array[Choice] = []
	var pick: Callable = func() -> void:
		answers.append(await host.interaction.pick_on_map(_attack()))
	pick.call()
	await get_tree().process_frame
	await BattleInput.key(self, KEY_ESCAPE)
	await get_tree().process_frame
	assert_false(hud.retreat.asking, "直接点“炮击”后取消：照旧不问")
	assert_eq(answers.size(), 1)
	assert_true(answers[0].cancelled)
	host.clear()
	await get_tree().process_frame


func _attack() -> MapPickSpec:
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"combat.attack"
	return spec


func _player_unit(combat: CombatService, battle: BattleState) -> BattleUnit:
	var unit: BattleUnit = null
	for side: BattleSide in battle.sides:
		if side.is_player:
			unit = side.units[0]
	battle.viewport = Rect2i(0, 10, 13, 12)
	unit.position = Vector2i(0, 15)
	assert_true(combat.list_visible_units().has(unit))
	return unit


func _command(view: Hd2dBattleView, hud: HdBattleHud, unit: BattleUnit, action: StringName) -> void:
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
	await BattleInput.press_action(self, hud, action)
	await get_tree().process_frame
	assert_true(done[0], "指令交回流程")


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


func test_stuck_at_coast_explains_turn_in_place() -> void:
	var clicks: Hd2dBattleClickMove = Hd2dBattleClickMove.new()
	var map: BattleMap = BattleMap.new()
	var here: Vector2i = Vector2i(10, 10)
	map.tiles.fill(0x84)
	assert_eq(clicks.stuck_hint(map, here, 0).id, &"ui:battle.move.turn_blocked")
	clicks.reach_free[here + Vector2i.RIGHT] = PackedByteArray([2])
	assert_eq(clicks.stuck_hint(map, here, 0).id, &"ui:battle.move.turn_limited")
	assert_eq(clicks.plan(here, here, false), Hd2dBattleClickMove.TURN)
