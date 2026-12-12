# 验收：无（M7-2、M7-4、HD2D-12 舞台帧时间夹具：非业务验收，只记录真实战局里静止画面的帧时间）。
# 用构造场景（默认 joao_constructed_duel：港口、海上、海战、单挑都会经过）跑真实流程，
# 按 ScenarioViewHarness 挂上阶段视图；每种输入（--holds）第一次等玩家应答时停下，先热身再逐帧计时，
# 然后照常应答继续。frame_bench.gd 管标题、剧情、结局；海战、单挑必须有真实战局，所以放这里。
# 用法（必须带窗口）：
#   godot --path <repo> --script res://tests/perf/scene_frame_bench.gd --
#     --data <本次内容目录> --size 1920x1080 --out <输出.json>
#     [--views hd2d|release] [--scenario <场景 JSON>]
#     [--tier low|medium|high]（旧参数 --ui-skin 照收、忽略：只剩 hd 皮肤）
#     [--holds city_input,sea_input,battle_input,duel_input]
#     [--seconds 10] [--warmup 2] [--no-vsync] [--vram]
# 交付门槛（2026-11-22）：报告每行另有 1% 低帧与最差帧时间，并记垂直同步、帧率上限（见 PerfFrameStats）。
# --vram：每个舞台测完帧后用 VramProbe 记显存分项（引擎计数与贴图、网格估算明细），写进报告的 vram 字段。
extends "res://tests/scenarios/scenario_runner.gd"

const DEFAULT_SCENARIO: String = "res://tests/scenarios/joao_constructed_duel.json"
const BUDGET_USEC: int = 16667
const STAGE_NAMES: Dictionary = {
	"city_input": "port",
	"sea_input": "sea",
	"battle_input": "battle",
	"duel_input": "duel",
	"show_text": "dialogue",
}

var _scenario_file: String = DEFAULT_SCENARIO
var _views: String = "hd2d"
var _pixels: Vector2i = Vector2i(1920, 1080)
var _output: String = "user://scene_frame_bench.json"
var _seconds: float = 10.0
var _warmup: float = 2.0
var _vsync: bool = true
var _vram: bool = false
var _tier: String = "high"
## 默认与发布包一致用 hd 皮肤（#461）：HD 海战、单挑面板只在 hd 下挂上，画面覆盖范围不同。
var _holds: Array[String] = ["city_input", "sea_input", "battle_input", "duel_input"]
var _period_usec: int = BUDGET_USEC
var _rows: Array[Dictionary] = []


func _initialize() -> void:
	var original_cache: String = OS.get_user_data_dir().path_join("shader_cache")
	# 与 GUT 启动钩子同样隔离 user://，不读写玩家真实的偏好与存档。
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-perf/%s-%d-%d" % ["scene", OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	_mirror_directories(original_cache, OS.get_user_data_dir().path_join("shader_cache"))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		if args[index] == "--no-vsync":
			_vsync = false
			index += 1
			continue
		if args[index] == "--vram":
			_vram = true
			index += 1
			continue
		if (
			(
				args[index]
				not in [
					"--data",
					"--size",
					"--out",
					"--views",
					"--scenario",
					"--tier",
					"--ui-skin",
					"--holds",
					"--seconds",
					"--warmup"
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
			"--size":
				var parts: PackedStringArray = value.split("x")
				_pixels = Vector2i(parts[0].to_int(), parts[1].to_int())
			"--out":
				_output = value
			"--views":
				_views = value
			"--scenario":
				_scenario_file = value
			"--tier":
				_tier = value
			"--ui-skin":
				if value != "hd":
					push_warning("--ui-skin 已随像素皮肤退役，忽略：" + value)
			"--holds":
				_holds.assign(value.split(","))
			"--seconds":
				_seconds = value.to_float()
			"--warmup":
				_warmup = value.to_float()
		index += 2
	if DisplayServer.get_name() == "headless" or OS.get_environment("NEWKOUKAI2_DATA").is_empty():
		push_error("必须带窗口运行，并用 --data 指定本次构建的内容目录")
		quit(2)
		return
	OS.set_environment("NEWKOUKAI2_VIEWS", _views)
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(_tier, Hd2dStage.TIER_HIGH)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_pixels)
	DisplayServer.window_set_position(DisplayServer.screen_get_usable_rect().position)
	if not _vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	var refresh: float = DisplayServer.screen_get_refresh_rate()
	_period_usec = int(1000000.0 / refresh) if refresh > 0.0 else BUDGET_USEC
	input_hold = _hold
	run.call_deferred(_scenario_file)


func _mirror_directories(source: String, target: String) -> void:
	DirAccess.make_dir_recursive_absolute(target)
	for child: String in DirAccess.get_directories_at(source):
		_mirror_directories(source.path_join(child), target.path_join(child))


## 每种输入只在第一次等应答时测；其余应答立即放行。
func _hold(expected: String) -> void:
	var kind: String = expected.get_slice(":", 0)
	if kind not in _holds:
		return
	_holds.erase(kind)
	var row: Dictionary = await _measure()
	row["stage"] = STAGE_NAMES.get(kind, kind)
	row["expected"] = expected
	row["view"] = _view_script()
	if _vram:
		var vram: Dictionary = VramProbe.report(root)
		var stage: String = row["stage"]
		VramProbe.print_report(stage, vram)
		row["vram"] = vram
	_rows.append(row)


func _view_script() -> String:
	if not is_instance_valid(view_harness):
		return ""
	for node: Node in [view_harness.combat.duel, view_harness.combat.battle]:
		if is_instance_valid(node) and node.is_inside_tree():
			return node.get_script().resource_path
	if is_instance_valid(view_harness.stage):
		var view: Node = view_harness.stage.get_node_or_null("View")
		if view != null and view.get_script() != null:
			return view.get_script().resource_path
	return ""


func _measure() -> Dictionary:
	var warm_until: int = Time.get_ticks_msec() + int(_warmup * 1000.0)
	while Time.get_ticks_msec() < warm_until:
		await process_frame
	var samples: PackedInt64Array = []
	var stop_at: int = Time.get_ticks_usec() + int(_seconds * 1000000.0)
	var last: int = Time.get_ticks_usec()
	while last < stop_at:
		await process_frame
		var now: int = Time.get_ticks_usec()
		samples.append(now - last)
		last = now
	var row: Dictionary = PerfFrameStats.summarize(samples, _period_usec)
	(
		row
		. merge(
			{
				"pixels": [root.size.x, root.size.y],
				"static_memory": Performance.get_monitor(Performance.MEMORY_STATIC),
				"video_memory": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
				"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			},
			true
		)
	)
	return row


## 场景跑完：写报告。没测到的输入（场景里没出现）列在 missing，退出码记场景本身的结果。
func done(code: int) -> void:
	var report: Dictionary = PerfFrameStats.environment()
	(
		report
		. merge(
			{
				"scenario": _scenario_file,
				"views": _views,
				"quality_tier": Hd2dStage.preferred_tier,
				"ui_skin": "hd",
				"requested_pixels": [_pixels.x, _pixels.y],
				"seconds": _seconds,
				"warmup": _warmup,
				"scenario_code": code,
				"stages": _rows,
				"missing": _holds,
			},
			true
		)
	)
	var file: FileAccess = FileAccess.open(_output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ", false) + "\n")
	file.close()
	for row: Dictionary in _rows:
		print(PerfFrameStats.line("SCENE_FRAME_BENCH", row))
	quit(code)
