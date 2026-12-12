# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# C1 第二步：删除忠实 2D 视图前，把 test_combat_view_host.gd 里经典海战视图断言的宿主交互规则在 HD-2D 视图
# （Hd2dBattleView、Hd2dDuelView，宿主挂 HD 面板）上各补一份。对应原用例：
# test_phase_change_removes_overlays_and_input_references、
# test_retiring_battle_cannot_clear_new_battle_after_animation、
# test_paused_input_survives_live_scale_and_speed_changes（只取规则，不测按钮像素尺寸）、
# test_game_interaction_waits_for_animation_before_showing_confirm、
# test_phase_switch_during_async_retire_has_no_stale_overlay、
# test_host_instantiates_battle_and_duel_scene_roots_through_base_interfaces。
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
	host.views = ViewSet.new(false)
	add_child_autofree(host)
	host.configure(session, input, ui, null)
	return host


func event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func started(host: CombatViewHost) -> Hd2dBattleView:
	host.on_event(event(&"combat.started"))
	return host.battle as Hd2dBattleView


func test_phase_change_removes_overlays_and_input_references() -> void:
	var host: CombatViewHost = fixture()
	var old: Hd2dBattleView = started(host)
	assert_not_null(old)
	assert_not_null(host.battle_hud, "HD 海战挂了面板")
	host.on_event(
		event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	assert_not_null(host.duel_hud, "HD 单挑挂了面板")
	host.on_event(event(&"app.phase_changed", {"phase": GameFlow.Phase.TITLE}))
	assert_null(host.battle)
	assert_null(host.duel)
	assert_null(host.battle_hud, "切阶段撤掉海战面板")
	assert_null(host.duel_hud, "切阶段撤掉单挑面板")
	assert_null(host.interaction.battle_view)
	assert_null(host.interaction.duel_view)
	assert_false(old.overlay.root.visible)
	assert_false(host.has_hud())
	await get_tree().process_frame


func test_retiring_battle_cannot_clear_new_battle_after_animation() -> void:
	var host: CombatViewHost = fixture()
	host.speed = 1.0
	var old: Hd2dBattleView = started(host)
	var target: int = old.units[0].id()
	host.on_event(event(&"combat.shot", {"attacker": target, "target": target, "damage": 3}))
	host.on_event(event(&"combat.ended", {"result_code": 1}))
	var newer: Hd2dBattleView = started(host)
	assert_ne(newer, old)
	var newer_hud: HdBattleHud = host.battle_hud
	assert_not_null(newer_hud)
	# 退休链要先放完旧视图的演出，再跨帧 queue_free；等到旧视图真的释放再查。
	var old_id: int = old.get_instance_id()
	await wait_until(func() -> bool: return not is_instance_id_valid(old_id), 3.0)
	assert_false(is_instance_id_valid(old_id), "旧视图已释放")
	assert_same(host.battle, newer)
	assert_same(host.interaction.battle_view, newer)
	assert_same(host.battle_hud, newer_hud, "旧视图退休不撤新视图的面板")
	host.clear()
	await get_tree().process_frame


func test_paused_input_survives_live_scale_and_speed_changes() -> void:
	var host: CombatViewHost = fixture()
	var view: Hd2dBattleView = started(host)
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.move"
	spec.unit_uid = view.units[0].id()
	var commands: Array[BattleCommand] = []
	var ask: Callable = func() -> void: commands.append(await host.interaction.battle_input(spec))
	ask.call()
	await wait_until(func() -> bool: return view._spec != null, 3.0)
	host.set_input_paused(true)
	assert_false(view.submit_command(&"step", 0), "暂停中不接指令")
	UiScale.configure(1.0, 150)
	host.apply_preferences({"anim_speed": 0.0})
	assert_eq(view.animation_speed, 0.0, "动画速度实时生效")
	assert_true(view.overlay.paused, "改偏好后暂停仍在")
	assert_true(host.battle_hud.paused, "改偏好后面板暂停仍在")
	assert_false(view.submit_command(&"step", 0), "改偏好后仍不接指令")
	host.apply_preferences({"anim_speed": 2.0})
	assert_eq(view.animation_speed, 2.0)
	host.set_input_paused(false)
	assert_false(host.battle_hud.paused)
	assert_true(view.submit_command(&"undo", 0), "解除暂停后同一个输入请求仍在")
	await get_tree().process_frame
	assert_eq(commands.size(), 1)
	if commands.size() == 1:
		assert_eq(commands[0].action, &"undo")
	host.clear()
	await get_tree().process_frame


func test_game_interaction_waits_for_animation_before_showing_confirm() -> void:
	var host: CombatViewHost = fixture()
	host.speed = 1.0
	var view: Hd2dBattleView = started(host)
	await view.drain_events()
	var attacker: int = view.units[0].id()
	var target: int = view.units[1].id() if view.units.size() > 1 else attacker
	host.on_event(event(&"combat.shot", {"attacker": attacker, "target": target, "damage": 3}))
	host.interaction.confirm(TextRef.ui("common.cancel"))
	assert_false(host.ui.active, "演出没放完不弹确认")
	# 演出进行中的每一帧都不弹；确认弹出时队列已放空。
	var shown_early: Array[bool] = [false]
	var saw_playing: Array[bool] = [false]
	var check: Callable = func() -> bool:
		var busy: bool = view._draining or not view._queue.is_empty()
		saw_playing[0] = saw_playing[0] or busy
		if busy and host.ui.active:
			shown_early[0] = true
		return host.ui.active
	await wait_until(check, 5.0)
	assert_true(saw_playing[0], "HD 炮击演出跨了帧")
	assert_false(shown_early[0], "演出中没有弹确认")
	assert_true(host.ui.active, "演出放完后弹确认")
	assert_false(view._draining)
	assert_true(view._queue.is_empty())
	host.ui.submit(Choice.answer(1))
	host.clear()
	await get_tree().process_frame


func test_phase_switch_during_async_retire_has_no_stale_overlay() -> void:
	var host: CombatViewHost = fixture()
	host.speed = 1.0
	var old: Hd2dBattleView = started(host)
	var target: int = old.units[0].id()
	host.on_event(event(&"combat.shot", {"attacker": target, "target": target, "damage": 3}))
	host.on_event(event(&"combat.ended", {"result_code": 1}))
	host.on_event(event(&"app.phase_changed", {"phase": GameFlow.Phase.TITLE}))
	assert_null(host.battle)
	assert_null(host.battle_hud)
	assert_null(host.interaction.battle_view)
	assert_false(old.overlay.root.visible)
	var old_id: int = old.get_instance_id()
	await wait_until(func() -> bool: return not is_instance_id_valid(old_id), 3.0)
	assert_false(is_instance_id_valid(old_id), "旧视图已释放")
	assert_null(host.battle)
	assert_false(host.has_hud(), "没有残留面板")


func test_host_instantiates_battle_and_duel_scene_roots_through_base_interfaces() -> void:
	var host: CombatViewHost = fixture()
	host.on_event(event(&"combat.started"))
	assert_eq(host.battle.scene_file_path, "res://game/scenes/hd2d/battle.tscn")
	assert_true(host.battle is Hd2dBattleView)
	host.on_event(
		event(&"combat.duel_started", {"player_id": 0, "opponent_id": 1, "player_side": 1})
	)
	assert_eq(host.duel.scene_file_path, "res://game/scenes/hd2d/duel.tscn")
	assert_true(host.duel is Hd2dDuelView)
	assert_same(host.interaction.battle_view, host.battle)
	assert_same(host.interaction.duel_view, host.duel)
	host.clear()
	await get_tree().process_frame
