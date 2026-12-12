# 验收：无（录像夹具；非 GUT，带窗口运行）。主导 10-26 海战缺口第 1、2、5 项（#600、#604、#606）的实机录像：
# 海上进海战淡化 → 三轮炮击（炮声对火光、命中声对落点）→ 接舷转单挑淡化 → 单挑回海战淡化 → 暴风 → 雾 →
# 海战回海上淡化。战场与舰队沿用 capture_hd2d_battle.gd 的近岸海战；效果音走真实的 OriginalSfxPlayer 接管路径，
# 按 core 的顺序先发声再发 combat.* 事件。只为录像，不跑规则流程。
# 用法（Godot 自带录像，连声音一起写进 AVI）：
# godot --path . --write-movie <输出.avi> --fixed-fps 30 --resolution 1920x1080 \
#   -s res://tests/visual/record_hd2d_battle.gd --
#   --data <内容目录> [--tier high] [--size 1920x1080] [--world 118,358]
extends "res://tests/visual/capture_hd2d_battle.gd"


func _run() -> void:
	create_timer(240.0, true, false, true).timeout.connect(func() -> void: quit(3))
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
	main.session = session
	var state: GameState = session.ctx.state
	state.world.current_port_id = -1
	state.calendar.tick = 30
	state.voyage.anomaly = 0
	var battle: BattleState = _battle(session, data)
	# 海上：旗舰停在战场所在的世界格。
	var player: Fleet = state.player_fleet()
	player.world_x = _world.x
	player.world_y = _world.y
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
	main.switch_stage(GameFlow.Phase.SEA)
	var sea: Hd2dSeaView = main.interaction.sea_view as Hd2dSeaView
	for frame: int in 600:
		if sea != null and sea.presented:
			break
		await process_frame
	await _wait(1.5)
	print("NK2_RECORD 海上进海战")
	var combat: CombatService = session.ctx.services.combat
	combat._battle = battle
	main.combat_host.configure(
		session, main.interaction, main.ui, ArtResolver.new(main.content_directory)
	)
	main.combat_host.speed = 1.0
	main.combat_host.on_event(_event(&"combat.started", {}))
	var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
	await view.terrain.wait_built()
	await _wait(1.5)
	var mine: Array[BattleUnit] = battle.sides[0].units
	var theirs: Array[BattleUnit] = battle.sides[1].units
	print("NK2_RECORD 炮击")
	await _volley(main, view, mine[0], theirs[0], 6)
	await _volley(main, view, theirs[1], mine[1], 0)
	await _volley(main, view, mine[2], theirs[2], 4)
	print("NK2_RECORD 接舷转单挑")
	main.original_sfx.on_event(_event(&"audio.sfx", {"id": 1}))
	main.combat_host.on_event(
		_event(&"combat.boarded", {"attacker": mine[2].id(), "target": theirs[2].id()})
	)
	main.original_sfx.on_event(_event(&"audio.sfx_clear", {}))
	await view.drain_events()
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
	await _wait(2.5)
	print("NK2_RECORD 单挑回海战")
	main.combat_host.on_event(_event(&"combat.duel_ended", {"balance": 200, "result_code": 1}))
	await _wait(2.0)
	print("NK2_RECORD 暴风")
	state.voyage.anomaly = 1
	view.refresh()
	await _wait(4.0)
	print("NK2_RECORD 雾")
	state.voyage.anomaly = 3
	view.refresh()
	await _wait(4.0)
	print("NK2_RECORD 海战回海上")
	state.voyage.anomaly = 0
	view.refresh()
	await _wait(0.5)
	main.combat_host.on_event(_event(&"combat.ended", {}))
	await _wait(2.0)
	print("NK2_RECORD 完")
	quit(0)


## 与 core 相同的顺序：发炮声 → 命中声 → combat.shot，视图按火光与落点代播。
func _volley(
	main: GameMain, view: Hd2dBattleView, attacker: BattleUnit, target: BattleUnit, damage: int
) -> void:
	main.original_sfx.on_event(_event(&"audio.sfx", {"id": 0}))
	main.original_sfx.on_event(_event(&"audio.sfx", {"id": 0}))
	main.combat_host.on_event(
		_event(&"combat.shot", {"attacker": attacker.id(), "target": target.id(), "damage": damage})
	)
	await view.drain_events()
	await _wait(1.0)
