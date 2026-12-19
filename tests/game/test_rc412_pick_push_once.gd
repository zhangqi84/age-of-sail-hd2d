# 需求：REQ-M13-INPUT   验收：无（RC-412：移动补间播完同帧进攻击点选，HUD 重复推送四次；主导 11-29 定只改表现层）
# 进点选的准备期间 refresh、_set_cursor 的 HUD 推送暂缓，末尾只建一次点选菜单、推一次：
# 准备完成时 HUD 与旧路径逐字相同，推送少两次。走发布配置。
extends HdReleaseTest


func test_pick_setup_pushes_once_and_matches_old_path() -> void:
	var host: CombatViewHost = _combat_host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var battle: BattleState = _battle(host)
	var unit: BattleUnit = battle.sides[0].units[0]
	view._selected_uid = unit.id()
	view.hold_pick_pushes = false
	var old: Array = await _move_then_pick(host, unit)
	view.hold_pick_pushes = true
	var now: Array = await _move_then_pick(host, unit)
	var old_hud: Dictionary = old[0]
	var new_hud: Dictionary = now[0]
	var old_pushes: int = old[1]
	var new_pushes: int = now[1]
	assert_eq(new_hud, old_hud, "点选准备完成时 HUD 与旧路径逐字相同")
	assert_eq(new_pushes, old_pushes - 2, "少推两次：refresh 与 _set_cursor 里那两次")
	assert_false(view._hold_hud, "准备完已解除暂缓")


## 旗舰前进一格（补间），接着进攻击点选；返回准备完成时的 HUD 快照与这段时间的推送次数。
func _move_then_pick(host: CombatViewHost, unit: BattleUnit) -> Array:
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var battle: BattleState = _battle(host)
	var next: Vector2i = CombatGeometry.neighbor(unit.position, unit.direction)
	if battle.map.available(next):
		unit.position = next
	else:
		unit.direction = (unit.direction + 1) % 6
	host.on_event(
		_event(
			&"combat.moved",
			{"id": unit.id(), "positions": [unit.position], "direction": unit.direction}
		)
	)
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"combat.attack"
	for target: BattleUnit in AiScores.opponents(battle, unit.side):
		spec.options.append(
			MenuOption.make(target.id(), TextRef.ui("combat.ship", [target.ship_uid]))
		)
	var before: int = view.hud_pushes
	var picking: Callable = func() -> void: await view.pick_on_map(spec)
	picking.call()
	# combat.moved 补间按真实时间播放；快机器无头按游戏时间等待进入点选（60 fps 下相当于 600 帧）。
	var budget: GameTimeBudget = GameTimeBudget.new(10.0)
	while budget.left():
		if view._pick != null:
			break
		await get_tree().process_frame
		budget.spend(view)
	assert_not_null(view._pick, "进了点选")
	var result: Array = [_snapshot(host), view.hud_pushes - before]
	await BattleInput.key(self, KEY_ESCAPE)
	for frame: int in 30:
		if view._pick == null:
			break
		await get_tree().process_frame
	assert_null(view._pick, "Esc 退出点选")
	return result


func _snapshot(host: CombatViewHost) -> Dictionary:
	(host.battle as Hd2dBattleView).flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	var hud: HdBattleHud = host.battle_hud
	var state: BattleHudState = hud.state
	var rows: Array = []
	for button: Button in hud.buttons:
		rows.append([button.text, button.disabled])
	var menu: Array = []
	if state.menu != null:
		for option: CombatHudOption in state.menu.options:
			menu.append([option.text, option.action, option.value, option.enabled])
	return {
		"round": state.round,
		"wind": [state.wind_direction, state.wind_strength],
		"ships": [state.own_ships, state.enemy_ships, state.friend_ships],
		"own": state.own.display_name if state.own != null else "",
		"enemy": state.enemy.display_name if state.enemy != null else "",
		"message": state.message,
		"menu_id": state.menu.id if state.menu != null else &"",
		"menu": menu,
		"rows": rows,
		"title": hud.command_title.text,
		"panel": hud.command_panel.visible,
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
