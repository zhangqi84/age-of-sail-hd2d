# 验收：无（城市镜头 D 档截图夹具；非 GUT，带窗口运行，窗口须在前台）。
# 2026-10-25 用户选定城市镜头 D 档（hd2d.md §5：27 米、人物帧 32 像素/米）。按正式场景描述在同一港口拍三处站位：
# 设施门前（有挂牌、两侧有路人）、广场、进城点（常在地图边上，看拉远后地图外是否露底），
# 日志打印每处的贴图像素倍率（每个贴图像素占的屏幕像素，1 以下描边会丢像素，见 #556）与人物像素高。
# 用法：godot --path . -s res://tests/visual/capture_city_camera_d.gd --
#   --outpath <目录> --data <内容目录> [--port 0] [--plaza 49,38] [--size 1920x1080]
#   [--tier 2] [--tag 1080_high]
extends SceneTree

var _output: String
var _port: int = 0
var _plaza: Vector2i = Vector2i(49, 38)
var _size: Vector2i = Vector2i(1920, 1080)
var _tier: int = Hd2dStage.TIER_HIGH
var _tag: String = "shot"
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("city-camera-d")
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
			"--plaza":
				_plaza = Vector2i(
					value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int()
				)
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--tier":
				_tier = value.to_int()
			"--tag":
				_tag = value
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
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
	var spots: Dictionary = {
		"door": _sign_door(walk.map), "plaza": _plaza, "entry": walk.position()
	}
	print("NK2_CAMD spots=%s" % spots)
	for spot_name: String in spots:
		var cell: Vector2i = spots[spot_name]
		if cell.x < 0:
			print("NK2_CAMD 找不到 %s 站位" % spot_name)
			continue
		walk.camera = Vector2i(clampi(cell.x - 11, 0, 72), clampi(cell.y - 11, 0, 72))
		walk.relative = cell - walk.camera
		var companions: Array[CityActor] = []
		if spot_name != "entry":
			companions = _companions(walk.map, cell)
		walk.actors = companions
		view.refresh()
		await _shoot(view, spot_name)
	ToolQuit.quit(self, 0)


func _shoot(view: Hd2dCityView, spot: String) -> void:
	var rig: Hd2dCameraRig = view.stage.rig
	for frame: int in 3:
		await process_frame
	view.hero._process(0.0)
	await create_timer(0.8).timeout
	RenderingServer.force_draw(false)
	var path: String = _output.path_join("d_%s_%s.png" % [spot, _tag])
	var image: Image = root.get_texture().get_image()
	image.save_png(path)
	var scale: float = _texel_scale(rig.camera, view.hero)
	var hero_px: Vector2 = rig.camera.unproject_position(
		view.hero.global_position + Vector3(0, 0.8, 0)
	)
	# 门旁挂牌大约的中心（city_signs.json：右偏 1.6 米、板心高 2.35 米、离墙 0.8 米），只用来裁局部图。
	var sign_px: Vector2 = rig.camera.unproject_position(
		view.hero.global_position + Vector3(1.6, 2.35, 0.3)
	)
	# 窗口截图是界面分辨率；3D 按档位缩放后再放大，倍率要乘 3D 缩放。
	var render: float = Hd2dStage.SCALE_3D[clampi(_tier, 0, Hd2dStage.SCALE_3D.size() - 1)]
	print(
		(
			(
				"NK2_CAMD spot=%s tag=%s size=%dx%d distance=%.2f texel_px=%.2f render_texel_px=%.2f "
				+ "figure_px=%.0f hero=%d,%d sign=%d,%d path=%s"
			)
			% [
				spot,
				_tag,
				image.get_width(),
				image.get_height(),
				rig.distance,
				scale,
				scale * render,
				_figure_px(view, scale),
				int(hero_px.x * image.get_width() / maxf(1.0, _size.x)),
				int(hero_px.y * image.get_height() / maxf(1.0, _size.y)),
				int(sign_px.x * image.get_width() / maxf(1.0, _size.x)),
				int(sign_px.y * image.get_height() / maxf(1.0, _size.y)),
				path
			]
		)
	)


## 主角脚下水平 1 米在屏幕上的像素数 × 主角当前的米/像素：每个贴图像素占的界面像素。
func _texel_scale(camera: Camera3D, hero: Hd2dCharacter) -> float:
	var foot: Vector3 = hero.global_position
	var right: Vector3 = Vector3.UP.cross(camera.global_basis.z).normalized()
	var a: Vector2 = camera.unproject_position(foot)
	var b: Vector2 = camera.unproject_position(foot + right)
	return a.distance_to(b) * hero.pixel_size


## 主角当前帧的不透明行数乘贴图像素倍率（不含俯角拉伸）。
func _figure_px(view: Hd2dCityView, scale: float) -> float:
	var texture: Texture2D = view.hero.texture
	if texture == null:
		return 0.0
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	var top: int = -1
	var bottom: int = -1
	for y: int in image.get_height():
		for x: int in image.get_width():
			if image.get_pixel(x, y).a > 0.5:
				if top < 0:
					top = y
				bottom = y
				break
	if top < 0:
		return 0.0
	return (bottom - top + 1) * scale


## 有挂牌的设施门：门格可走、左右各 2 格内能放路人；找不到为 (-1, -1)。
func _sign_door(map: CityMapDef) -> Vector2i:
	var signs: Hd2dCitySigns = Hd2dCitySigns.new(Hd2dSceneDesc.new().city_signs(), null)
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		var cell: Vector2i = Vector2i(x, y)
		if signs.key_for(building, map.tileset_id) == &"":
			continue
		if CityMapRules.is_blocked(map, cell) or _companions(map, cell).size() < 2:
			continue
		return cell
	return Vector2i(-1, -1)


## 两名路人：同一行左右各找最近的可走格（相隔 2–4 格）。
func _companions(map: CityMapDef, cell: Vector2i) -> Array[CityActor]:
	var result: Array[CityActor] = []
	for side: int in [-1, 1]:
		for step: int in range(2, 5):
			var spot: Vector2i = cell + Vector2i(side * step, 0)
			if not CityMapRules.is_blocked(map, spot):
				var actor: CityActor = CityActor.new()
				actor.slot = result.size()
				actor.position = spot
				actor.direction = 2
				result.append(actor)
				break
	return result
