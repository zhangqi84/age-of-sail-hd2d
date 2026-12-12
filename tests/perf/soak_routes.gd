# 验收：无（#326 线 4 长时运行夹具：非业务验收，只记录内存、对象数与错误随时间的变化）。
# 用现有无头路线推进器 RouteDriver 循环跑六条主线路线，每跑完一条记一行 JSON。
# 用法：godot --headless --path <repo> --script res://tests/perf/soak_routes.gd --
#   --data <本次内容目录> --minutes 120 --out <输出.jsonl> [--routes joao,otto]
# 每条路线新建 GameSession，跑完即丢弃；内存或对象数随圈数单调上涨即提示泄漏。
extends SceneTree

const ROUTES: Array[String] = ["joao", "catalina", "otto", "ernst", "pieter", "al"]
const MONITORS: Dictionary = {
	"static_memory": Performance.MEMORY_STATIC,
	"static_memory_max": Performance.MEMORY_STATIC_MAX,
	"objects": Performance.OBJECT_COUNT,
	"resources": Performance.OBJECT_RESOURCE_COUNT,
	"nodes": Performance.OBJECT_NODE_COUNT,
	"orphan_nodes": Performance.OBJECT_ORPHAN_NODE_COUNT,
}

var _directory: String = OS.get_environment("NEWKOUKAI2_DATA")
var _minutes: float = 120.0
var _output: String = "user://soak_routes.jsonl"
var _routes: Array[String] = ROUTES.duplicate()


func _initialize() -> void:
	# 与 GUT 启动钩子同样隔离 user://，不读写玩家真实的偏好与存档。
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-perf/%s-%d-%d" % ["soak", OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		if (
			args[index] not in ["--data", "--minutes", "--out", "--routes"]
			or index + 1 >= args.size()
		):
			push_error("未知参数或缺值：" + args[index])
			quit(2)
			return
		var value: String = args[index + 1]
		match args[index]:
			"--data":
				_directory = value
			"--minutes":
				_minutes = value.to_float()
			"--out":
				_output = value
			"--routes":
				_routes.assign(value.split(",", false))
		index += 2
	_run.call_deferred()


func _run() -> void:
	var data: GameData = GameData.load_from(_directory) if not _directory.is_empty() else null
	if data == null:
		push_error("必须用 --data 指定本次构建的内容目录")
		quit(2)
		return
	var file: FileAccess = FileAccess.open(_output, FileAccess.WRITE)
	if file == null:
		push_error("无法写入 " + _output)
		quit(2)
		return
	var started: int = Time.get_ticks_msec()
	var deadline: int = started + int(_minutes * 60000.0)
	var lap: int = 0
	var failures: int = 0
	_write(file, {"kind": "start", "routes": _routes, "minutes": _minutes, "sample": _sample()})
	while Time.get_ticks_msec() < deadline:
		for route: String in _routes:
			var scenario: Dictionary = JSON.parse_string(
				PackFiles.read_text("res://tests/scenarios/route_%s.json" % route)
			)
			var route_started: int = Time.get_ticks_msec()
			var driver: RouteDriver = RouteDriver.new(scenario)
			var code: int = await driver.run(data, _directory)
			var errors: Array[String] = []
			for issue: Dictionary in Diagnostics.history():
				if issue["level"] == &"error":
					errors.append(str(issue["code"]))
			failures += 1 if code != 0 else 0
			var row: Dictionary = {
				"kind": "route",
				"lap": lap,
				"route": route,
				"code": code,
				"status": driver.status,
				"problems": driver.problems,
				"diagnostic_errors": errors,
				"route_ms": Time.get_ticks_msec() - route_started,
				"peak": _sample(),
			}
			driver = null
			# 丢弃会话并等一帧，让节点与资源真正回收后再采样；released 序列反映泄漏趋势。
			await process_frame
			row["elapsed_s"] = (Time.get_ticks_msec() - started) / 1000.0
			row["released"] = _sample()
			_write(file, row)
			if Time.get_ticks_msec() >= deadline:
				break
		lap += 1
	_write(
		file,
		{
			"kind": "end",
			"laps": lap,
			"failures": failures,
			"elapsed_s": (Time.get_ticks_msec() - started) / 1000.0,
			"sample": _sample()
		}
	)
	file.close()
	print("SOAK_DONE laps=%d failures=%d out=%s" % [lap, failures, _output])
	quit(1 if failures > 0 else 0)


func _sample() -> Dictionary:
	var result: Dictionary = {}
	for key: String in MONITORS:
		var monitor: int = MONITORS[key]
		result[key] = Performance.get_monitor(monitor as Performance.Monitor)
	return result


func _write(file: FileAccess, row: Dictionary) -> void:
	file.store_line(JSON.stringify(row))
	file.flush()
