# hd2d.md §11.4 V0 验收 1：模拟 art_release 特性，PORT、SEA、ENDING 与 combat.started、combat.duel_started
# 实例化的都是 hd2d 视图（忠实 2D 视图已在 C1 删除）。单独起进程运行，走组合根的 ViewSet.from_environment()，
# 由 test_hd2d_views 调用。
extends SceneTree


func _initialize() -> void:
	GodotSubprocess.isolate_user_dir("hd2d-release-probe")
	GodotSubprocess.arm_watchdog(self, 90.0, "NK2_HD2D_RELEASE_PROBE")
	_run.call_deferred()


func _run() -> void:
	var views: Dictionary = {}
	var errors: Array[String] = []
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	# 不注入 ViewSet：走组合根的 ViewSet.from_environment()，只把特性查询换成模拟 art_release。
	# 用静态函数，不在静态变量里留 lambda（C2-1 统一）。
	ViewSet.feature_probe = HdReleaseTest.release_feature
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(message: String) -> void: errors.append(message)
	)
	root.add_child(main)
	for frame: int in 4:
		await process_frame
	# 标题流程已结束；换成带完整状态的会话，再按真实入口切阶段与开战。
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.reset_title()
	main.session = session
	main.switch_stage(GameFlow.Phase.PORT)
	views["port"] = _script_path(main.stage.get_node_or_null("View"))
	await process_frame
	main.switch_stage(GameFlow.Phase.SEA)
	views["sea"] = _script_path(main.stage.get_node_or_null("View"))
	await process_frame
	var battle_session: BattleSession = CombatFixture.session([], func(_m: String) -> void: pass)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var combat_owner: GameSession = GameSession.new(
		battle_session.ctx.data,
		ScriptedInteraction.new([], func(_m: String) -> void: pass),
		battle_session.ctx.events
	)
	combat_owner.ctx = battle_session.ctx
	main.combat_host.configure(combat_owner, main.interaction, main.ui, null)
	main.combat_host.on_event(_event(&"combat.started", {}))
	views["battle"] = _script_path(main.combat_host.battle)
	main.combat_host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	views["duel"] = _script_path(main.combat_host.duel)
	await process_frame
	main.combat_host.clear()
	main.switch_stage(GameFlow.Phase.ENDING)
	views["ending"] = _script_path(main.stage.get_node_or_null("View"))
	await process_frame
	var report: Dictionary = {"views": views, "errors": errors, "release": main.views.release}
	print("NK2_HD2D_RELEASE_PROBE " + JSON.stringify(report))
	ViewSet.feature_probe = OS.has_feature
	main.combat_host.clear()
	root.remove_child(main)
	main.queue_free()
	await process_frame
	ToolQuit.quit(self, 0)


func _event(kind: StringName, data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func _script_path(node: Node) -> String:
	if node == null or node.get_script() == null:
		return ""
	var script: Script = node.get_script()
	return script.resource_path
