# 验收：无（p0 排查夹具，非 GUT）：用真实数据从标题走“新开始游戏→选主角→确认→起名→确认”，
# 一直推进到港口城市的逐步输入；途中每秒打印阶段与界面状态，超时打印最后状态，用来定位卡死。
# 用法：godot --headless --path . -s res://tests/support/new_game_probe.gd -- --data <data目录>
#   [--hero 0] [--frames 6000]
extends SceneTree

var _main: GameMain
var _data: String = ""
var _hero: int = 0
var _limit: int = 6000
var _events: Array[String] = []
## 最长一帧的耗时与它出现时的帧号（看进港时有没有长时间卡帧）。
var _longest: int = 0
var _longest_frame: int = -1
var _last_tick: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in range(0, args.size() - 1, 2):
		match args[index]:
			"--data":
				_data = args[index + 1]
			"--hero":
				_hero = int(args[index + 1])
			"--frames":
				_limit = int(args[index + 1])
	_main = GameMain.new()
	_main.content_directory = _data
	root.add_child(_main)
	_run.call_deferred()


func _run() -> void:
	var started: int = Time.get_ticks_msec()
	var last_report: int = -1000
	var answered: int = 0
	for frame: int in _limit:
		await process_frame
		_tick(frame)
		if _main.session != null and _events.is_empty():
			_main.session.events.emitted.connect(
				func(event: GameEvent) -> void:
					_events.append(
						(
							"%d t=%dms %s %s"
							% [frame, Time.get_ticks_msec(), event.type, str(event.data).left(120)]
						)
					)
			)
			_events.append("bound")
		var ui: GameUi = _main.ui
		var state: String = _state()
		if Time.get_ticks_msec() - last_report > 1000:
			last_report = Time.get_ticks_msec()
			print("NK2_PROBE t=%dms frame=%d %s" % [last_report - started, frame, state])
		if _main.interaction != null and _main.interaction.is_waiting_step_input():
			print("NK2_PROBE_OK 进入逐步输入 frame=%d %s" % [frame, state])
			# 等加载遮罩收起（HD-2D 城市后台搭完），记下耗时；窗口模式另存截图。
			var entered: int = Time.get_ticks_msec()
			for extra: int in 1800:
				await process_frame
				_tick(frame + 1 + extra)
				if not _main.presentation.loading.visible and extra >= 60:
					break
			var shot: String = OS.get_environment("NK2_PROBE_SHOT")
			if not shot.is_empty() and DisplayServer.get_name() != "headless":
				root.get_texture().get_image().save_png(shot)
			print(
				(
					"NK2_PROBE_AFTER loading=%s waited=%dms step=%s now=%dms longest=%dms@%d"
					% [
						_main.presentation.loading.visible,
						Time.get_ticks_msec() - entered,
						_main.interaction.is_waiting_step_input(),
						Time.get_ticks_msec(),
						_longest,
						_longest_frame,
					]
				)
			)
			_dump()
			ToolQuit.quit(self, 0 if not _main.presentation.loading.visible else 3)
			return
		if _main.text_box.active:
			_main.text_box.advance()
			continue
		if not ui.active or (ui._kind == &"menu" and not ui.is_menu_ready()):
			continue
		answered += 1
		match ui._kind:
			&"menu":
				match ui.menu_id:
					&"app.title":
						ui.submit(Choice.answer(1))
					&"app.heroes":
						ui.submit(Choice.answer(_hero))
					_:
						print("NK2_PROBE 未预期菜单 %s" % state)
						ui.submit(Choice.answer(0))
			&"confirm":
				ui.submit(Choice.answer(1))
			&"name":
				ui.submit(Choice.answer(3))
			_:
				print("NK2_PROBE 未预期输入 %s" % state)
				ui.cancel()
	print("NK2_PROBE_TIMEOUT answered=%d %s" % [answered, _state()])
	_dump()
	ToolQuit.quit(self, 2)


func _tick(frame: int) -> void:
	var now: int = Time.get_ticks_msec()
	if _last_tick > 0 and now - _last_tick > _longest and frame > 2:
		_longest = now - _last_tick
		_longest_frame = frame
	_last_tick = now


func _state() -> String:
	var ui: GameUi = _main.ui
	var phase: Variant = _main.session.phase if _main.session != null else "boot"
	return (
		"phase=%s ui.active=%s kind=%s menu=%s ready=%s text_box=%s step=%s loading=%s"
		% [
			phase,
			ui.active,
			ui._kind,
			ui.menu_id,
			ui.is_menu_ready(),
			_main.text_box.active,
			_main.interaction.step_input_kind if _main.interaction != null else "",
			_main.presentation.loading.visible,
		]
	)


func _dump() -> void:
	for line: String in _events.slice(-40):
		print("NK2_PROBE_EVENT " + line)
	for row: Dictionary in Diagnostics.history().slice(-30):
		print("NK2_PROBE_DIAG " + str(row).left(200))
