# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# C1 第二步：删除忠实 2D 视图前，把经典海战视图用例断言的交互规则在 HD-2D 海战视图（Hd2dBattleView）上补成用例。
# 对应原用例：test_classic_combat.gd 的 test_event_queue_drains_at_both_speeds_without_rng_changes、
# test_real_move_flow_step_undo_commit_is_identical_at_both_speeds、
# test_pending_event_snapshot_keeps_old_visible_units_and_terrain、test_leave_unblocks_paused_input；
# test_battle_terrain_cache.gd 的
# test_terrain_is_captured_once_per_battle_despite_events_and_occupancy。
extends GutTest


## 经视图应答真实流程的交互桥：海战输入交给 HD 视图，确认先等演出放完再答“是”。
class ViewInteraction:
	extends ScriptedInteraction
	var battle_view: Hd2dBattleView

	func battle_input(spec: BattleInputSpec) -> BattleCommand:
		return await battle_view.request_input(spec)

	func confirm(_question: TextRef) -> Choice:
		await battle_view.drain_events()
		return Choice.answer(1)


class CountingCombat:
	extends CombatService
	var terrain_queries: int = 0

	func get_terrain_class(cell: Vector2i) -> TerrainClass:
		terrain_queries += 1
		return super.get_terrain_class(cell)


func host_for(session: GameSession) -> CombatViewHost:
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(false)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	return host


func combat_host() -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	return host_for(session)


func event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func started(host: CombatViewHost) -> Hd2dBattleView:
	host.on_event(event(&"combat.started"))
	return host.battle as Hd2dBattleView


func fingerprint(session: GameSession) -> String:
	var state: GameState = session.ctx.state
	var parts: Array[String] = [
		JSON.stringify(state.to_dict()),
		str(state.rng.main.seed_state),
		str(state.rng.story.seed_state),
		str(state.rng.ext.seed_state)
	]
	return "|".join(parts).sha256_text()


func rng_trace(rng: GameRng) -> String:
	var values: Array = []
	for entry: RngTraceEntry in rng.trace():
		values.append([entry.tag, entry.bound, entry.before_state, entry.after_state, entry.value])
	return JSON.stringify(values)


func run_move(session: BattleSession, result: Array[bool]) -> void:
	result[0] = await PlayerMoveFlow.run(session, session.battle.sides[0].units[0])


## 原用例只测速度 0；这里两档（0 与正常速度）都排空，且演出不改状态、不取随机。
func test_event_queue_drains_at_both_speeds_without_rng_changes() -> void:
	for speed: float in [0.0, 1.0]:
		var host: CombatViewHost = combat_host()
		host.speed = speed
		var view: Hd2dBattleView = started(host)
		await view.drain_events()
		var mover: BattleUnit = view.units[0]
		var other: BattleUnit = view.units[1] if view.units.size() > 1 else mover
		var point: Vector2i = CombatGeometry.neighbor(mover.position, 1)
		var before: String = fingerprint(host.session)
		host.on_event(
			event(&"combat.move_preview", {"point": point, "direction": 2, "budget": 8, "count": 1})
		)
		host.on_event(
			event(&"combat.shot", {"attacker": mover.id(), "target": other.id(), "damage": 3})
		)
		var finished: Array[bool] = [false]
		var drain: Callable = func() -> void:
			await view.drain_events()
			finished[0] = true
		drain.call()
		await wait_until(func() -> bool: return finished[0], 5.0)
		assert_true(finished[0], "速度 %s 下演出队列排空" % speed)
		assert_true(view._queue.is_empty())
		assert_false(view._draining)
		assert_eq(view._preview, point, "预览格按事件更新")
		assert_eq(fingerprint(host.session), before, "速度 %s 下演出不改状态与随机流" % speed)
		host.clear()
		await get_tree().process_frame


func test_real_move_flow_step_undo_commit_is_identical_at_both_speeds() -> void:
	var states: Array[String] = []
	var traces: Array[String] = []
	for speed: float in [0.0, 1.0]:
		var battle: BattleSession = CombatFixture.session([], fail_test)
		var owner: GameSession = GameSession.new(
			battle.ctx.data, ScriptedInteraction.new([], fail_test), battle.ctx.events
		)
		owner.ctx = battle.ctx
		(battle.services.combat as CombatService)._battle = battle.battle
		var host: CombatViewHost = host_for(owner)
		host.speed = speed
		var view: Hd2dBattleView = started(host)
		var bridge: ViewInteraction = ViewInteraction.new([], fail_test)
		bridge.battle_view = view
		battle.ctx.ui = UiPort.new(bridge, battle.ctx.rng)
		battle.ctx.events.emitted.connect(host.on_event)
		battle.ctx.rng.main.set_trace(true)
		var result: Array[bool] = [false]
		run_move(battle, result)
		var asked: Callable = func() -> bool: return view._spec != null
		for action: StringName in [&"step", &"undo", &"step", &"commit"]:
			var asked_in_time: bool = await wait_until(asked, 3.0)
			assert_true(asked_in_time, "速度 %s 等到移动输入" % speed)
			assert_true(view.submit_command(action, 0), "速度 %s 接受 %s" % [speed, action])
			await get_tree().process_frame
		var done_in_time: bool = await wait_until(func() -> bool: return result[0], 5.0)
		assert_true(done_in_time)
		await view.drain_events()
		assert_true(result[0])
		assert_eq(battle.battle.sides[0].units[0].position, Vector2i(20, 23))
		states.append(JSON.stringify(battle.state.to_dict()))
		traces.append(rng_trace(battle.ctx.rng.main))
		battle.ctx.events.emitted.disconnect(host.on_event)
		host.clear()
		await get_tree().process_frame
	assert_eq(states.size(), 2)
	if states.size() == 2:
		assert_eq(states[0], states[1], "两档速度结果状态一致")
		assert_eq(traces[0], traces[1], "两档速度随机轨迹一致")


func test_pending_event_snapshot_keeps_old_visible_units_and_terrain() -> void:
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	await view.drain_events()
	var shown: Dictionary[int, Vector2i] = {}
	for unit: BattleUnit in view.units:
		shown[unit.id()] = unit.position
	var terrain_before: int = view._terrain_classes[0]
	host.on_event(event(&"combat.round", {"seq": 1}))
	# 入队之后 core 状态再变：单位挪位、地形改成岸。
	var live: BattleState = (host.session.ctx.services.combat as CombatService).get_battle_state()
	var moved: BattleUnit = live.sides[0].units[0]
	var moved_from: Vector2i = moved.position
	moved.position = Vector2i(50, 47)
	live.map.tiles[0] = 0x84
	await view.drain_events()
	assert_eq(view.units.size(), shown.size(), "按入队时的可见单位播放")
	for unit: BattleUnit in view.units:
		assert_true(shown.has(unit.id()))
		var queued_at: Vector2i = shown.get(unit.id(), Vector2i(-1, -1))
		assert_eq(unit.position, queued_at, "不读入队后的位置")
	var entry: BattleUnitLayer.Entry = view.unit_layer.entries.get(moved.id())
	assert_not_null(entry)
	if entry != null:
		assert_eq(entry.cell, moved_from, "船只层停在快照格")
	var terrain_after: int = view._terrain_classes[0]
	assert_eq(terrain_after, terrain_before, "不读入队后的地形")
	assert_eq(terrain_after, CombatService.TerrainClass.WATER)
	host.clear()
	await get_tree().process_frame


func test_leave_unblocks_paused_input() -> void:
	var host: CombatViewHost = combat_host()
	host.speed = 0.0
	var view: Hd2dBattleView = started(host)
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.move"
	spec.unit_uid = view.units[0].id()
	var commands: Array[BattleCommand] = []
	var ask: Callable = func() -> void: commands.append(await view.request_input(spec))
	ask.call()
	await wait_until(func() -> bool: return view._spec != null, 3.0)
	assert_not_null(view._spec)
	view.set_input_paused(true)
	view.leave()
	assert_null(view._spec, "离开放掉挂起的输入请求")
	assert_eq(commands.size(), 1)
	if commands.size() == 1:
		assert_true(commands[0].cancelled, "挂起的请求以取消返回")
	assert_false(view.is_menu_waiting())
	host.clear()
	await get_tree().process_frame


func test_terrain_is_captured_once_per_battle_despite_events_and_occupancy() -> void:
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()),
		ScriptedInteraction.new([], fail_test),
		EventBus.new()
	)
	session.reset_title()
	var combat: CountingCombat = CountingCombat.new()
	session.ctx.services.combat = combat
	combat._battle = BattleState.new()
	combat._battle.map = BattleMap.new()
	combat._battle.map.tiles[0] = 5
	var scene: PackedScene = ViewSet.new(false).load_scene(&"battle")
	var view: Hd2dBattleView = scene.instantiate() as Hd2dBattleView
	assert_not_null(view)
	if view == null:
		return
	add_child_autofree(view)
	view.configure(session, null, 0.0)
	var cells: int = BattleMap.WIDTH * BattleMap.HEIGHT
	var first_count: int = combat.terrain_queries
	assert_eq(first_count, cells, "开战查一次全图")
	combat._battle.map.tiles[0] = 0x85
	for index: int in 3:
		view.on_event(event(&"combat.round"))
		view.refresh()
	await view.drain_events()
	assert_eq(combat.terrain_queries, first_count, "事件和布局不重复查询全图")
	var kept: int = view._terrain_classes[0]
	assert_eq(kept, CombatService.TerrainClass.COAST)
	combat._battle = BattleState.new()
	combat._battle.map = BattleMap.new()
	view.configure(session, null, 0.0)
	assert_eq(combat.terrain_queries, first_count + cells, "新开一场重新查询")
	var fresh: int = view._terrain_classes[0]
	assert_eq(fresh, CombatService.TerrainClass.WATER)
	view.leave()
