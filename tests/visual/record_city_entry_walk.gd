# 验收：无（主导 2026-10-27 派单 P0：用户试玩“进入游戏卡顿，走路地图闪烁、建筑物闪”；非 GUT，带窗口运行）。
# 按真实接线走新游戏开局：main.tscn（HD 皮肤、默认画质档位）→ app.game_started → 进港加载遮罩 → 首港城市；
# 从开局事件起逐帧记帧间隔、遮罩是否还在、城市是否在搭建、本帧新编译的管线数，长帧（>50 毫秒）逐条打印。
# 遮罩收起后主角沿 --route 走格（与玩家走路同一套 play_step 补间），--shots 给目录时每帧存图（配 --fixed-fps 60 抽帧看闪烁）。
# 用法：godot --path . -s res://tests/visual/record_city_entry_walk.gd [--fixed-fps 60] --
#   --data <内容目录> [--port 0] [--size 1600x900] [--route RRRRUUUULLLL] [--shots <目录>]
#   [--settle 120] [--speed 1]
#   [--snap 0] [--fade 0] [--tilt 0] [--shadows 0]（关掉镜头取整、遮挡半透明、移轴、阳光阴影，逐项定位闪烁）
# 日志行：NK2_ENTRY frame|long|summary、NK2_WALK frame|summary。
extends SceneTree

const LONG_MS: float = 50.0
const LETTERS: Dictionary = {"U": 0, "R": 1, "D": 2, "L": 3}

var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _port: int = 0
var _size: Vector2i = Vector2i(1600, 900)
var _route: String = "RRRRRRUUUUUULLLLLLLLDDDDDD"
var _shots: String = ""
var _settle: int = 120
## 动画速度（偏好 anim_speed：0、1、2、4）；小于 0 时用本机偏好。
var _speed: float = -1.0
var _toggles: Dictionary = {"snap": true, "fade": true, "tilt": true, "shadows": true}


## 用户参数按“键 值”两两排好：--key=value 拆成 --key 与 value 两项（如 --ui-skin=hd 夹在中间时，后面的参数
## 不再错位）。
static func user_args() -> PackedStringArray:
	var result: PackedStringArray = []
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			result.append(arg.get_slice("=", 0))
			result.append(arg.substr(arg.find("=") + 1))
		else:
			result.append(arg)
	return result


func _initialize() -> void:
	var args: PackedStringArray = user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		var key: String = args[index].trim_prefix("--")
		match key:
			"data":
				_data = value
			"port":
				_port = value.to_int()
			"size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"route":
				_route = value.to_upper()
			"shots":
				_shots = value
			"settle":
				_settle = value.to_int()
			"speed":
				_speed = value.to_float()
			_:
				if _toggles.has(key):
					_toggles[key] = value != "0"
		index += 2
	if not _shots.is_empty():
		DirAccess.make_dir_recursive_absolute(_shots)
	_run.call_deferred()


func _run() -> void:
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
	# 无头运行时窗口只有几十像素：按 --size 放大视口，淡出盒的统计与有窗口时一致。
	if DisplayServer.get_name() == "headless":
		root.size = _size
	for frame: int in 4:
		await process_frame
	# 与 UiWalkTest 相同：事件接到 main，按新游戏流程提交第一位主角。
	var events: EventBus = EventBus.new()
	events.emitted.connect(main._event)
	var session: GameSession = GameSession.new(data, main.interaction, events)
	session.adopt(GameState.new_game(data, 0))
	var hero: Dictionary = data.selectable_heroes()[0]
	var hero_id: int = hero["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	main.session = session
	main.presentation.attach_session(session)
	var map: CityMapDef = data.city_map(_port)
	session.ctx.state.world.current_port_id = _port
	session.ctx.services.city._walk = CityWalkRules.enter(map, _port)
	print("NK2_ENTRY start tier=%d port=%d size=%s" % [Hd2dStage.preferred_tier, _port, _size])
	var started: int = Time.get_ticks_usec()
	events.emit(&"app.game_started", {"hero": hero_id})
	GameFlow.change(session, GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	await _record_entry(main, view, started)
	if not _shots.is_empty():
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_png(_shots.path_join("entry.png"))
	if _speed >= 0.0:
		view.animation_speed = _speed
	_apply_toggles(view)
	await _walk(view, session.ctx.services.city._walk)
	ToolQuit.quit(self, 0)


## 开局到遮罩收起后 _settle 帧：逐帧帧间隔与状态；长帧逐条打印。
func _record_entry(main: GameMain, view: Hd2dCityView, started: int) -> void:
	var last: int = started
	var compiled: int = GameMain._pipeline_compilations()
	var monitors: PackedFloat64Array = _monitors()
	var frames: PackedFloat32Array = PackedFloat32Array()
	var after: int = -1
	var hidden_at: float = -1.0
	var frame: int = 0
	while after < _settle:
		await process_frame
		var now: int = Time.get_ticks_usec()
		var ms: float = (now - last) / 1000.0
		last = now
		var total: int = GameMain._pipeline_compilations()
		var masked: bool = main.presentation.loading.visible
		var building: bool = view != null and view.is_building()
		if not masked and hidden_at < 0.0:
			hidden_at = (now - started) / 1000.0
			after = 0
		if after >= 0:
			after += 1
			frames.append(ms)
		var line: String = (
			"frame=%d t=%.0f ms=%.1f mask=%s building=%s pipelines=+%d"
			% [frame, (now - started) / 1000.0, ms, masked, building, total - compiled]
		)
		if not _shots.is_empty() and frame in [1, 5, 20, 60, 120]:
			root.get_texture().get_image().save_png(_shots.path_join("e%03d.png" % frame))
		var state: PackedFloat64Array = _monitors()
		if ms > LONG_MS:
			print(
				(
					"NK2_ENTRY long %s process_ms=%.1f texture_mb=%+.2f buffer_mb=%+.2f objects=%+d"
					% [
						line,
						state[0] * 1000.0,
						(state[1] - monitors[1]) / 1048576.0,
						(state[2] - monitors[2]) / 1048576.0,
						int(state[3] - monitors[3])
					]
				)
			)
		elif frame % 30 == 0:
			print("NK2_ENTRY frame %s" % line)
		monitors = state
		compiled = total
		frame += 1
		if frame > 3000:
			break
	print(
		(
			(
				"NK2_ENTRY summary mask_hidden_ms=%.0f after_frames=%d after_p50=%.1f "
				+ "after_p95=%.1f after_max=%.1f after_long=%d"
			)
			% [
				hidden_at,
				frames.size(),
				_pct(frames, 0.5),
				_pct(frames, 0.95),
				_pct(frames, 1.0),
				_count_over(frames, LONG_MS)
			]
		)
	)


func _apply_toggles(view: Hd2dCityView) -> void:
	print("NK2_WALK toggles %s" % _toggles)
	if not _toggles["snap"]:
		view.stage.rig.pixels_per_meter = 0.0
	if not _toggles["fade"] and view.geometry != null:
		for material: ShaderMaterial in view.geometry.fade_materials:
			material.set_shader_parameter(&"fade_max", 0.0)
	if not _toggles["tilt"]:
		view.stage.tilt.visible = false
	if not _toggles["shadows"]:
		view.stage.sun.shadow_enabled = false


## 沿 _route 走格（被挡的一步跳过）；每帧记帧间隔，给了 _shots 时每帧存图。
func _walk(view: Hd2dCityView, walk: CityWalkState) -> void:
	var frames: PackedFloat32Array = PackedFloat32Array()
	var shot: int = 0
	var last: int = Time.get_ticks_usec()
	var compiled: int = GameMain._pipeline_compilations()
	var monitors: PackedFloat64Array = _monitors()
	# RCW-0041：每帧整栋淡出的盒子集合；记变化次数与“A→B→A”来回跳的次数（闪烁）。
	var fades: PackedStringArray = PackedStringArray()
	for letter: String in _route.split(""):
		if not LETTERS.has(letter):
			continue
		var direction: int = LETTERS[letter]
		var from: Vector2i = walk.camera + walk.relative
		if not CityWalkRules.step(walk, direction):
			continue
		var to: Vector2i = walk.camera + walk.relative
		view.play_step(from, to, direction)
		var tween: Tween = view._tween
		# 逐帧存图时手动按 1/60 秒推进走路补间（存图比一帧慢，按真实时间推进会跳帧）。
		var manual: bool = not _shots.is_empty() and tween != null
		if manual:
			tween.pause()
		var elapsed: float = 0.0
		var start: Vector3 = view.feet_point(from)
		var target: Vector3 = view.feet_point(to)
		while tween != null and tween.is_valid() and (manual or tween.is_running()):
			if manual and not tween.custom_step(1.0 / 60.0):
				manual = false
			elapsed += 1.0 / 60.0
			if manual and not _toggles["snap"]:
				# 评估不取整：主角放到未取整的插值位置，镜头跟着（游戏代码按 1/64 米取整主角位置）。
				var weight: float = clampf(elapsed / view.step_duration(), 0.0, 1.0)
				view.hero.position = start.lerp(target, weight)
				view._focus(view.hero.position)
			await process_frame
			fades.append(_fade_signature(view))
			if fades.size() >= 2 and fades[-1] != fades[-2]:
				print("NK2_WALK fade n=%d cell=%s boxes=%s" % [fades.size(), to, fades[-1]])
			var now: int = Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			last = now
			if not _shots.is_empty():
				RenderingServer.force_draw(false)
				root.get_texture().get_image().save_png(_shots.path_join("w%04d.png" % shot))
				last = Time.get_ticks_usec()
			var state: PackedFloat64Array = _monitors()
			if frames[-1] > LONG_MS:
				print(
					(
						(
							"NK2_WALK long n=%d ms=%.1f process_ms=%.1f texture_mb=%+.2f "
							+ "buffer_mb=%+.2f objects=%+d nodes=%+d"
						)
						% [
							frames.size(),
							frames[-1],
							state[0] * 1000.0,
							(state[1] - monitors[1]) / 1048576.0,
							(state[2] - monitors[2]) / 1048576.0,
							int(state[3] - monitors[3]),
							int(state[4] - monitors[4])
						]
					)
				)
			monitors = state
			if frames.size() % 30 == 0 or frames[-1] > LONG_MS:
				var total: int = GameMain._pipeline_compilations()
				print(
					(
						"NK2_WALK frame n=%d ms=%.1f cell=%s pipelines=+%d"
						% [frames.size(), frames[-1], to, total - compiled]
					)
				)
				compiled = total
			shot += 1
	var changes: int = 0
	var flips: int = 0
	for index: int in range(1, fades.size()):
		changes += 1 if fades[index] != fades[index - 1] else 0
		if index >= 2 and fades[index] == fades[index - 2] and fades[index] != fades[index - 1]:
			flips += 1
	print("NK2_WALK fade_summary changes=%d flips=%d" % [changes, flips])
	print(
		(
			"NK2_WALK summary frames=%d p50=%.1f p95=%.1f max=%.1f long=%d"
			% [
				frames.size(),
				_pct(frames, 0.5),
				_pct(frames, 0.95),
				_pct(frames, 1.0),
				_count_over(frames, LONG_MS)
			]
		)
	)


## 本帧整栋淡出的盒子（房子、树）：按最小角取整到 0.1 米拼成的串；没有时为空串。
static func _fade_signature(view: Hd2dCityView) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for materials: Array[ShaderMaterial] in [
		view.geometry.fade_materials, view.geometry.tree_fade_materials
	]:
		if materials.is_empty():
			continue
		var count: int = materials[0].get_shader_parameter(&"fade_box_count")
		var lows: PackedVector3Array = materials[0].get_shader_parameter(&"fade_box_min")
		for index: int in count:
			parts.append(str(lows[index].snappedf(0.1)))
		parts.append("|")
	return " ".join(parts)


## [本帧脚本处理秒数、贴图显存、缓冲显存、对象数、节点数]。
static func _monitors() -> PackedFloat64Array:
	return PackedFloat64Array(
		[
			Performance.get_monitor(Performance.TIME_PROCESS),
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
			Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED),
			Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		]
	)


static func _pct(values: PackedFloat32Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]


static func _count_over(values: PackedFloat32Array, limit: float) -> int:
	var count: int = 0
	for value: float in values:
		count += 1 if value > limit else 0
	return count
