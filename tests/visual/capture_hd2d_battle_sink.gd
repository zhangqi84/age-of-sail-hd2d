# 验收：无（截图夹具；非 GUT，带窗口运行）。海战打磨第 11 项：沉没演出逐时刻截帧，核对 hd2d-battle.md §3
# combat.ship_sunk“船倾斜下沉，气泡与漩涡，残骸漂浮”的完成度。战场沿用 capture_hd2d_battle.gd 的近岸海战，
# 敌方 0 号在 1 倍速下沉没，按 --times 列出的秒数各拍一张 <方案名>_sink_<毫秒>.png。
# 用法：
# godot --path . -s res://tests/visual/capture_hd2d_battle_sink.gd -- --outpath <目录> --data <内容目录>
#   --variants <json> [--times 0.1,0.4,0.8,1.2,1.8]
#   --variants 与 capture_hd2d_battle.gd 同格式（[{"name", "override"}]），每个方案重开一场、各沉一次。
extends "res://tests/visual/capture_hd2d_battle.gd"


func _shoot_variants(main: GameMain, battle: BattleState) -> void:
	var times: PackedFloat64Array = [0.1, 0.4, 0.8, 1.2, 1.8]
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find("--times")
	if at >= 0 and at + 1 < args.size():
		times = PackedFloat64Array()
		for part: String in args[at + 1].split(","):
			times.append(part.to_float())
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(_variants))
	var rows: Array = parsed if parsed is Array else [{"name": "main", "override": {}}]
	var target: BattleUnit = battle.sides[1].units[0]
	var durability: int = target.durability
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var entry: Dictionary = row
		var override: Dictionary = entry.get("override", {})
		var name: String = entry.get("name", "x")
		Hd2dBattleView.desc_override = override
		target.durability = durability
		main.combat_host.on_event(_event(&"combat.started", {}))
		var view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
		await view.terrain.wait_built()
		# 开场演出排在事件队列里，等它播完再沉，否则沉没事件要排队等。
		await view.drain_events()
		for frame: int in 30:
			await process_frame
		await _capture("%s_sink_before" % name)
		target.durability = 0
		main.combat_host.on_event(_event(&"combat.ship_sunk", {"id": target.id()}))
		view.drain_events()
		# 按游戏时间等（计时器与补间同一时钟）：截图读回画面会卡住真实时间，按墙钟等会截早。
		var elapsed: float = 0.0
		for seconds: float in times:
			if seconds > elapsed:
				await _wait(seconds - elapsed)
				elapsed = seconds
			await _capture("%s_sink_%04d" % [name, int(seconds * 1000.0)])
		while view._draining:
			await process_frame
		main.combat_host.clear()
		for frame: int in 4:
			await process_frame
