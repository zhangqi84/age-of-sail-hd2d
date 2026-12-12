# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 海战、单挑宿主：建视图、接 interaction、退场与阶段切换。C1 第二步起用 HD-2D 视图（忠实 2D 已删）。
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)


func fixture() -> CombatViewHost:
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
	var input: GameInteraction = GameInteraction.new(ui, text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new()
	add_child_autofree(host)
	host.configure(session, input, ui, null)
	return host


func event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func test_phase_change_removes_overlays_and_input_references() -> void:
	var host: CombatViewHost = fixture()
	host.on_event(event(&"combat.started"))
	var old: Hd2dBattleView = host.battle as Hd2dBattleView
	host.on_event(
		event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	host.on_event(event(&"app.phase_changed", {"phase": GameFlow.Phase.TITLE}))
	assert_null(host.battle)
	assert_null(host.duel)
	assert_null(host.interaction.battle_view)
	assert_null(host.interaction.duel_view)
	assert_false(old.overlay.root.visible)
	await get_tree().process_frame


func test_retiring_battle_cannot_clear_new_battle_after_animation() -> void:
	var host: CombatViewHost = fixture()
	host.speed = 1.0
	host.on_event(event(&"combat.started"))
	var old: Hd2dBattleView = host.battle as Hd2dBattleView
	var target: int = old.units[0].id()
	host.on_event(event(&"combat.shot", {"attacker": target, "target": target, "damage": 3}))
	host.on_event(event(&"combat.ended", {"result_code": 1}))
	host.on_event(event(&"combat.started"))
	var newer: Hd2dBattleView = host.battle as Hd2dBattleView
	assert_ne(newer, old)
	# 退休链需先结束动画，再跨process_frame并于帧末queue_free；低帧率下0.2秒不能代表释放完成。
	var old_id: int = old.get_instance_id()
	await wait_until(func() -> bool: return not is_instance_id_valid(old_id), 2.0)
	assert_same(host.battle, newer)
	assert_same(host.interaction.battle_view, newer)
	assert_false(is_instance_valid(old))


func test_paused_input_survives_live_scale_and_speed_changes() -> void:
	var host: CombatViewHost = fixture()
	host.on_event(event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.move"
	spec.unit_uid = view.units[0].id()
	host.interaction.battle_input(spec)
	await get_tree().process_frame
	host.set_input_paused(true)
	assert_false(view.submit_command(&"step", 0))
	UiScale.configure(1.0, 150)
	host.apply_preferences({"anim_speed": 0.0})
	assert_eq(view.animation_speed, 0.0)
	assert_true(view.overlay.paused)
	host.set_input_paused(false)
	assert_true(view.submit_command(&"undo", 0))
	host.clear()
	await get_tree().process_frame


func test_game_interaction_waits_for_animation_before_showing_confirm() -> void:
	var host: CombatViewHost = fixture()
	host.on_event(event(&"combat.started"))
	var target: int = (host.battle as Hd2dBattleView).units[0].id()
	host.on_event(event(&"combat.shot", {"attacker": target, "target": target, "damage": 3}))
	host.interaction.confirm(TextRef.ui("common.cancel"))
	assert_false(host.ui.active, "演出没播完时不弹确认")
	await wait_until(func() -> bool: return host.ui.active, 3.0)
	assert_true(host.ui.active, "演出播完后弹确认")
	host.ui.submit(Choice.answer(1))
	host.clear()
	await get_tree().process_frame


func test_phase_switch_during_async_retire_has_no_stale_overlay() -> void:
	var host: CombatViewHost = fixture()
	host.on_event(event(&"combat.started"))
	var old: Hd2dBattleView = host.battle as Hd2dBattleView
	var target: int = old.units[0].id()
	host.on_event(event(&"combat.shot", {"attacker": target, "target": target, "damage": 3}))
	host.on_event(event(&"combat.ended", {"result_code": 1}))
	host.on_event(event(&"app.phase_changed", {"phase": GameFlow.Phase.TITLE}))
	assert_null(host.battle)
	assert_null(host.interaction.battle_view)
	assert_false(old.overlay.root.visible)
	# 退休链需先结束动画，再跨process_frame并于帧末queue_free；低帧率下0.2秒不能代表释放完成。
	var old_id: int = old.get_instance_id()
	await wait_until(func() -> bool: return not is_instance_id_valid(old_id), 2.0)
	assert_false(is_instance_valid(old))


func test_host_instantiates_battle_and_duel_scene_roots_through_base_interfaces() -> void:
	var host: CombatViewHost = fixture()
	host.on_event(event(&"combat.started"))
	assert_eq(host.battle.scene_file_path, "res://game/scenes/hd2d/battle.tscn")
	host.on_event(
		event(&"combat.duel_started", {"player_id": 0, "opponent_id": 1, "player_side": 1})
	)
	assert_eq(host.duel.scene_file_path, "res://game/scenes/hd2d/duel.tscn")
	assert_same(host.interaction.battle_view, host.battle)
	assert_same(host.interaction.duel_view, host.duel)
	host.clear()
	await get_tree().process_frame
