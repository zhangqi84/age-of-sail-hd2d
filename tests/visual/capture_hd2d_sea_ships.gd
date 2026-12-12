# 验收：无（海上船模尺寸联系表；非 GUT，带窗口运行）。
# 25 种船按海上镜头（俯角 55°、视野角 14°、画面宽 34 格，同 sea.json camera）同比例并排，船头朝东，
# 左上角放一块港口徽标作参照。每艘船打印屏幕位置与格数，供 PIL 标注船号、船名。
# 用法：godot --path . -s res://tests/visual/capture_hd2d_sea_ships.gd -- --outpath <目录>
extends SceneTree

const COLUMNS: int = 7
const SPACING: Vector2 = Vector2(4.4, 4.0)
var _output: String = OS.get_user_data_dir().path_join("hd2d-sea-ships")
## --legacy：按改前的旧规则（设计船长 ÷ 15.333 米每格，封顶 3.2 格）出图，供对比。
var _legacy: bool = false


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func() -> void: quit(3))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in range(0, args.size() - 1):
		if args[index] == "--outpath":
			_output = args[index + 1]
	_legacy = args.has("--legacy")
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	var desc: Dictionary = Hd2dSceneDesc.new().scene(&"sea")
	var ships: Dictionary = Hd2dSceneDesc.section(desc, "ships")
	var camera_desc: Dictionary = Hd2dSceneDesc.section(desc, "camera")
	var world: Node3D = Node3D.new()
	root.add_child(world)
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("2f6a9a")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c8d4e0")
	environment.ambient_light_energy = 0.6
	var holder: WorldEnvironment = WorldEnvironment.new()
	holder.environment = environment
	world.add_child(holder)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, -30, 0)
	sun.light_color = Color("ffe2b4")
	world.add_child(sun)
	var rows: int = ceili(26.0 / COLUMNS)
	var center: Vector3 = Vector3((COLUMNS - 1) * SPACING.x / 2.0, 0, (rows - 1) * SPACING.y / 2.0)
	var camera: Camera3D = Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = Hd2dSceneDesc.number(camera_desc, "fov", 14.0)
	var pitch: float = deg_to_rad(Hd2dSceneDesc.number(camera_desc, "pitch", 55.0))
	var distance: float = Hd2dSceneDesc.number(camera_desc, "distance", 138.4)
	camera.position = center + Vector3(0, sin(pitch) * distance, cos(pitch) * distance)
	camera.far = distance * 3.0
	world.add_child(camera)
	camera.look_at(center)
	camera.make_current()
	var resolver: ArtResolver = ArtResolver.new()
	var flag: Color = Hd2dSceneDesc.color(ships, "player_flag", Color.RED)
	var plaque_scene: PackedScene = resolver.resolve_model(&"hd2d:sea:port:plaque")
	var slots: Array[Vector3] = []
	for index: int in 26:
		slots.append(
			Vector3((index % COLUMNS) * SPACING.x, 0, int(index / float(COLUMNS)) * SPACING.y)
		)
	if plaque_scene != null:
		var plaque: Node3D = plaque_scene.instantiate() as Node3D
		plaque.scale = (
			Vector3.ONE
			* Hd2dSceneDesc.number(Hd2dSceneDesc.section(desc, "ports"), "plaque_scale", 1.25)
		)
		plaque.position = slots[0]
		world.add_child(plaque)
	var placed: Array[Hd2dSeaShip] = []
	for type_id: int in 25:
		var ship: Hd2dSeaShip = Hd2dSeaShip.new()
		world.add_child(ship)
		ship.position = slots[type_id + 1]
		ship.show_type(resolver, ships, type_id, flag)
		ship.set_heading(2)
		if _legacy and ship.model != null:
			var lengths: Array = ships.get("length_m", [])
			var meters: float = lengths[type_id]
			ship.length_cells = minf(3.2, meters / 15.333)
			ship.model.scale = Vector3.ONE * ship.length_cells
		placed.append(ship)
	for frame: int in 20:
		await process_frame
	var plaque_at: Vector2i = _screen(camera, slots[0])
	print("NK2_SHIPS_PLAQUE x=%d y=%d" % [plaque_at.x, plaque_at.y])
	for ship: Hd2dSeaShip in placed:
		var at: Vector2i = _screen(camera, ship.position)
		print(
			(
				"NK2_SHIPS_ROW id=%d cells=%.2f x=%d y=%d model=%s"
				% [ship.ship_type, ship.length_cells, at.x, at.y, ship.model != null]
			)
		)
	var image: Image = root.get_texture().get_image()
	var path: String = _output.path_join("sea_ships_legacy.png" if _legacy else "sea_ships.png")
	image.save_png(path)
	print("NK2_SHIPS_SHOT path=%s" % path)
	quit(0)


func _screen(camera: Camera3D, point: Vector3) -> Vector2i:
	var at: Vector2 = camera.unproject_position(point)
	return Vector2i(roundi(at.x), roundi(at.y))
