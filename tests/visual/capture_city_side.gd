# hd2d.md §11.4 V2-B：剧情单挑城市侧视取景截图（带窗口运行）。
# 用法：godot --path . -s res://tests/visual/capture_city_side.gd -- --outpath <目录> --data <内容目录>
#   [--port 0] [--size 1920x1080]
# 单挑场景描述（scenes/duel.json）的镜头与白天光照，加两名占位人物站在单挑中心两侧。
extends SceneTree

const STANDS: Array[float] = [-1.6, 1.6]
const COLORS: Array[Color] = [Color("52a1cd"), Color("d26863")]
var _output: String = "user://capture"
var _data_path: String = ""
var _port: int = 0
var _size: Vector2i = Vector2i(1920, 1080)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size() - 1:
		match args[index]:
			"--outpath":
				_output = args[index + 1]
			"--data":
				_data_path = args[index + 1]
			"--port":
				_port = args[index + 1].to_int()
			"--size":
				var parts: PackedStringArray = args[index + 1].split("x")
				_size = Vector2i(parts[0].to_int(), parts[1].to_int())
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output)
	DisplayServer.window_set_size(_size)
	var data: GameData = GameData.load_from(_data_path)
	var state: GameState = GameState.new_game(data, 0)
	state.world.current_port_id = _port
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art.strict = true
	var stage: Hd2dStage = Hd2dStage.new()
	root.add_child(stage)
	stage.configure(reader.scene(&"duel"))
	stage.art = art
	stage.apply_light(Hd2dLightPreset.from_desc(reader.lights(), &"day"))
	var framing: Node3D = Hd2dCitySideFraming.build(data, state, reader, art)
	if framing == null:
		push_error("港 %d 搭不出侧视取景" % _port)
		quit(1)
		return
	stage.world.add_child(framing)
	for index: int in STANDS.size():
		var fighter: Hd2dBillboard = Hd2dBillboard.new()
		fighter.show_texture(Hd2dPlaceholder.figure(COLORS[index]))
		fighter.flip_h = index == 1
		fighter.position = Vector3(STANDS[index], 0, 0)
		stage.world.add_child(fighter)
	stage.focus_on(Vector3(0, 0.8, 0))
	for frame: int in 40:
		await process_frame
	var path: String = _output.path_join("city_side_port_%d.png" % _port)
	root.get_texture().get_image().save_png(path)
	print("NK2_CITY_SIDE ", path, " missing=", art.strict_report().size())
	quit(0)
