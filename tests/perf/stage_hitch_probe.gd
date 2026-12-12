# 验收：无（hd2d 舞台切换长帧的定位工具，docs/release/perf.md 第 2 节的 1.0–1.6 秒长帧）。
# 在 HD-2D 视图下按 --ports 依次进港、出海，各重复 --rounds 圈，每次切换记录：
# switch_stage 的同步耗时（主线程上搭舞台；同步搭几何时含几何与挂牌）、之后至少 20 帧里最长的一帧
# （首帧渲染编着色器、上传贴图，或后台几何搭好后挂上场景的那帧），以及从切换到几何挂上的总时长 ready_ms。
# 另单独计时城市几何 Hd2dCityGeometry.build 与挂牌 Hd2dCitySigns.build，看同步部分各占多少。
# 用法（要带窗口，才有真实的渲染耗时）：
#   godot --path <repo> -s res://tests/perf/stage_hitch_probe.gd -- --data <内容目录>
#     [--ports 0,1,2] [--rounds 3] [--tier high] [--size 1920x1080]
extends SceneTree

var _data: String = ""
var _ports: Array[int] = [0, 1, 2]
var _rounds: int = 3
var _tier: String = "high"
var _size: Vector2i = Vector2i(1920, 1080)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size() - 1:
		var value: String = args[index + 1]
		match args[index]:
			"--data":
				_data = value
			"--ports":
				_ports.clear()
				for part: String in value.split(","):
					_ports.append(part.to_int())
			"--rounds":
				_rounds = value.to_int()
			"--tier":
				_tier = value
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
	_run.call_deferred()


func _run() -> void:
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
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(_tier, Hd2dStage.TIER_HIGH)
	_time_parts(data)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	for round: int in _rounds:
		for port_id: int in _ports:
			var city: CityService = session.ctx.services.city
			city._walk = CityWalkRules.enter(data.city_map(port_id), port_id)
			CityActorFlow.initialize(session.ctx, city._walk)
			session.ctx.state.world.current_port_id = port_id
			await _measure(main, GameFlow.Phase.PORT, "r%d port %d" % [round, port_id])
			session.ctx.state.world.current_port_id = -1
			var port: PortDef = data.port(port_id)
			var player: Fleet = session.ctx.state.player_fleet()
			player.world_x = port.world_x
			player.world_y = port.world_y
			var world: WorldService = session.ctx.services.world
			world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
			await _measure(main, GameFlow.Phase.SEA, "r%d sea %d" % [round, port_id])
	ToolQuit.quit(self, 0)


func _measure(main: GameMain, phase: GameFlow.Phase, label: String) -> void:
	await process_frame
	var started: int = Time.get_ticks_usec()
	main.switch_stage(phase)
	var sync_ms: float = (Time.get_ticks_usec() - started) / 1000.0
	var last: int = Time.get_ticks_usec()
	var longest: float = 0.0
	var ready_ms: float = -1.0
	for frame: int in 900:
		await process_frame
		var now: int = Time.get_ticks_usec()
		longest = maxf(longest, (now - last) / 1000.0)
		last = now
		var city: Hd2dCityView = main.interaction.city_view as Hd2dCityView
		if ready_ms < 0.0 and (city == null or not city.is_building()):
			ready_ms = (now - started) / 1000.0
		if ready_ms >= 0.0 and frame >= 20:
			break
	print(
		(
			"NK2_HITCH %s sync_ms=%.1f max_frame_ms=%.1f ready_ms=%.1f"
			% [label, sync_ms, longest, ready_ms]
		)
	)


func _time_parts(data: GameData) -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var art: ArtResolver = ArtResolver.new(_data)
	for port_id: int in _ports:
		var map: CityMapDef = data.city_map(port_id)
		var port: PortDef = data.port(port_id)
		var region: StringName = reader.culture_region(port.key)
		var started: int = Time.get_ticks_usec()
		var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
			map, reader.tileset(map.tileset_id), 1.0, art, region
		)
		geometry.prop_rules = reader.city_props()
		var built: Node3D = geometry.build()
		var geometry_ms: float = (Time.get_ticks_usec() - started) / 1000.0
		started = Time.get_ticks_usec()
		var signs: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art, 1.0)
		signs.wall_front = geometry.sign_wall_front
		var sign_root: Node3D = signs.build(map)
		var signs_ms: float = (Time.get_ticks_usec() - started) / 1000.0
		print(
			(
				"NK2_HITCH_PARTS port %d geometry_ms=%.1f signs_ms=%.1f"
				% [port_id, geometry_ms, signs_ms]
			)
		)
		built.free()
		sign_root.free()
