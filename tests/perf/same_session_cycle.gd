# 验收：无（泄漏排查 11-22 主导要的对照：同一会话里反复进出城市与海上，非业务验收）
# soak_slice.gd 每圈重建会话，查出三个逐圈涨的静态缓存；本夹具只开一局、不重建会话，
# 按圈在港口（--ports 轮换）与海上之间切换，每圈回到海上后采样内存、对象数与静态容器长度。
# 圈行格式与 soak_slice.gd 相同（kind=lap、released、census、elapsed_s），可直接用 soak_summary.py 汇总。
# 用法（--headless 也能跑，只看内存）：
#   godot --headless --path <repo> --script res://tests/perf/same_session_cycle.gd --
#     --data <本次内容目录> --minutes 5 --out <输出.jsonl> [--ports 0,1,26] [--dwell 3] [--battle]
# --battle：每圈出海后与一支非玩家舰队打一场海战（UiWalker 点 12 下后撤退），回海上再采样。
extends SceneTree

const MONITORS: Dictionary = {
	"static_memory": Performance.MEMORY_STATIC,
	"static_memory_max": Performance.MEMORY_STATIC_MAX,
	"video_memory": Performance.RENDER_VIDEO_MEM_USED,
	"objects": Performance.OBJECT_COUNT,
	"resources": Performance.OBJECT_RESOURCE_COUNT,
	"nodes": Performance.OBJECT_NODE_COUNT,
	"orphan_nodes": Performance.OBJECT_ORPHAN_NODE_COUNT,
}

var _directory: String = OS.get_environment("NEWKOUKAI2_DATA")
var _output: String = "user://same_session_cycle.jsonl"
var _minutes: float = 5.0
var _dwell: float = 3.0
## 默认与轮换的三港循环同港：里斯本 0、塞维利亚 1、休达 26（城市缓存要在这几港才建得出来）。
var _ports: Array[int] = [0, 1, 26]
## 每圈出海后再进出一次海战（同一会话，不重建）。
var _battle: bool = false
## 本圈海战记录：shown（海战视图出现过）、finished（run_battle 返回）、kind、frames。
var _last_battle: Dictionary = {}
var _census: PerfStaticCensus = PerfStaticCensus.new()
var _file: FileAccess
var _main: GameMain


func _initialize() -> void:
	var original_cache: String = OS.get_user_data_dir().path_join("shader_cache")
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-perf/%s-%d-%d" % ["cycle", OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	_mirror_directories(original_cache, OS.get_user_data_dir().path_join("shader_cache"))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		if args[index] == "--battle":
			_battle = true
			index += 1
			continue
		if args[index] not in ["--data", "--out", "--minutes", "--ports", "--dwell"]:
			push_error("未知参数：" + args[index])
			ToolQuit.quit(self, 2)
			return
		if index + 1 >= args.size():
			push_error("参数缺值：" + args[index])
			ToolQuit.quit(self, 2)
			return
		var value: String = args[index + 1]
		match args[index]:
			"--data":
				_directory = value
			"--out":
				_output = value
			"--minutes":
				_minutes = value.to_float()
			"--dwell":
				_dwell = value.to_float()
			"--ports":
				_ports.clear()
				for item: String in value.split(","):
					_ports.append(item.to_int())
		index += 2
	if _directory.is_empty():
		push_error("必须用 --data 指定本次构建的内容目录")
		ToolQuit.quit(self, 2)
		return
	_run.call_deferred()


func _mirror_directories(source: String, target: String) -> void:
	DirAccess.make_dir_recursive_absolute(target)
	for child: String in DirAccess.get_directories_at(source):
		_mirror_directories(source.path_join(child), target.path_join(child))


func _run() -> void:
	_file = FileAccess.open(_output, FileAccess.WRITE)
	if _file == null:
		push_error("无法写入 " + _output)
		ToolQuit.quit(self, 2)
		return
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.content_directory = _directory
	root.add_child(_main)
	var deadline: int = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if _main.session != null and _main.stage != null:
			break
	if _main.session == null:
		push_error("游戏未能装配会话")
		ToolQuit.quit(self, 1)
		return
	# 只开这一局：之后每圈都在同一会话里切舞台（与 UI 走查底座同口径，用 main 的真实交互）。
	_new_session()
	_census.scan()
	var started: int = Time.get_ticks_msec()
	var stop_at: int = started + int(_minutes * 60000.0)
	_write({"kind": "start", "mode": "same_session", "ports": _ports, "sample": _sample()})
	var lap: int = 0
	var failures: int = 0
	while Time.get_ticks_msec() < stop_at:
		var lap_started: int = Time.get_ticks_msec()
		Diagnostics.clear()
		_last_battle = {}
		var port_id: int = _ports[lap % _ports.size()]
		await _enter_port(port_id)
		var peak: Dictionary = _sample()
		var city_view: Node = _main.interaction.city_view
		var view_script: Script = null
		if city_view != null:
			var attached: Object = city_view.get_script()
			view_script = attached as Script
		var city: Dictionary = {
			"port": _main.session.ctx.state.world.current_port_id,
			"view": view_script.resource_path.get_file() if view_script != null else "",
			"background_build":
			(city_view as CityViewBase).background_build if city_view is CityViewBase else false,
		}
		await _enter_sea(port_id)
		if _battle:
			await _fight()
			_main.switch_stage(GameFlow.Phase.SEA)
			await _wait(1.0)
		await process_frame
		await process_frame
		var codes: Array[String] = []
		for issue: Dictionary in Diagnostics.history():
			codes.append("%s:%s" % [issue["level"], issue["code"]])
		var code: int = 0
		if _battle and not _last_battle.get("shown", false):
			code = 1
			failures += 1
			push_error("第 %d 圈海战没打起来：%s" % [lap, _last_battle])
		_write(
			{
				"kind": "lap",
				"lap": lap,
				"scenario": "same_session_port_%d" % port_id,
				"code": code,
				"diagnostic_errors": [],
				"diagnostics": codes,
				"battle": _last_battle,
				"city": city,
				"lap_ms": Time.get_ticks_msec() - lap_started,
				"elapsed_s": (Time.get_ticks_msec() - started) / 1000.0,
				"peak": peak,
				"released": _sample(),
				"census": _census.measure(),
			}
		)
		lap += 1
	_write(
		{
			"kind": "end",
			"laps": lap,
			"failures": failures,
			"elapsed_s": (Time.get_ticks_msec() - started) / 1000.0
		}
	)
	_file.close()
	print("SAME_SESSION_DONE laps=%d failures=%d out=%s" % [lap, failures, _output])
	ToolQuit.quit(self, 1 if failures > 0 else 0)


func _new_session() -> void:
	var data: GameData = GameData.load_from(_main.content_directory)
	var events: EventBus = EventBus.new()
	events.emitted.connect(_main._event)
	var session: GameSession = GameSession.new(data, _main.interaction, events)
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
	_main.combat_host.speed = 0.0


## 与 tests/visual/capture_ui_consistency.gd 的海战段同法：找一支非玩家舰队开打，点几下后撤退。
func _fight() -> void:
	var session: GameSession = _main.session
	var state: GameState = session.ctx.state
	var target: Fleet = null
	for candidate: Fleet in state.fleets:
		if candidate != state.player_fleet() and not candidate.ships.is_empty():
			target = candidate
			break
	if target == null:
		push_warning("没有可交战的舰队，跳过海战")
		return
	var home_x: int = state.player_fleet().world_x
	var home_y: int = state.player_fleet().world_y
	state.player_fleet().world_x = target.world_x
	state.player_fleet().world_y = target.world_y
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = state.player_fleet().uid
	setup.defender_fleet_uid = target.uid
	var walker: UiWalker = UiWalker.new(_main, self, &"mouse")
	var record: Dictionary = {"shown": false, "finished": false, "kind": -1, "steps": 0}
	# 不提前停走查（提前停会留下没收尾的海战，下一场 run_battle 被拒：combat.invalid_entry）；
	# 先点几下指令，之后一律取消／撤退，直到海战结束。
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		var counted: int = record["steps"]
		record["steps"] = counted + 1
		if _main.interaction.battle_view != null:
			record["shown"] = true
		var steps: int = record["steps"]
		if w.kind() == &"combat" and steps <= 12:
			var values: Array[int] = w.combat_values()
			var pick: int = (
				values[IntOps.div_trunc(steps, 2) % values.size()] if not values.is_empty() else 0
			)
			return (
				{"op": UiWalker.PICK, "value": pick} if steps % 2 == 1 else {"op": UiWalker.CANCEL}
			)
		return (
			{"op": UiWalker.YES}
			if w.kind() == &"confirm" and steps > 12
			else {"op": UiWalker.CANCEL}
		)
	var task: Callable = func() -> void:
		var outcome: BattleOutcome = await (
			(session.ctx.services.combat as CombatService).run_battle(session.ctx, setup)
		)
		record["finished"] = true
		record["kind"] = int(outcome.kind) if outcome != null else -1
		record["result_code"] = outcome.result_code if outcome != null else -1
	record["walk_done"] = await walker.run(task, policy, 6000)
	record["issues"] = walker.issues.slice(-3)
	_last_battle = record
	_main.combat_host.clear()
	state.player_fleet().world_x = home_x
	state.player_fleet().world_y = home_y


func _enter_port(port_id: int) -> void:
	var state: GameState = _main.session.ctx.state
	if state.port(port_id) != null:
		state.world.current_port_id = port_id
	_main.switch_stage(GameFlow.Phase.PORT)
	var city: CityViewBase = _main.interaction.city_view as CityViewBase
	if city != null:
		city.enter(state.world.current_port_id, _main.session.ctx.services.city.get_walk_state())
	await _wait(_dwell)


## 出港：船停到该港港格，切海上，停留 dwell 秒。
func _enter_sea(port_id: int) -> void:
	var state: GameState = _main.session.ctx.state
	var port: PortDef = _main.session.ctx.data.port(port_id)
	var player: Fleet = state.player_fleet()
	state.world.current_port_id = -1
	if port != null:
		player.world_x = port.world_x
		player.world_y = port.world_y
	var world: WorldService = _main.session.ctx.services.world
	world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
	_main.switch_stage(GameFlow.Phase.SEA)
	await _wait(_dwell)


func _wait(seconds: float) -> void:
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func _sample() -> Dictionary:
	var result: Dictionary = {}
	for key: String in MONITORS:
		var monitor: int = MONITORS[key]
		result[key] = Performance.get_monitor(monitor as Performance.Monitor)
	return result


func _write(row: Dictionary) -> void:
	_file.store_line(JSON.stringify(row))
	_file.flush()
