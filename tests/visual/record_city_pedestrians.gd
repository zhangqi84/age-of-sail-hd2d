# 验收：无（RC-162 伦敦路人一窜一窜；非 GUT，带窗口运行）。
# 主角站在进港位（码头），按真实节奏驱动路人：每过 CityActorRules.IDLE_FRAME_MODERN_MSEC 毫秒（按帧间隔累计）
# 调一次 CityActorRules.update（与城市流程的空闲帧同一规则与随机序列）再刷新视图；不另走主角。
# 逐帧记各路人精灵的画面位置（NK2_PED 行），录 --seconds 秒；给了 --shots 时每帧把画面缩到 --thumb 存图（先存内存，
# 录完再写盘，不拖慢录制）。同一夹具在改前、改后代码上各跑一次，比画面上路人的位移是否连续。
# 用法：godot --path . -s res://tests/visual/record_city_pedestrians.gd --
#   --data <内容目录> [--port 29] [--size 1920x1080] [--seconds 6] [--shots <目录>]
#   [--thumb 640x360] [--seed 162] [--focus x,z]（镜头固定对准该点，米）
#   [--crop x,y,w,h]（另存原尺寸画面这一块的特写）
# 日志行：NK2_PED frame t=<秒> dt=<毫秒> slot=x,z;slot=x,z…；NK2_PED summary。
extends SceneTree

var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _port: int = 29
var _size: Vector2i = Vector2i(1920, 1080)
var _seconds: float = 6.0
var _shots: String = ""
var _thumb: Vector2i = Vector2i(640, 360)
var _seed: int = 162
## 镜头固定对准的点（x,z 米）；空时跟主角。
var _focus: String = ""
## 特写：另把原尺寸画面裁出 x,y,w,h 这一块存成 c%04d.png；空时不存。
var _crop: Rect2i = Rect2i()


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--data":
				_data = value
			"--port":
				_port = value.to_int()
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--seconds":
				_seconds = value.to_float()
			"--shots":
				_shots = value
			"--thumb":
				_thumb = Vector2i(
					value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int()
				)
			"--seed":
				_seed = value.to_int()
			"--focus":
				_focus = value
			"--crop":
				var nums: PackedStringArray = value.split(",")
				_crop = Rect2i(
					nums[0].to_int(), nums[1].to_int(), nums[2].to_int(), nums[3].to_int()
				)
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
	if DisplayServer.get_name() == "headless":
		root.size = _size
	for frame: int in 4:
		await process_frame
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	main.presentation.attach_session(session)
	var map: CityMapDef = data.city_map(_port)
	var walk: CityWalkState = CityWalkRules.enter(map, _port)
	walk.actors = CityActorRules.initial_actors(map)
	walk.daylight = true
	session.ctx.services.city._walk = walk
	session.ctx.state.world.current_port_id = _port
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	while view.is_building():
		await process_frame
	view.refresh()
	for frame: int in 30:
		await process_frame
	var rng: GameRng = GameRng.create_main(_seed)
	await _record(view, walk, map, rng)
	ToolQuit.quit(self, 0)


func _record(view: Hd2dCityView, walk: CityWalkState, map: CityMapDef, rng: GameRng) -> void:
	var frame_s: float = CityActorRules.IDLE_FRAME_MODERN_MSEC / 1000.0
	var clock: float = 0.0
	var elapsed: float = 0.0
	var last: int = Time.get_ticks_usec()
	var images: Array[Image] = []
	var crops: Array[Image] = []
	var steps: int = 0
	while elapsed < _seconds:
		await process_frame
		var now: int = Time.get_ticks_usec()
		var dt: float = (now - last) / 1000000.0
		last = now
		elapsed += dt
		clock += dt
		while clock >= frame_s:
			clock -= frame_s
			CityActorRules.update(walk, map, rng)
			view.refresh()
			steps += 1
		if not _focus.is_empty():
			view.stage.focus_on(
				Vector3(
					_focus.get_slice(",", 0).to_float(), 0.0, _focus.get_slice(",", 1).to_float()
				)
			)
		var parts: PackedStringArray = PackedStringArray()
		for child: Node in view.actors.get_children():
			var sprite: Node3D = child as Node3D
			if sprite == null:
				continue
			parts.append(
				"%s=%.4f,%.4f" % [String(sprite.name), sprite.position.x, sprite.position.z]
			)
		print("NK2_PED frame t=%.4f dt=%.2f %s" % [elapsed, dt * 1000.0, ";".join(parts)])
		if not _shots.is_empty():
			var image: Image = root.get_texture().get_image()
			if _crop.has_area():
				crops.append(image.get_region(_crop))
			image.resize(_thumb.x, _thumb.y, Image.INTERPOLATE_BILINEAR)
			images.append(image)
	print("NK2_PED summary frames=%d updates=%d seconds=%.2f" % [images.size(), steps, elapsed])
	for index: int in images.size():
		images[index].save_png(_shots.path_join("f%04d.png" % index))
	for index: int in crops.size():
		crops[index].save_png(_shots.path_join("c%04d.png" % index))
