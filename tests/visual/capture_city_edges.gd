# 验收：无（城市取景限位截图夹具；非 GUT，带窗口运行，窗口须在前台）。
# 2026-10-25 主导定：镜头在地图边缘限位（hd2d.md §6），主角靠边时不再居中，画面不露出地图外。
# 同一港口按给定站位各拍两张：不限位（rig.bounds 清空，即改动前的样子）与限位，日志打印主角屏幕位置。
# 用法：godot --path . -s res://tests/visual/capture_city_edges.gd --
#   --outpath <目录> --data <内容目录> --port 0 --spots "w:0,9;e:94,9"
#   [--distance 27] [--size 1920x1080] [--tier 2]
extends SceneTree

var _output: String
var _port: int = 0
var _spots: String = ""
var _distance: float = 0.0
var _size: Vector2i = Vector2i(1920, 1080)
var _tier: int = Hd2dStage.TIER_HIGH
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("city-edges")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
			"--port":
				_port = value.to_int()
			"--spots":
				_spots = value
			"--distance":
				_distance = value.to_float()
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--tier":
				_tier = value.to_int()
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	# HD 界面有顶栏与右侧命令列，取景要避让它们。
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
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = _tier
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(_port), _port)
	session.ctx.state.world.current_port_id = _port
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	while view.is_building():
		await process_frame
	var walk: CityWalkState = city._walk
	view.animation_speed = 0.0
	var rig: Hd2dCameraRig = view.stage.rig
	if _distance > 0.0:
		rig.distance = _distance
		rig.camera.far = maxf(400.0, _distance * 3.0)
	var bounds: Rect2 = rig.bounds
	var empty: Array[CityActor] = []
	for item: String in _spots.split(";", false):
		var spot: String = item.get_slice(":", 0)
		var coords: String = item.get_slice(":", 1)
		var cell: Vector2i = Vector2i(
			coords.get_slice(",", 0).to_int(), coords.get_slice(",", 1).to_int()
		)
		walk.camera = Vector2i(clampi(cell.x - 11, 0, 72), clampi(cell.y - 11, 0, 72))
		walk.relative = cell - walk.camera
		walk.actors = empty
		for clamped: bool in [false, true]:
			rig.bounds = bounds if clamped else Rect2()
			view.refresh()
			await _shoot(view, spot, clamped)
	ToolQuit.quit(self, 0)


func _shoot(view: Hd2dCityView, spot: String, clamped: bool) -> void:
	for frame: int in 3:
		await process_frame
	view.hero._process(0.0)
	await create_timer(0.8).timeout
	RenderingServer.force_draw(false)
	var tag: String = "clamp" if clamped else "free"
	var path: String = _output.path_join("e%d_%s_%s.png" % [_port, spot, tag])
	var image: Image = root.get_texture().get_image()
	image.save_png(path)
	var camera: Camera3D = view.stage.camera()
	var hero: Vector2 = camera.unproject_position(view.hero.global_position)
	print(
		(
			"NK2_EDGE port=%d spot=%s tag=%s distance=%.1f hero=%d,%d path=%s"
			% [
				_port,
				spot,
				tag,
				view.stage.rig.distance,
				int(hero.x * image.get_width() / maxf(1.0, _size.x)),
				int(hero.y * image.get_height() / maxf(1.0, _size.y)),
				path
			]
		)
	)
