# 验收：无（RC-369 海战开场卡顿的量帧工具，非业务验收；要带窗口跑才有真实渲染耗时）
# 真组合根、真数据：开一局 → 进里斯本 → 出海停 dwell 秒 → 同一进程连打 --battles 场近岸海战（把一支非玩家舰队挪到
# 玩家船边，海战在里斯本外海、带海岸绘制图），每场开战后停 --hold 秒再撤退、回海上。逐帧记：
#   开场那一帧的墙钟与各分段（FrameLog 的 combat_cover、battle_open_*、battle_refresh 等），
#   转场静帧盖着（covered）期间最长帧与主线程最长连续占用，静帧开始淡出后（visible）头 60 帧的最长帧。
# 达标线（主导 12-07）：visible 头 60 帧单帧 ≤ 100 ms；covered 期间单帧 > 300 ms 处要有 LoadingPulse 补拍。
# 用法：
#   godot --path <repo> -s res://tests/perf/battle_open_probe.gd -- [--data <内容目录>] --out <输出.jsonl>
#     [--save <存档 json>] [--battles 2] [--hold 4] [--dwell 4] [--size 1920x1080] [--tier high]
#     [--peek] [--shot <png>]（开战停满 --hold 秒那一刻存一张整屏，改前改后核画面用）
# 不给 --data 时用组合根默认的内容目录；发布包实测时把本脚本与依赖临时打进包，用 NewKoukai2 -s 运行（不提交那份导出配置）。
extends SceneTree

const VISIBLE_FRAMES: int = 60

var _directory: String = OS.get_environment("NEWKOUKAI2_DATA")
var _output: String = "user://battle_open_probe.jsonl"
var _battles: int = 2
var _hold: float = 4.0
var _dwell: float = 4.0
var _size: Vector2i = Vector2i(1920, 1080)
var _tier: String = "high"
var _peek: bool = false
var _shot: String = ""
## 存档 JSON（含 state）：给了就读它开局，海战对手取 --foe 舰队（默认 RC-412 构造档的海盗 1061）。
var _save: String = ""
var _foe: int = 1061
## 出海停船的世界格（里斯本外海）。
var _at: Vector2i = Vector2i(118, 358)
var _main: GameMain
var _file: FileAccess
var _slow: Array[String] = []


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--data":
				_directory = value
			"--out":
				_output = value
			"--battles":
				_battles = value.to_int()
			"--hold":
				_hold = value.to_float()
			"--dwell":
				_dwell = value.to_float()
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--tier":
				_tier = value
			"--save":
				_save = value
			"--shot":
				_shot = value
			"--peek":
				_peek = true
				index -= 1
		index += 2
	_run.call_deferred()


func _run() -> void:
	_file = FileAccess.open(_output, FileAccess.WRITE)
	if _file == null:
		push_error("无法写入 " + _output)
		ToolQuit.quit(self, 2)
		return
	root.size = _size
	if _peek:
		var screen: Rect2i = DisplayServer.screen_get_usable_rect()
		root.position = screen.end - Vector2i(40, 40)
	Hd2dStage.preferred_tier = (
		Hd2dStage.TIER_HIGH
		if _tier == "high"
		else (Hd2dStage.TIER_LOW if _tier == "low" else Hd2dStage.TIER_MEDIUM)
	)
	# 逐帧日志：慢帧行（带分段）收进内存，不写盘。
	var log: FrameLog = FrameLog.new()
	log.name = "FrameLog"
	log.sink = func(line: String) -> void:
		if line.begins_with("SLOW "):
			_slow.append(line.substr(5))
	root.add_child(log)
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	# 不给 --data 时用组合根的默认内容目录（发布包内的数据）。
	if not _directory.is_empty():
		_main.content_directory = _directory
	# 注入数据：不放片头；标题流程用脚本交互选“结束”退出，之后自己开局（与 stage_hitch_probe 同法）。
	_main.injected_data = GameData.load_from(_main.content_directory)
	_main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(message: String) -> void: push_error(message)
	)
	root.add_child(_main)
	var deadline: int = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if _main.session != null and _main.session.phase == GameFlow.Phase.QUIT:
			break
	if _main.session == null:
		push_error("游戏未能装配会话")
		ToolQuit.quit(self, 1)
		return
	_new_session()
	await _enter_port(0)
	await _enter_sea(0)
	_write({"kind": "sea", "slow": _take_slow()})
	var failures: int = 0
	for round: int in _battles:
		var record: Dictionary = await _fight(round)
		_write(record)
		if not record.get("shown", false):
			failures += 1
		_main.switch_stage(GameFlow.Phase.SEA)
		await _wait(_dwell)
		_take_slow()
	_file.close()
	print("BATTLE_OPEN_DONE battles=%d failures=%d out=%s" % [_battles, failures, _output])
	ToolQuit.quit(self, 1 if failures > 0 else 0)


func _new_session() -> void:
	var data: GameData = GameData.load_from(_main.content_directory)
	var events: EventBus = EventBus.new()
	events.emitted.connect(_main._event)
	var session: GameSession = GameSession.new(data, _main.interaction, events)
	if not _save.is_empty():
		var root_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(_save))
		var save_root: Dictionary = root_value
		var raw: Dictionary = save_root["state"]
		session.adopt(GameState.from_dict(raw))
	else:
		session.adopt(GameState.new_game(data, 0))
		var hero: Dictionary = data.selectable_heroes()[0]
		var hero_id: int = hero["id"]
		session.ctx.state.player.hero_id = hero_id
		session.ctx.state.meta.hero = hero_id
		NewGameFlow.commit(session)
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, EventBus.new())
	session.ending_presenter = _main._present_ending
	_main.session = session
	_main.presentation.attach_session(session)
	_main.combat_host.configure(
		session, _main.interaction, _main.ui, ArtResolver.new(_main.content_directory)
	)
	_main.combat_host.speed = 1.0


func _enter_port(port_id: int) -> void:
	var state: GameState = _main.session.ctx.state
	state.world.current_port_id = port_id
	_main.switch_stage(GameFlow.Phase.PORT)
	await _wait(_dwell)


## 照组合根出海的口径：底板盖着切海上（app.phase_changed 走 _event，含底板与补拍）。
func _enter_sea(port_id: int) -> void:
	var state: GameState = _main.session.ctx.state
	var port: PortDef = _main.session.ctx.data.port(port_id)
	var player: Fleet = state.player_fleet()
	state.world.current_port_id = -1
	# 停在港外海面（与 RC-412 构造档同一格：里斯本外海 118,358）；港格本身摆不进战场（combat.flagship_unprojectable）。
	player.world_x = _at.x if port_id == 0 else port.world_x
	player.world_y = _at.y if port_id == 0 else port.world_y
	var world: WorldService = _main.session.ctx.services.world
	world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
	var started: int = Time.get_ticks_usec()
	_main.session.ctx.events.emit(&"app.phase_changed", {"phase": GameFlow.Phase.SEA})
	_write({"kind": "enter_sea_sync_ms", "ms": (Time.get_ticks_usec() - started) / 1000.0})
	await _wait(_dwell)


func _fight(round: int) -> Dictionary:
	var session: GameSession = _main.session
	var state: GameState = session.ctx.state
	var player: Fleet = state.player_fleet()
	var target: Fleet = null
	if not _save.is_empty():
		target = state.fleet(_foe)
	else:
		for candidate: Fleet in state.fleets:
			if candidate != player and not candidate.ships.is_empty():
				target = candidate
				break
	var record: Dictionary = {"kind": "battle", "round": round, "shown": false}
	if target == null:
		push_error("没有可交战的舰队")
		return record
	var home: Vector2i = Vector2i(target.world_x, target.world_y)
	target.world_x = player.world_x
	target.world_y = player.world_y
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = player.uid
	setup.defender_fleet_uid = target.uid
	_take_slow()
	var frames: Array[Dictionary] = []
	var finished: Array[bool] = [false]
	var task: Callable = func() -> void:
		var outcome: BattleOutcome = await (
			(session.ctx.services.combat as CombatService).run_battle(session.ctx, setup)
		)
		record["outcome"] = int(outcome.kind) if outcome != null else -1
		finished[0] = true
	var walker: UiWalker = UiWalker.new(_main, self, &"mouse")
	var opened_at: Array[int] = [-1]
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		if _main.interaction.battle_view != null and opened_at[0] < 0:
			opened_at[0] = Time.get_ticks_msec()
		var held: bool = (
			opened_at[0] >= 0 and Time.get_ticks_msec() - opened_at[0] >= int(_hold * 1000.0)
		)
		if opened_at[0] < 0:
			return {"op": UiWalker.YES} if w.kind() == &"confirm" else {"op": UiWalker.CANCEL}
		if not held:
			return {"op": UiWalker.CALL, "call": _one_frame}
		if not _shot.is_empty() and not FileAccess.file_exists(_shot):
			root.get_texture().get_image().save_png(_shot)
		_main.combat_host.speed = 0.0
		return {"op": UiWalker.YES} if w.kind() == &"confirm" else {"op": UiWalker.CANCEL}
	var sampler: Callable = func() -> void:
		var last: int = Time.get_ticks_usec()
		while not finished[0]:
			await process_frame
			var now: int = Time.get_ticks_usec()
			frames.append({"ms": (now - last) / 1000.0, "phase": _cover_phase()})
			last = now
	sampler.call()
	record["walk_done"] = await walker.run(task, policy, int((_hold + 3.0) * 60.0))
	record["issues"] = walker.issues.slice(-3)
	record["trail"] = walker.trail.slice(0, 6)
	record["diagnostics"] = Diagnostics.history().slice(-5).map(
		func(item: Dictionary) -> String: return "%s:%s" % [item["level"], item["code"]]
	)
	finished[0] = true
	record["shown"] = opened_at[0] >= 0
	record["terrain"] = _terrain_timing()
	record.merge(_summarize(frames))
	record["slow"] = _take_slow()
	_main.combat_host.clear()
	_main.combat_host.speed = 1.0
	target.world_x = home.x
	target.world_y = home.y
	return record


## 地形搭建各段（毫秒，从 build 起算）：区块资源载完、后台作业算完、主线程装配完；后台作业各段耗时。
func _terrain_timing() -> Dictionary:
	var view: Node = _main.combat_host.battle
	if view == null or not (&"terrain" in view):
		return {}
	var raw: Variant = view.get(&"terrain")
	if not raw is BattleTerrain:
		return {}
	var terrain: BattleTerrain = raw
	if not terrain.timing.has("build_usec"):
		return {}
	var base: int = terrain.timing["build_usec"]
	var result: Dictionary = {}
	for key: String in terrain.timing:
		var value: int = terrain.timing[key]
		result[key.replace("_usec", "_ms")] = (
			(value - base) / 1000.0 if not key.begins_with("job_") else value / 1000.0
		)
	return result


## 转场静帧状态：covered 静帧全盖着，fading 正在淡出，none 没有静帧。
func _cover_phase() -> String:
	var fade: SceneCrossfade = (
		_main.combat_host.get_node_or_null("SceneCrossfade") as SceneCrossfade
	)
	if fade == null or not is_instance_valid(fade.cover_rect):
		return "none"
	return "covered" if fade.cover_rect.modulate.a >= 0.999 else "fading"


func _summarize(frames: Array[Dictionary]) -> Dictionary:
	var covered_max: float = 0.0
	var covered_total: float = 0.0
	var fading_total: float = 0.0
	var visible: Array[float] = []
	var seen_cover: bool = false
	var open_ms: float = 0.0
	for item: Dictionary in frames:
		var ms: float = item["ms"]
		var phase: String = item["phase"]
		if phase == "covered":
			if not seen_cover:
				open_ms = ms  # 静帧挂上的那一帧就是开场同步搭建那一帧
			seen_cover = true
			covered_max = maxf(covered_max, ms)
			covered_total += ms
		else:
			if phase == "fading":
				fading_total += ms
			if seen_cover and visible.size() < VISIBLE_FRAMES:
				visible.append(ms)
	var visible_max: float = 0.0
	for ms: float in visible:
		visible_max = maxf(visible_max, ms)
	return {
		"open_frame_ms": open_ms,
		"covered_max_ms": covered_max,
		"covered_total_ms": covered_total,
		"fading_total_ms": fading_total,
		"covered_frames":
		frames.filter(func(f: Dictionary) -> bool: return f["phase"] == "covered").size(),
		"visible_60_max_ms": visible_max,
		"visible_counted": visible.size(),
	}


func _take_slow() -> Array[String]:
	var rows: Array[String] = _slow.duplicate()
	_slow.clear()
	return rows


func _one_frame() -> void:
	await process_frame


func _wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func _write(row: Dictionary) -> void:
	_file.store_line(JSON.stringify(row))
	_file.flush()
