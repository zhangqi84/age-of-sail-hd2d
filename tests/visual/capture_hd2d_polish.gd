# 验收：无（主线二打磨前后对比夹具；非 GUT，带窗口运行）。沿用 capture_hd2d_battle.gd 的近岸海战，按固定时间点拍：
# 晴天全景、开炮命中三刻、接舷三刻、暴风、雾，最后进单挑拍舞台。main 与打磨分支各跑一次，图名相同，便于并排。
# 用法：godot --path . -s res://tests/visual/capture_hd2d_polish.gd -- --outpath <目录> --data <内容目录>
#   [--size 1920x1080] [--world 118,358]
extends "res://tests/visual/capture_hd2d_battle.gd"


func _run() -> void:
	create_timer(300.0, true, false, true).timeout.connect(func() -> void: quit(3))
	DisplayServer.window_set_size(_size)
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	if not _data.is_empty():
		main.content_directory = _data
	var data: GameData = GameData.load_from(main.content_directory)
	main.injected_data = data
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(message: String) -> void: push_error(message)
	)
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(_tier, Hd2dStage.TIER_HIGH)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	var state: GameState = session.ctx.state
	state.world.current_port_id = -1
	state.calendar.tick = 30
	state.voyage.anomaly = 0
	var battle: BattleState = _battle(session, data)
	var combat: CombatService = session.ctx.services.combat
	combat._battle = battle
	main.combat_host.configure(
		session, main.interaction, main.ui, ArtResolver.new(main.content_directory)
	)
	main.combat_host.speed = 1.0
	main.combat_host.on_event(_event(&"combat.started", {}))
	var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
	await view.terrain.wait_built()
	await _wait(1.0)
	var mine: Array[BattleUnit] = battle.sides[0].units
	var theirs: Array[BattleUnit] = battle.sides[1].units
	await _capture("polish_clear")
	# 开炮命中：火光、飞行、落点三刻。
	main.combat_host.on_event(
		_event(&"combat.shot", {"attacker": mine[0].id(), "target": theirs[0].id(), "damage": 6})
	)
	view.drain_events()
	await _moments(PackedFloat32Array([0.12, 0.2, 0.25]), "polish_shot")
	while view._draining:
		await process_frame
	await _wait(0.6)
	# 接舷：靠拢、抓钩、刀光与烟尘三刻。
	main.combat_host.on_event(
		_event(&"combat.boarded", {"attacker": mine[2].id(), "target": theirs[2].id()})
	)
	view.drain_events()
	await _moments(PackedFloat32Array([0.4, 0.35, 0.35]), "polish_board")
	while view._draining:
		await process_frame
	await _wait(0.6)
	for anomaly: int in [1, 3]:
		state.voyage.anomaly = anomaly
		view.refresh()
		await _wait(2.0)
		await _capture("polish_storm" if anomaly == 1 else "polish_fog")
	state.voyage.anomaly = 0
	view.refresh()
	main.combat_host.on_event(
		_event(
			&"combat.duel_started",
			{
				"player_id": state.player.hero_id,
				"opponent_id": 1,
				"naval": true,
				"mode": 1,
				"player_side": 0
			}
		)
	)
	var duel: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
	if duel != null:
		duel.drain_events()
	await _wait(2.5)
	await _capture("polish_duel")
	main.combat_host.clear()
	quit(0)


## 依次等 delays 里的秒数各拍一张：label_a、label_b……
func _moments(delays: PackedFloat32Array, label: String) -> void:
	for index: int in delays.size():
		await _wait(delays[index])
		await _capture("%s_%s" % [label, char(97 + index)])
