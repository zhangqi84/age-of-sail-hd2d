# 验收：无（RC-284，主导 2026-11-12：挡住主角的房子只半透明、不掀顶露底座；非 GUT，带窗口运行）。
# 进 --port 港，在 --building 号设施门周围 --reach 格内逐格找“镜头看主角身体或头顶被房子挡住”的可走格
# （Hd2dCityOccluders.boxes 非空），取离门最近的一格站上去拍一张；--skip N 跳过前 N 个候选（换机位）。
# 用法：godot --path . -s res://tests/visual/capture_city_occlusion.gd --
#   --outpath <目录> --data <内容目录> --port 29 --building 4 [--reach 12] [--skip 0] [--size 1280x720]
#   [--release 1] [--name occl] [--walk 3]
# 输出：<目录>/<name>_p<港>.png；日志行 NK2_OCCL cell|shot|none。
extends SceneTree

var _output: String = OS.get_user_data_dir().path_join("city-occlusion")
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _port: int = 29
var _building: int = 4
var _reach: int = 12
var _skip: int = 0
var _size: Vector2i = Vector2i(1280, 720)
var _release: bool = false
var _name: String = "occl"
## --walk N：找到机位后主角逐格往东走 N 格，每格拍一张（<name>_p<港>_w<k>.png），看走动时有没有闪。
var _walk: int = 0
## --probe x,y：最后一张拍完后从镜头沿该屏幕像素打射线，列出包围盒与射线相交的网格节点（查穿帮是什么）。
var _probe: Vector2i = Vector2i(-1, -1)
## --door x,y：直接指定从哪扇门周围找机位（不按 --building 取）。
var _door_at: Vector2i = Vector2i(-1, -1)


func _initialize() -> void:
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
			"--building":
				_building = value.to_int()
			"--reach":
				_reach = value.to_int()
			"--skip":
				_skip = value.to_int()
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--release":
				_release = value == "1"
			"--name":
				_name = value
			"--walk":
				_walk = value.to_int()
			"--door":
				_door_at = Vector2i(
					value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int()
				)
			"--probe":
				_probe = Vector2i(
					value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int()
				)
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


func _run() -> void:
	if _release:
		ArtResolver.feature_probe = _release_feature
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
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	var city: CityService = session.ctx.services.city
	var map: CityMapDef = data.city_map(_port)
	if map == null:
		print("NK2_OCCL none port=%d map=null" % _port)
		ToolQuit.quit(self, 1)
		return
	city._walk = CityWalkRules.enter(map, _port)
	session.ctx.state.world.current_port_id = _port
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	view._loaded_map = -1
	view.refresh()
	while view.is_building():
		await process_frame
	view.animation_speed = 0.0
	var door: Vector2i = _door(map) if _door_at.x < 0 else _door_at
	var candidates: Array[Vector2i] = []
	for dy: int in range(-_reach, _reach + 1):
		for dx: int in range(-_reach, _reach + 1):
			var cell: Vector2i = door + Vector2i(dx, dy)
			if cell.x < 1 or cell.y < 1 or cell.x >= map.width - 1 or cell.y >= map.height - 1:
				continue
			if not CityMapRules.is_blocked(map, cell):
				candidates.append(cell)
	candidates.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return a.distance_squared_to(door) < b.distance_squared_to(door)
	)
	var skipped: int = 0
	for cell: Vector2i in candidates:
		_stand(view, cell)
		for frame: int in 2:
			await process_frame
		var point: Vector3 = view.feet_point(cell)
		var eye: Vector3 = view.stage.camera().global_position
		var targets: Array[Vector3] = [point + Vector3(0, 1.0, 0), point + Vector3(0, 1.8, 0)]
		var hit: Array[AABB] = Hd2dCityOccluders.boxes(
			view.geometry.houses.houses, eye, targets, point
		)
		if hit.is_empty():
			continue
		if skipped < _skip:
			skipped += 1
			continue
		print("NK2_OCCL cell port=%d cell=%s door=%s boxes=%d" % [_port, cell, door, hit.size()])
		view.hero._process(0.0)
		for frame: int in 4:
			await process_frame
		await create_timer(0.4).timeout
		RenderingServer.force_draw(false)
		var path: String = _output.path_join("%s_p%d.png" % [_name, _port])
		root.get_texture().get_image().save_png(path)
		print("NK2_OCCL shot path=%s" % path)
		for step: int in range(1, _walk + 1):
			_stand(view, cell + Vector2i(step, 0))
			view.hero._process(0.0)
			for frame: int in 6:
				await process_frame
			RenderingServer.force_draw(false)
			var walked: String = _output.path_join("%s_p%d_w%d.png" % [_name, _port, step])
			root.get_texture().get_image().save_png(walked)
			print("NK2_OCCL walk path=%s" % walked)
		if _walk > 0:
			# 末格淡出直接到终态再拍一张：同机位对照，分清是淡出的穿帮还是本来的几何。
			view._settle_fades()
			for frame: int in 6:
				await process_frame
			RenderingServer.force_draw(false)
			var settled: String = _output.path_join("%s_p%d_settled.png" % [_name, _port])
			root.get_texture().get_image().save_png(settled)
			print("NK2_OCCL settled path=%s" % settled)
		if _probe.x >= 0:
			_print_probe(view.stage.camera())
		ToolQuit.quit(self, 0)
		return
	print("NK2_OCCL none port=%d door=%s" % [_port, door])
	ToolQuit.quit(self, 0)


func _door(map: CityMapDef) -> Vector2i:
	for entry: Dictionary in map.doors:
		var x: int = entry["x"]
		var y: int = entry["y"]
		var id: int = entry["building_id"]
		if id == _building and Hd2dCitySigns.is_valid_door(map, Vector2i(x, y), id):
			return Vector2i(x, y + 1)
	return Vector2i(map.width / 2, map.height / 2)


func _stand(view: Hd2dCityView, cell: Vector2i) -> void:
	var walk: CityWalkState = view.walk
	walk.camera = Vector2i(clampi(cell.x - 12, 0, 72), clampi(cell.y - 13, 0, 72))
	walk.relative = cell - walk.camera
	walk.actors = [] as Array[CityActor]
	view.refresh()


func _print_probe(camera: Camera3D) -> void:
	var origin: Vector3 = camera.project_ray_origin(Vector2(_probe))
	var direction: Vector3 = camera.project_ray_normal(Vector2(_probe))
	var hits: Array = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh == null or mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		var hit: Variant = box.intersects_ray(origin, direction)
		if hit != null:
			var point: Vector3 = hit
			hits.append([origin.distance_to(point), str(mesh.get_path())])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for entry: Array in hits.slice(0, 25):
		print("NK2_OCCL probe %.2f %s" % [entry[0], entry[1]])
