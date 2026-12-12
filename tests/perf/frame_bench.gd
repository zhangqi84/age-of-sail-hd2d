# 验收：无（#326 线 4 帧时间夹具：非业务验收，只记录真实窗口下的帧时间分布）。
# 装配真实 GameMain 与本次内容，依次停在标题、剧情演出、港口、海上、结局各舞台（--stages 可选），逐帧计时。
# HD2D-12 / M7-2：--view=hd2d 让港口、海上走 HD-2D 视图（交给 ViewSet 自己解析），--tier 选画质档位；
# 海战、单挑要真实战局，见 tests/perf/scene_frame_bench.gd。
# 默认保持游戏自身的垂直同步，按玩家实际体验统计掉帧（帧间隔超过 1.5 个刷新周期）；
# --no-vsync 关垂直同步，但 macOS 窗口模式下合成器仍可能按刷新率节流，结果只作参考。
# 用法（必须带窗口，不能 --headless）：
#   godot --path <repo> --script res://tests/perf/frame_bench.gd --
#     --data <本次内容目录> --size 1920x1080 --out <输出.json> [--seconds 10] [--warmup 2] [--no-vsync]
#     [--tier low|medium|high]（旧参数 --view=、--ui-skin= 照收，由组合根记诊断后忽略）
#     [--stages title,story,port,sea,sea_night,sea_storm,ending]
#     [--port 0,2,85,94]（港口舞台依次停在这些港口 ID；不给时停开局港）
#     [--probe]（只装配、设好窗口后打印一行 FRAME_BENCH_DISPLAY：屏幕尺寸、缩放、DPI、窗口尺寸、
#     根视口实际像素、刷新率、垂直同步，写报告后退出，不测帧；正式测前先跑一次定两档怎么跑）
# 交付门槛（2026-11-22）：报告每行另有 1% 低帧与最差帧时间，并记垂直同步、帧率上限（见 PerfFrameStats）。
# 海上三个舞台船在走（PerfSailDriver，RC-367）：报告行带 sail_steps、sail_cells，船没换过格就退出码 3。
# --size 为窗口像素尺寸（DisplayServer 的窗口尺寸即像素）；报告记根视口实际像素，与请求不符说明屏幕放不下。
extends SceneTree

const STAGES: Array[String] = ["title", "story", "port", "sea", "sea_night", "sea_storm", "ending"]
const PHASES: Dictionary = {
	"title": GameFlow.Phase.TITLE,
	"port": GameFlow.Phase.PORT,
	"sea": GameFlow.Phase.SEA,
	"sea_night": GameFlow.Phase.SEA,
	"sea_storm": GameFlow.Phase.SEA,
	"ending": GameFlow.Phase.ENDING,
}
const BUDGET_USEC: int = 16667
## 结局舞台的测量用规格：生涯结局（参数 0x10，若昂），正文用现代界面文案，只为让结局舞台画出来。
const ENDING_LINES: Array[String] = ["career.title", "career.retired", "stats.title", "stats.money"]

var _directory: String = OS.get_environment("NEWKOUKAI2_DATA")
var _pixels: Vector2i = Vector2i(1920, 1080)
var _output: String = "user://frame_bench.json"
var _seconds: float = 10.0
var _warmup: float = 2.0
var _vsync: bool = true
var _period_usec: int = BUDGET_USEC
var _stages: Array[String] = STAGES.duplicate()
var _tier: String = ""
## 港口舞台要测的港口 ID；空表示开局港（若昂为里斯本）。
var _ports: Array[int] = []
var _probe: bool = false
var _main: GameMain
## 海上舞台的开船驱动；其他舞台为 null。
var _sail: PerfSailDriver
var _sail_failed: bool = false


func _initialize() -> void:
	var original_cache: String = OS.get_user_data_dir().path_join("shader_cache")
	# 与 GUT 启动钩子同样隔离 user://，不读写玩家真实的偏好与存档。
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-perf/%s-%d-%d" % ["frame", OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	# 引擎启动时已按原 user:// 建好各着色器的缓存子目录，之后写缓存按新 user:// 解析；
	# 只镜像目录结构（不拷文件），否则引擎报写缓存失败。
	_mirror_directories(original_cache, OS.get_user_data_dir().path_join("shader_cache"))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		if args[index] == "--no-vsync":
			_vsync = false
			index += 1
			continue
		if args[index] == "--probe":
			_probe = true
			index += 1
			continue
		# 视图选择由 ViewSet.from_environment() 读同一份用户参数。
		if args[index].begins_with(ViewSet.OVERRIDE_PREFIX):
			index += 1
			continue
		# 界面皮肤由组合根的 UiSkin.configure_from_args() 读同一份用户参数。
		if args[index].begins_with("--ui-skin="):
			index += 1
			continue
		if (
			(
				args[index]
				not in [
					"--data",
					"--size",
					"--out",
					"--seconds",
					"--warmup",
					"--tier",
					"--stages",
					"--port"
				]
			)
			or index + 1 >= args.size()
		):
			push_error("未知参数或缺值：" + args[index])
			ToolQuit.quit(self, 2)
			return
		var value: String = args[index + 1]
		match args[index]:
			"--data":
				_directory = value
			"--size":
				var parts: PackedStringArray = value.split("x")
				_pixels = Vector2i(parts[0].to_int(), parts[1].to_int())
			"--out":
				_output = value
			"--seconds":
				_seconds = value.to_float()
			"--warmup":
				_warmup = value.to_float()
			"--tier":
				_tier = value
			"--stages":
				_stages.assign(value.split(","))
			"--port":
				for item: String in value.split(","):
					if not item.is_valid_int():
						push_error("港口 ID 要写整数：" + item)
						ToolQuit.quit(self, 2)
						return
					_ports.append(item.to_int())
		index += 2
	for stage: String in _stages:
		if stage not in STAGES:
			push_error("未知舞台：" + stage)
			ToolQuit.quit(self, 2)
			return
	_run.call_deferred()


func _mirror_directories(source: String, target: String) -> void:
	DirAccess.make_dir_recursive_absolute(target)
	for child: String in DirAccess.get_directories_at(source):
		_mirror_directories(source.path_join(child), target.path_join(child))


func _run() -> void:
	if DisplayServer.get_name() == "headless" or _directory.is_empty():
		push_error("必须带窗口运行，并用 --data 指定本次构建的内容目录")
		ToolQuit.quit(self, 2)
		return
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.content_directory = _directory
	root.add_child(_main)
	# 等标题流程起来：默认交互停在标题菜单等玩家输入，不推进规则。
	# 按时间等（最多 60 秒）：关垂直同步时 600 帧不到一秒，首启编译着色器时等不到会话。
	var deadline: int = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		# 带窗口启动会先放现代片头，会话要等它放完；夹具按跳过键直接略过。
		for child: Node in _main.get_children():
			if child is OpeningVideo:
				var key: InputEventKey = InputEventKey.new()
				key.keycode = KEY_ENTER
				key.pressed = true
				root.push_input(key)
		if _main.session != null and _main.stage != null:
			break
	if _main.session == null:
		push_error("游戏未能装配会话")
		ToolQuit.quit(self, 1)
		return
	# 游戏启动时按本机偏好设窗口；装配完成后再改成测量尺寸。
	var scale: float = DisplayServer.screen_get_scale()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_pixels)
	DisplayServer.window_set_position(DisplayServer.screen_get_usable_rect().position)
	if not _vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if not _tier.is_empty():
		_main.preferences["quality_tier"] = _tier
		_main.call("_apply_quality")
	var refresh: float = DisplayServer.screen_get_refresh_rate()
	_period_usec = int(1000000.0 / refresh) if refresh > 0.0 else BUDGET_USEC
	var report: Dictionary = PerfFrameStats.environment()
	(
		report
		. merge(
			{
				"requested_pixels": [_pixels.x, _pixels.y],
				"screen_scale": scale,
			},
			true
		)
	)
	(
		report
		. merge(
			{
				"seconds": _seconds,
				"warmup": _warmup,
				"budget_ms": BUDGET_USEC / 1000.0,
				"views":
				{
					"port": String(_main.views.kind_for(&"port")),
					"sea": String(_main.views.kind_for(&"sea"))
				},
				"quality_tier": Hd2dStage.preferred_tier,
				"ui_skin": "hd",
			}
		)
	)
	# 等窗口尺寸生效，再记实际像素（屏幕放不下时系统会把窗口裁小）。
	for frame: int in 10:
		await process_frame
	var display: Dictionary = {
		"screen_size": [DisplayServer.screen_get_size().x, DisplayServer.screen_get_size().y],
		"screen_scale": DisplayServer.screen_get_scale(),
		"screen_dpi": DisplayServer.screen_get_dpi(),
		"usable_rect": _rect(DisplayServer.screen_get_usable_rect()),
		"window_size": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"root_pixels": [root.size.x, root.size.y],
	}
	report["display"] = display
	print(
		(
			"FRAME_BENCH_DISPLAY screen=%s scale=%s dpi=%d usable=%s window=%s root=%s refresh=%s vsync=%s"
			% [
				display["screen_size"],
				display["screen_scale"],
				display["screen_dpi"],
				display["usable_rect"],
				display["window_size"],
				display["root_pixels"],
				report["refresh_hz"],
				report["vsync_mode"],
			]
		)
	)
	var stages: Array[Dictionary] = []
	if _probe:
		_stages.clear()
	for stage: String in _stages:
		var ports: Array[int] = [-1]
		if stage == "port" and not _ports.is_empty():
			ports = _ports
		for port_id: int in ports:
			if not await _enter(stage, port_id):
				continue
			var row: Dictionary = await _measure(stage)
			if stage == "port":
				row["port_id"] = _main.session.ctx.state.world.current_port_id
				row["stage"] = "port:%d" % row["port_id"]
			stages.append(row)
			_leave(stage)
	report["stages"] = stages
	var file: FileAccess = FileAccess.open(_output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ", false) + "\n")
	file.close()
	for row: Dictionary in stages:
		print(PerfFrameStats.line("FRAME_BENCH", row))
	ToolQuit.quit(self, 3 if _sail_failed else 0)


## 进入一个测量舞台；剧情演出叠在当前舞台上，播到第一页等确认时开始计时。
## port_id：港口舞台停在哪座港（-1 为开局港）。
func _enter(stage: String, port_id: int = -1) -> bool:
	match stage:
		"story":
			var catalog: StoryGalleryCatalog = StoryGalleryCatalog.new()
			var keys: PackedStringArray = catalog.event_keys()
			if keys.is_empty():
				push_warning("没有剧情演出描述，跳过 story")
				return false
			_main.replay.play(catalog.description(keys[0]))
		"ending":
			_main.switch_stage(GameFlow.Phase.ENDING)
			var lines: Array[Dictionary] = []
			for key: String in ENDING_LINES:
				lines.append(
					{"text": TextRef.ui("ending." + key), "layout": &"narration", "image": ""}
				)
			_main.call(
				"_present_ending", {"kind": &"career", "param": 0x10, "hero": 0, "lines": lines}
			)
		"title":
			pass
		"port":
			_new_game()
			if port_id >= 0:
				if _main.session.ctx.state.port(port_id) == null:
					push_error("没有这个港口：%d" % port_id)
					return false
				_main.session.ctx.state.world.current_port_id = port_id
			_main.switch_stage(GameFlow.Phase.PORT)
			var city: CityViewBase = _main.interaction.city_view as CityViewBase
			if city != null:
				var state: GameState = _main.session.ctx.state
				city.enter(
					state.world.current_port_id, _main.session.ctx.services.city.get_walk_state()
				)
		_:
			await _enter_sea(stage)
	return true


## 新开若昂一局（hd2d 截图脚本同口径）；港口停在开局港，海上停在里斯本港格。
func _new_game() -> void:
	var data: GameData = GameData.load_from(_main.content_directory)
	# 事件接到组合根：海上视图靠 voyage.moved 走补间、流送区块，没接就测不到开船的开销。
	var events: EventBus = EventBus.new()
	events.emitted.connect(_main._event)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), events
	)
	session.adopt(GameState.new_game(data, 0))
	_main.session = session


## NAV-23：与 tests/visual/capture_hd2d_sea.gd 同一起点（海图会话 2026-10-22 建议）：
## 0 号港（里斯本）外最近的开阔海面（PerfSailDriver._place），
## sea_origin = 船位 −11；白天 tick=30、无异常；夜 tick=0；暴风 anomaly=1。
func _enter_sea(stage: String) -> void:
	_new_game()
	var state: GameState = _main.session.ctx.state
	state.world.current_port_id = -1
	var port: PortDef = _main.session.ctx.data.port(0)
	var player: Fleet = state.player_fleet()
	if port != null:
		player.world_x = port.world_x
		player.world_y = port.world_y
	_sail = PerfSailDriver.new()
	_sail.setup(_main.session)
	var world: WorldService = _main.session.ctx.services.world
	world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
	state.calendar.tick = 0 if stage == "sea_night" else 30
	state.voyage.anomaly = 1 if stage == "sea_storm" else 0
	_main.switch_stage(GameFlow.Phase.SEA)
	var view: Hd2dSeaView = _main.interaction.sea_view as Hd2dSeaView
	if view == null:
		# classic 海上视图没有区块流送，直接测。
		return
	var cell: Vector2i = Vector2i(player.world_x, player.world_y)
	var ready_by: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < ready_by:
		if view.ground.is_ready_at(cell):
			break
		await process_frame


func _leave(stage: String) -> void:
	_sail = null
	if stage == "story" and _main.replay.playing:
		_main.replay.request_skip()


func _measure(stage: String) -> Dictionary:
	var warm_until: int = Time.get_ticks_msec() + int(_warmup * 1000.0)
	while Time.get_ticks_msec() < warm_until:
		if _sail != null:
			_sail.tick(Time.get_ticks_usec())
		await process_frame
	var samples: PackedInt64Array = []
	var stop_at: int = Time.get_ticks_usec() + int(_seconds * 1000000.0)
	var last: int = Time.get_ticks_usec()
	while last < stop_at:
		if _sail != null:
			_sail.tick(last)
		await process_frame
		var now: int = Time.get_ticks_usec()
		samples.append(now - last)
		last = now
	var row: Dictionary = PerfFrameStats.summarize(samples, _period_usec)
	var size: Vector2i = root.size
	(
		row
		. merge(
			{
				"stage": stage,
				"pixels": [size.x, size.y],
				"static_memory": Performance.get_monitor(Performance.MEMORY_STATIC),
				"video_memory": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
				"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			},
			true
		)
	)
	if _sail != null:
		row["sail_steps"] = _sail.steps()
		row["sail_cells"] = _sail.moved_cells()
		if _sail.moved_cells() == 0:
			push_error("海上舞台 %s：船没走，数据作废" % stage)
			_sail_failed = true
	return row


func _rect(rect: Rect2i) -> Array[int]:
	return [rect.position.x, rect.position.y, rect.size.x, rect.size.y]
