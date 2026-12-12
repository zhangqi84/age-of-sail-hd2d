# 需求：REQ-M13-INPUT   验收：无（RC-412：海战执行后积压的回合序位事件同帧逐个刷新，主导 11-27 定只改表现层）
# drain 里连续的无动画事件整串只刷新一次画面与 HUD；事件仍逐个按序消费，最终 HUD 与逐个播放逐字相同；
# 中间夹带动画的事件时，在它开播之前先把前面那一串刷掉。走发布配置。
extends HdReleaseTest


func test_forty_rounds_flush_once_and_match_old_path() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var battle: BattleState = _battle(host)
	view.coalesce_quiet = false
	_queue_rounds(host, battle, 7, true)
	await view.drain_events()
	var old: Dictionary = _snapshot(host)
	view.coalesce_quiet = true
	var before: int = view.quiet_flushes
	_queue_rounds(host, battle, 7, true)
	await view.drain_events()
	assert_eq(view.quiet_flushes - before, 1, "40 个序位加一条战报只刷新 1 次")
	assert_eq(_snapshot(host), old, "最终 HUD 与逐个播放逐字相同")
	assert_eq(host.battle_hud.state.round, 7)
	var message: String = old["message"]
	assert_eq(host.battle_hud.state.message, message)


func test_animated_event_flushes_quiet_run_before_it_plays() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var battle: BattleState = _battle(host)
	# 旧路径（逐个播放）：补间开播时与补间结束后的 HUD。
	view.coalesce_quiet = false
	_queue_mixed(host, battle)
	var old_mid: Dictionary = await _mid_animation(host)
	var old_end: Dictionary = _snapshot(host)
	# 新路径：补间开播前先刷掉前一串，补间后那一串收尾再刷一次；两个时点的 HUD 与旧路径逐字相同。
	view.coalesce_quiet = true
	var before: int = view.quiet_flushes
	_queue_mixed(host, battle)
	var mid: Dictionary = await _mid_animation(host)
	assert_eq(view.quiet_flushes - before, 2, "补间前一串刷 1 次，补间后那一串收尾再刷 1 次")
	assert_eq(mid, old_mid, "补间期间 HUD 与逐个播放相同")
	assert_eq(_snapshot(host), old_end, "收尾后 HUD 与逐个播放相同")


## 4 号回合一串（夹一条战报）→ 旗舰移动一格 → 5 号回合一串。
func _queue_mixed(host: CombatViewHost, battle: BattleState) -> void:
	_queue_rounds(host, battle, 4, true)
	var unit: BattleUnit = battle.sides[0].units[0]
	var next: Vector2i = CombatGeometry.neighbor(unit.position, unit.direction)
	if battle.map.available(next):
		unit.position = next
	host.on_event(
		_event(
			&"combat.moved",
			{"id": unit.id(), "positions": [unit.position], "direction": unit.direction}
		)
	)
	_queue_rounds(host, battle, 5, false)


## 开始播放，在移动补间进行中拍一次 HUD，再等播完。
func _mid_animation(host: CombatViewHost) -> Dictionary:
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var flushes: int = view.quiet_flushes
	view.drain_events()
	await get_tree().process_frame
	assert_true(view._draining, "移动补间还在播")
	if view.coalesce_quiet:
		assert_eq(view.quiet_flushes - flushes, 1, "补间开播前已刷掉前一串")
	var shot: Dictionary = _snapshot(host)
	while view._draining:
		await get_tree().process_frame
	return shot


func _queue_rounds(host: CombatViewHost, battle: BattleState, round: int, with_log: bool) -> void:
	battle.round_number = round
	for seq: int in 40:
		battle.round_seq = seq
		host.on_event(_event(&"combat.round", {"seq": seq}))
		if with_log and seq == 20:
			host.on_event(_event(&"combat.log", {"text": TextRef.ui("common.yes")}))


func _snapshot(host: CombatViewHost) -> Dictionary:
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	view.flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	var state: BattleHudState = host.battle_hud.state
	return {
		"round": state.round,
		"wind": [state.wind_direction, state.wind_strength],
		"ships": [state.own_ships, state.enemy_ships, state.friend_ships],
		"message": state.message,
		"spoils": state.spoils,
		"status": view.overlay.status.text,
		"log": view._last_log,
	}


func _battle(host: CombatViewHost) -> BattleState:
	return (host.session.ctx.services.combat as CombatService).get_battle_state()


func _event(kind: StringName, data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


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
	host.configure(session, GameInteraction.new(ui, text), ui, ArtResolver.new())
	host.speed = 1.0
	host.on_event(_event(&"combat.started", {}))
	return host
