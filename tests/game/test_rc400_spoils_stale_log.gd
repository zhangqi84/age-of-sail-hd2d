# 验收：无（RC-400 / RCW-0235：战利品分配结束后旧胜利长句浮在战场顶边、两端被裁）
# 战报条显示最近一条战斗记录；进入战利品分配阶段后收起，交战中照旧显示。
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func after_each() -> void:
	get_tree().root.size = _window
	UiScale.configure(1.0, 100)


func test_spoils_phase_hides_last_battle_log() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	await view.drain_events()
	view._last_log = "敌旗舰降下旗帜，表示投降。\n在航海日记上记下了这天发生的事情。"
	view._push_hud()
	await get_tree().process_frame
	assert_true(hud.message.visible, "交战中战报条照旧显示最近一条记录")
	assert_eq(hud.message.text, view._last_log)
	var combat: CombatService = host.session.ctx.services.combat
	combat.get_battle_state().spoils = true
	view._push_hud()
	await get_tree().process_frame
	assert_false(hud.message.visible, "分配阶段收起战报条，旧胜利长句不再浮在顶边")
	assert_eq(hud.state.message, "")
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
