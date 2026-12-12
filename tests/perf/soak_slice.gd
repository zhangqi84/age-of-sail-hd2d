# 验收：无（#326 线 4 长时运行夹具：非业务验收，只记录帧时间、内存曲线与错误）。
# 用若昂切片场景（默认 joao_loop_ceuta_seville：里斯本、塞维利亚、休达三港循环）在真实流程里
# 反复自动推进，按 ScenarioViewHarness 挂上阶段视图；每圈结束丢弃会话后采样，判断有无泄漏。
# 用法（带窗口才有真实帧时间；--headless 也能跑，只看内存与错误）：
#   godot --path <repo> --script res://tests/perf/soak_slice.gd --
#     --data <本次内容目录> --minutes 120 --out <输出.jsonl>
#     [--views hd2d|release] [--scenario <场景 JSON>] [--size 1920x1080]
# 每圈校验场景检查点：内容或规则让场景失配时记为失败并继续下一圈。
# 交付门槛（2026-11-22）：--scenarios a,b,c 按圈轮换场景；--rotation 用门槛轮换
# （若昂三港循环 → 构造海战 → 构造单挑），覆盖城市↔海上↔海战↔单挑。每圈的场景记在 lap 行的 scenario 字段。
# --census：每圈释放后统计 core/、game/ 里所有 static var 容器（字典、数组、打包数组）的长度，写进 lap 行的
# census 字段（只记非空项），用于定位逐圈增长的缓存（泄漏排查，11-22）。
extends "res://tests/scenarios/scenario_runner.gd"

const DEFAULT_SCENARIO: String = "res://tests/scenarios/joao_loop_ceuta_seville.json"
## 门槛轮换：港口与海上（交易、三港）、海战、单挑各一圈，依次循环。
const GATE_ROTATION: Array[String] = [
	"res://tests/scenarios/joao_loop_ceuta_seville.json",
	"res://tests/scenarios/joao_constructed_battle.json",
	"res://tests/scenarios/joao_constructed_duel.json",
]
const MONITORS: Dictionary = {
	"static_memory": Performance.MEMORY_STATIC,
	"static_memory_max": Performance.MEMORY_STATIC_MAX,
	"video_memory": Performance.RENDER_VIDEO_MEM_USED,
	"objects": Performance.OBJECT_COUNT,
	"resources": Performance.OBJECT_RESOURCE_COUNT,
	"nodes": Performance.OBJECT_NODE_COUNT,
	"orphan_nodes": Performance.OBJECT_ORPHAN_NODE_COUNT,
}

var _scenario_file: String = DEFAULT_SCENARIO
## 按圈轮换的场景；只有一项时每圈同一场景。
var _scenarios: Array[String] = []
var _current: String = ""
var _census: bool = false
var _statics: PerfStaticCensus = PerfStaticCensus.new()
var _minutes: float = 120.0
var _output: String = "user://soak_slice.jsonl"
var _pixels: Vector2i = Vector2i(1920, 1080)
var _file: FileAccess
var _started: int = 0
var _deadline: int = 0
var _lap: int = 0
var _failures: int = 0
var _lap_started: int = 0
var _last_frame: int = 0
var _frames: PackedInt64Array = []
var _all_frames: PackedInt64Array = []


func _initialize() -> void:
	var original_cache: String = OS.get_user_data_dir().path_join("shader_cache")
	# 与 GUT 启动钩子同样隔离 user://，不读写玩家真实的偏好与存档。
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-perf/%s-%d-%d" % ["slice", OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	# 引擎启动时已按原 user:// 建好着色器缓存子目录；只镜像目录结构，否则写缓存报错。
	_mirror_directories(original_cache, OS.get_user_data_dir().path_join("shader_cache"))
	var views: String = "hd2d"
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		if args[index] == "--census":
			_census = true
			index += 1
			continue
		if args[index] == "--rotation":
			_scenarios.assign(GATE_ROTATION)
			index += 1
			continue
		if (
			(
				args[index]
				not in [
					"--data", "--minutes", "--out", "--views", "--scenario", "--scenarios", "--size"
				]
			)
			or index + 1 >= args.size()
		):
			push_error("未知参数或缺值：" + args[index])
			quit(2)
			return
		var value: String = args[index + 1]
		match args[index]:
			"--data":
				OS.set_environment("NEWKOUKAI2_DATA", value)
			"--minutes":
				_minutes = value.to_float()
			"--out":
				_output = value
			"--views":
				views = value
			"--scenario":
				_scenario_file = value
			"--scenarios":
				_scenarios.assign(value.split(","))
			"--size":
				var parts: PackedStringArray = value.split("x")
				_pixels = Vector2i(parts[0].to_int(), parts[1].to_int())
		index += 2
	if OS.get_environment("NEWKOUKAI2_DATA").is_empty():
		push_error("必须用 --data 指定本次构建的内容目录")
		quit(2)
		return
	OS.set_environment("NEWKOUKAI2_VIEWS", views)
	if _scenarios.is_empty():
		_scenarios.assign([_scenario_file])
	for scenario: String in _scenarios:
		if not FileAccess.file_exists(scenario):
			push_error("场景不存在：" + scenario)
			quit(2)
			return
	_file = FileAccess.open(_output, FileAccess.WRITE)
	if _file == null:
		push_error("无法写入 " + _output)
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(_pixels)
		DisplayServer.window_set_position(DisplayServer.screen_get_usable_rect().position)
	_started = Time.get_ticks_msec()
	_deadline = _started + int(_minutes * 60000.0)
	_write(
		{
			"kind": "start",
			"scenario": _scenarios[0],
			"scenarios": _scenarios,
			"views": views,
			"minutes": _minutes,
			"display": DisplayServer.get_name(),
			"renderer": RenderingServer.get_current_rendering_method(),
			"driver": RenderingServer.get_current_rendering_driver_name(),
			"adapter": RenderingServer.get_video_adapter_name(),
			"refresh_hz": DisplayServer.screen_get_refresh_rate(),
			"vsync": DisplayServer.window_get_vsync_mode(),
			"engine": Engine.get_version_info().get("string", ""),
			"sample": _sample(),
		}
	)
	if _census:
		_statics.scan()
	process_frame.connect(_on_frame)
	_next_lap.call_deferred()


func _mirror_directories(source: String, target: String) -> void:
	DirAccess.make_dir_recursive_absolute(target)
	for child: String in DirAccess.get_directories_at(source):
		_mirror_directories(source.path_join(child), target.path_join(child))


func _on_frame() -> void:
	var now: int = Time.get_ticks_usec()
	if _last_frame > 0:
		_frames.append(now - _last_frame)
	_last_frame = now


func _next_lap() -> void:
	Diagnostics.clear()
	_frames = PackedInt64Array()
	_last_frame = 0
	_lap_started = Time.get_ticks_msec()
	_current = _scenarios[_lap % _scenarios.size()]
	run(_current)


## 覆盖运行器的单场景结束：记一圈，释放会话后采样，时间未到就再跑一圈。
func done(code: int) -> void:
	var errors: Array[String] = []
	for issue: Dictionary in Diagnostics.history():
		if issue["level"] == &"error":
			errors.append(str(issue["code"]))
	var frames: PackedInt64Array = _frames.duplicate()
	_all_frames.append_array(frames)
	var row: Dictionary = {
		"kind": "lap",
		"lap": _lap,
		"scenario": _current.get_file().get_basename(),
		"code": code,
		"diagnostic_errors": errors,
		"lap_ms": Time.get_ticks_msec() - _lap_started,
		"pixels": [root.size.x, root.size.y],
		"frames": _stats(frames),
		"peak": _sample(),
	}
	_failures += 1 if code != 0 else 0
	reset_run_state()
	# 等两帧让 queue_free 的视图与会话真正回收后再采样；released 序列反映泄漏趋势。
	await process_frame
	await process_frame
	row["elapsed_s"] = (Time.get_ticks_msec() - _started) / 1000.0
	row["released"] = _sample()
	if _census:
		row["census"] = _statics.measure()
	_write(row)
	_lap += 1
	if Time.get_ticks_msec() < _deadline:
		_next_lap.call_deferred()
		return
	_write(
		{
			"kind": "end",
			"laps": _lap,
			"failures": _failures,
			"elapsed_s": (Time.get_ticks_msec() - _started) / 1000.0,
			"frames": _stats(_all_frames),
			"sample": _sample(),
		}
	)
	_file.close()
	print("SOAK_SLICE_DONE laps=%d failures=%d out=%s" % [_lap, _failures, _output])
	quit(1 if _failures > 0 else 0)


func _stats(values: PackedInt64Array) -> Dictionary:
	if values.is_empty():
		return {"count": 0}
	var sorted: PackedInt64Array = values.duplicate()
	sorted.sort()
	var total: int = 0
	var long: int = 0
	for value: int in sorted:
		total += value
		long += 1 if value > 25000 else 0
	return {
		"count": sorted.size(),
		"mean_ms": total / 1000.0 / sorted.size(),
		"p50_ms": _quantile(sorted, 0.50),
		"p95_ms": _quantile(sorted, 0.95),
		"p99_ms": _quantile(sorted, 0.99),
		"max_ms": sorted[sorted.size() - 1] / 1000.0,
		"over_25ms_pct": 100.0 * long / sorted.size(),
	}


func _quantile(sorted: PackedInt64Array, fraction: float) -> float:
	return sorted[clampi(ceili(fraction * sorted.size()) - 1, 0, sorted.size() - 1)] / 1000.0


func _sample() -> Dictionary:
	var result: Dictionary = {}
	for key: String in MONITORS:
		var monitor: int = MONITORS[key]
		result[key] = Performance.get_monitor(monitor as Performance.Monitor)
	return result


func _write(row: Dictionary) -> void:
	_file.store_line(JSON.stringify(row))
	_file.flush()
