# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主线二打磨第二档“镜头跟随”（用户 2026-10-26 选定）：开炮、接舷时镜头向动作处轻偏（限 max_cells 格），
# 接舷时略推近，演完回位；只动镜头偏移，不改规则视窗焦点。
extends GutTest


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func _host() -> CombatViewHost:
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
	host.on_event(_event(&"combat.started"))
	return host


func test_shot_and_boarding_lean_camera_then_return() -> void:
	var host: CombatViewHost = _host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	assert_gt(view.fx.follow_lean, 0.0, "battle.json 打开镜头跟随")
	var rig: Hd2dCameraRig = view.board.stage.rig
	var size: float = rig.ortho_size
	var visible: Array[BattleUnit] = (
		(host.session.ctx.services.combat as CombatService).list_visible_units()
	)
	var peak: Array[float] = [0.0, size]
	var watch: Callable = func() -> void:
		peak[0] = maxf(peak[0], rig.shake_offset.length())
		peak[1] = minf(peak[1], rig.ortho_size)
	get_tree().process_frame.connect(watch)
	host.on_event(
		_event(&"combat.boarded", {"attacker": visible[0].id(), "target": visible[1].id()})
	)
	await view.drain_events()
	await get_tree().create_timer(0.6).timeout
	get_tree().process_frame.disconnect(watch)
	assert_gt(peak[0], 0.0, "镜头偏向接舷处")
	assert_lte(peak[0], view.fx.follow_max_cells * view.cell_size + 0.001, "偏移有上限")
	assert_lt(peak[1], size, "接舷时推近")
	assert_almost_eq(rig.shake_offset.length(), 0.0, 0.01, "演完回位")
	assert_almost_eq(rig.ortho_size, size, 0.01, "视野复原")
	host.clear()
