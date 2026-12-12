# 验收：无（hd2d-city.md 第 9 节 B1 试样的剧情单挑侧视截图；非 GUT，带窗口运行）。
# 与 capture_city_side.gd 相同的单挑镜头与白天光照，单挑那一行取里斯本门 0 前（试样簇正面），
# 按变体各拍一张：before（不接管）、after（默认：一、两层户混排）、one（全一层户）、mix3（一到三层户混排）。
# 用法：godot --path . -s res://tests/visual/capture_city_houses_side.gd --
#   --outpath <目录> --data <内容目录> [--at 41,61] [--size 1920x1080]
extends SceneTree

const STANDS: Array[float] = [-1.6, 1.6]
const COLORS: Array[Color] = [Color("52a1cd"), Color("d26863")]
const VARIANTS: Dictionary = {
	"before": {"maps": {}},
	"after": {},
	"one": {"storey_weights": [1]},
	"mix3": {"storey_weights": [1, 1, 1]},
}
var _output: String = "user://capture"
var _data_path: String = ""
var _at: Vector2i = Vector2i(41, 61)
var _size: Vector2i = Vector2i(1920, 1080)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for index: int in args.size() - 1:
		var value: String = args[index + 1]
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data_path = value
			"--at":
				_at = Vector2i(value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int())
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output)
	DisplayServer.window_set_size(_size)
	var data: GameData = GameData.load_from(_data_path)
	var state: GameState = GameState.new_game(data, 0)
	state.world.current_port_id = 0
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art.strict = true
	var stage: Hd2dStage = Hd2dStage.new()
	root.add_child(stage)
	stage.configure(reader.scene(&"duel"))
	stage.art = art
	stage.apply_light(Hd2dLightPreset.from_desc(reader.lights(), &"day"))
	for index: int in STANDS.size():
		var fighter: Hd2dBillboard = Hd2dBillboard.new()
		fighter.show_texture(Hd2dPlaceholder.figure(COLORS[index]))
		fighter.flip_h = index == 1
		fighter.position = Vector3(STANDS[index], 0, 0)
		stage.world.add_child(fighter)
	stage.focus_on(Vector3(0, 0.8, 0))
	var houses: Dictionary = Hd2dSceneDesc.section(reader.city_props(), "houses")
	var base: Dictionary = houses.duplicate(true)
	for variant: String in VARIANTS:
		houses.clear()
		houses.merge(base, true)
		var changes: Dictionary = VARIANTS[variant]
		houses.merge(changes, true)
		var framing: Node3D = Hd2dCitySideFraming.build(data, state, reader, art, _at)
		if framing == null:
			push_error("搭不出侧视取景")
			quit(1)
			return
		stage.world.add_child(framing)
		for frame: int in 40:
			await process_frame
		var path: String = _output.path_join("side_%s.png" % variant)
		root.get_texture().get_image().save_png(path)
		print(
			(
				"NK2_HOUSES side variant=%s path=%s missing=%d"
				% [variant, path, art.strict_report().size()]
			)
		)
		stage.world.remove_child(framing)
		framing.free()
	quit(0)
