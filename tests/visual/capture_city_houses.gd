# 验收：无（hd2d-city.md 第 9 节 B1 试样截图与性能夹具；非 GUT，带窗口运行，窗口须在前台）。
# 里斯本城市 D 档镜头，同一站位按变体各拍一张：before（不接管，即改动前）、after（默认：一、两层户混排，Q6-B）、
# one（全一层户）、mix3（一到三层户混排，Q6 选檐口高）、all（全城可接管的簇都改，只为估性能）、
# glow0 与 glow1（夜景窗光不亮与全亮，9.13.7）、o2、o3（烛光颜色亮度候选）；
# before、after 另拍夜晚。每个变体在第一处站位白天量性能：城市几何三角面（全部、分户部分）、
# 一帧的绘制调用与图元数、连续 frames 帧的帧间隔与 3D 视口 GPU、CPU 渲染时间（p50、p95）。
# macOS 窗口模式下合成器仍按刷新率节流，关垂直同步后帧间隔照样贴着 16.7 毫秒（docs/release/perf.md），
# 所以比较各变体看渲染时间（RenderingServer.viewport_get_measured_render_time_*），不看帧间隔。
# 用法：godot --path . -s res://tests/visual/capture_city_houses.gd --
#   --outpath <目录> --data <内容目录> [--spots "a:39,61;b:36,48"] [--size 1920x1080] [--tier 2]
#   [--variants before,after,one,mix3,all] [--frames 240] [--tag 1080_high] [--look 0] [--port 0]
# --port 选港（默认 0 里斯本；北欧推广拍伦敦用 29），站位格按该港地图写。
# --look 大于 0 时镜头对准主角以北这么多米（主角站在建筑南边的街上，整栋楼连屋顶入画），并关掉遮挡半透明。
# --overview 大于 0 时拍全景（B2 里斯本全城对比图）：俯角不变，镜头拉到这么多米、对准城区中心、不限位，
# 关移轴与雾（--center x,z 改对准的点，如清真寺）；每个变体只拍白天一张（站位只取第一个），文件名 h_overview_day_<变体>_<tag>.png。
extends SceneTree

const VARIANTS: Dictionary = {
	"before": {"maps": {}},
	"after": {},
	"one": {"storey_weights": [1]},
	# RC-073 剖开高度候选（houses.cutaway_m）：挡人的那户掀顶后墙只留这么高。
	"cut10": {"cutaway_m": 1.0},
	"cut20": {"cutaway_m": 2.0},
	"mix3": {"storey_weights": [1, 1, 1]},
	"all": {"all": true},
	# 9.13.7 夜景窗光三档：不亮、三分之一（after 缺省）、开着的窗全亮。
	"glow0": {"night_windows": {"every": 0}},
	# 变体整段替换 night_windows，颜色、亮度须与 city_props.json 同步写全。
	"glow1":
	{"night_windows": {"every": 1, "color": "#ff3c00", "energy": {"night": 14.0, "evening": 7.0}}},
	# 烛光颜色、亮度候选（主导 2026-10-26：太弱太白），全亮便于比。
	"o2": {"night_windows": {"every": 1, "color": "#ff4a00", "energy": {"night": 8.0}}},
	"o3": {"night_windows": {"every": 1, "color": "#ff3c00", "energy": {"night": 14.0}}},
}
## 拍夜晚的变体。
const NIGHT: Array[String] = ["before", "after", "glow0", "glow1", "o2", "o3"]
## 拍白天、夜里时把游戏时钟拨到同一时段，顶栏时刻与画面一致（一天 72 tick，每 tick 20 分钟）。
const LIGHT_TICKS: Dictionary = {&"day": 24, &"night": 63}

var _output: String
var _spots: String = "a:39,61;b:36,48"
var _size: Vector2i = Vector2i(1920, 1080)
var _tier: int = Hd2dStage.TIER_HIGH
var _variants: PackedStringArray = ["before", "after", "one", "mix3", "all"]
var _frames: int = 240
var _tag: String = "shot"
var _look: float = 0.0
var _overview: float = 0.0
## 全景对准的点（xz，米）；默认城区中心。
var _center: Vector2 = Vector2(48.0, 38.0)
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _port: int = 0
var _main: GameMain
## 屏幕点（像素，按 --size）：截图后打印过这点的视线依次打到的网格节点（查画面上某条线属于哪个节点）。
var _probes: Array[Vector2] = []


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("city-houses")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
			"--spots":
				_spots = value
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--tier":
				_tier = value.to_int()
			"--variants":
				_variants = value.split(",", false)
			"--frames":
				_frames = value.to_int()
			"--tag":
				_tag = value
			"--look":
				_look = value.to_float()
			"--overview":
				_overview = value.to_float()
			"--center":
				_center = Vector2(
					value.get_slice(",", 0).to_float(), value.get_slice(",", 1).to_float()
				)
			"--port":
				_port = value.to_int()
			"--probe":
				for point: String in value.split(";", false):
					_probes.append(
						Vector2(
							point.get_slice(",", 0).to_float(), point.get_slice(",", 1).to_float()
						)
					)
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
	_main = main
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if DisplayServer.get_name() == "headless":
		root.size = _size
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = _tier
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	# 顶栏读协调器的会话：换成夹具的会话，拍夜景时拨的时钟才显示得出来。
	main.presentation.attach_session(session)
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(_port), _port)
	session.ctx.state.world.current_port_id = _port
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	while view.is_building():
		await process_frame
	view.animation_speed = 0.0
	var houses: Dictionary = Hd2dSceneDesc.section(view.desc_reader.city_props(), "houses")
	var base: Dictionary = houses.duplicate(true)
	var empty: Array[CityActor] = []
	for variant: String in _variants:
		houses.clear()
		houses.merge(base, true)
		var changes: Dictionary = VARIANTS.get(variant, {})
		houses.merge(changes, true)
		view._loaded_map = -1
		view.refresh()
		while view.is_building():
			await process_frame
		var first: bool = true
		for item: String in _spots.split(";", false):
			var spot: String = item.get_slice(":", 0)
			var coords: String = item.get_slice(":", 1)
			var cell: Vector2i = Vector2i(
				coords.get_slice(",", 0).to_int(), coords.get_slice(",", 1).to_int()
			)
			if CityMapRules.is_blocked(city._walk.map, cell):
				print("NK2_HOUSES 站位 %s %s 不可站" % [spot, cell])
			city._walk.camera = Vector2i(clampi(cell.x - 11, 0, 72), clampi(cell.y - 11, 0, 72))
			city._walk.relative = cell - city._walk.camera
			city._walk.actors = empty
			view.refresh()
			if _look > 0.0:
				view.stage.focus_on(view.hero.position - Vector3(0, 0, _look))
				view.geometry.set_focus(Vector2(0.5, 0.5), 0.0, 0.0)
			if _overview > 0.0:
				_frame_overview(view)
				spot = "overview"
			var lights: Array[StringName] = [&"day"]
			if first and NIGHT.has(variant):
				lights.append(&"night")
			for light: StringName in lights:
				_light(view, light)
				await _shoot(view, variant, spot, light)
				if first and light == &"day":
					await _measure(view, variant)
			first = false
	ToolQuit.quit(self, 0)


## 全景：俯角不变，镜头拉远对准城区中心（地图上 48、38 米），不限位；关移轴、雾与遮挡半透明。
func _frame_overview(view: Hd2dCityView) -> void:
	var rig: Hd2dCameraRig = view.stage.rig
	rig.bounds = Rect2()
	rig.distance = _overview
	rig.camera.far = maxf(400.0, _overview * 3.0)
	rig.focus_on(Vector3(_center.x, 0.0, _center.y))
	view.stage.tilt.visible = false
	view.stage.environment.fog_enabled = false
	view.geometry.set_focus(Vector2(0.5, 0.5), 0.0, 0.0)


func _light(view: Hd2dCityView, key: StringName) -> void:
	var preset: Hd2dLightPreset = Hd2dLightPreset.from_desc(view.desc_reader.lights(), key)
	view.session.ctx.state.calendar.tick = LIGHT_TICKS.get(key, 24)
	_main.presentation._update_hud()
	view.stage.apply_light(preset)
	view.hero.set_sprite_tint(preset.sprite_tint)
	view.set_hero_light(key)
	view.geometry.houses.set_glow(key)
	var glow: Array[ShaderMaterial] = view.geometry.houses.glow_materials
	if not glow.is_empty():
		print(
			(
				"NK2_HOUSES glow light=%s materials=%d emission=%s"
				% [key, glow.size(), glow[0].get_shader_parameter(&"emission_color")]
			)
		)


func _shoot(view: Hd2dCityView, variant: String, spot: String, light: StringName) -> void:
	# 整片淡出按秒渐变（RCW-0041）；截图直接取终态。
	view._settle_fades()
	for frame: int in 3:
		await process_frame
	view.hero._process(0.0)
	await create_timer(0.8).timeout
	RenderingServer.force_draw(false)
	var path: String = _output.path_join("h_%s_%s_%s_%s.png" % [spot, light, variant, _tag])
	var image: Image = root.get_texture().get_image()
	if image != null:
		image.save_png(path)
	print("NK2_HOUSES shot variant=%s spot=%s light=%s path=%s" % [variant, spot, light, path])
	for point: Vector2 in _probes:
		_probe(view, spot, point)


## 过屏幕点 point 的视线依次打到的三角面：节点名、距离、世界坐标、面法线（由近到远）。
func _probe(view: Hd2dCityView, spot: String, point: Vector2) -> void:
	var camera: Camera3D = view.stage.rig.camera
	var origin: Vector3 = camera.project_ray_origin(point)
	var direction: Vector3 = camera.project_ray_normal(point)
	var hits: Array[Array] = []
	for node: Node in view.find_children("*", "GeometryInstance3D", true, false):
		var parts: Array[Array] = []
		if node is MultiMeshInstance3D:
			var multi: MultiMeshInstance3D = node as MultiMeshInstance3D
			if (
				multi.multimesh == null
				or multi.multimesh.mesh == null
				or not multi.is_visible_in_tree()
			):
				continue
			for item: int in (
				multi.multimesh.visible_instance_count
				if multi.multimesh.visible_instance_count >= 0
				else multi.multimesh.instance_count
			):
				parts.append(
					[
						multi.multimesh.mesh,
						multi.global_transform * multi.multimesh.get_instance_transform(item),
						"%s#%d" % [multi.get_path(), item],
						multi.material_override
					]
				)
		elif node is MeshInstance3D:
			var instance: MeshInstance3D = node as MeshInstance3D
			if instance.mesh == null or not instance.is_visible_in_tree():
				continue
			parts.append(
				[
					instance.mesh,
					instance.global_transform,
					str(instance.get_path()),
					instance.material_override
				]
			)
		for part: Array in parts:
			var mesh: Mesh = part[0]
			var xform: Transform3D = part[1]
			var box: AABB = xform * mesh.get_aabb()
			if box.grow(0.05).intersects_ray(origin, direction) == null:
				continue
			var faces: PackedVector3Array = mesh.get_faces()
			for index: int in range(0, faces.size(), 3):
				var a: Vector3 = xform * faces[index]
				var b: Vector3 = xform * faces[index + 1]
				var c: Vector3 = xform * faces[index + 2]
				var hit: Variant = Geometry3D.ray_intersects_triangle(origin, direction, a, b, c)
				if hit != null:
					var at: Vector3 = hit
					var normal: Vector3 = (b - a).cross(c - a).normalized()
					hits.append([origin.distance_to(at), part[2], at, normal, _fate(part[3], at)])
	hits.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var boxes: Array[AABB] = view._house_fades.boxes()
	print("NK2_PROBE boxes=%s cuts=%s" % [boxes, view._house_fades.cuts(boxes)])
	for house: Hd2dCityHouses.House in view.geometry.houses.houses:
		for hit: Array in hits.slice(0, 12):
			var at: Vector3 = hit[2]
			if (
				at.x >= house.wx0 - 0.05
				and at.x <= house.wx1 + 0.05
				and at.z >= house.wz0 - 0.05
				and at.z <= house.wz1 + 0.05
			):
				print(
					(
						"NK2_PROBE house x=%.1f..%.1f z=%.1f..%.1f eave=%.2f kind=%s box=%s near=%s"
						% [
							house.wx0,
							house.wx1,
							house.wz0,
							house.wz1,
							house.eave,
							house.kind,
							Hd2dCityOccluders.bounds(house),
							at
						]
					)
				)
				break
	for hit: Array in hits.slice(0, 12):
		print(
			(
				"NK2_PROBE fate=%s spot=%s px=%s d=%.2f node=%s at=%s n=%s"
				% [hit[4], spot, point, hit[0], hit[1], hit[2], hit[3]]
			)
		)


## 按遮挡着色器的整片淡出规则估这一点的下场（不含主角周围圆形淡出与压顶线朝向）：cut 丢弃、half 半透明、solid 实心。
func _fate(material: Variant, at: Vector3) -> String:
	if not material is ShaderMaterial:
		return "other"
	var shader: ShaderMaterial = material
	if shader == null:
		return "other"
	var count_param: Variant = shader.get_shader_parameter(&"fade_box_count")
	if count_param == null:
		return "solid"
	var count: int = count_param
	var lows: PackedVector3Array = shader.get_shader_parameter(&"fade_box_min")
	var highs: PackedVector3Array = shader.get_shader_parameter(&"fade_box_max")
	var weights: PackedFloat32Array = shader.get_shader_parameter(&"fade_box_weight")
	var cuts: PackedFloat32Array = shader.get_shader_parameter(&"fade_box_cut")
	var roof_param: Variant = shader.get_shader_parameter(&"roof_part")
	var roof: bool = roof_param == true
	var fate: String = "solid"
	for index: int in mini(count, lows.size()):
		if AABB(lows[index], highs[index] - lows[index]).grow(0.001).has_point(at):
			var cut: bool = at.y > cuts[index] or (roof and cuts[index] < 1.0e5)
			if cut and weights[index] >= 0.999:
				return "cut"
			fate = "half"
	return fate


## 几何三角面（全城、分户部分）、一帧的绘制调用与图元、连续 _frames 帧的帧间隔与渲染时间。
func _measure(view: Hd2dCityView, variant: String) -> void:
	var total: int = 0
	var houses: int = 0
	var house_nodes: int = 0
	for node: Node in view._geometry.find_children("*", "GeometryInstance3D", true, false):
		var faces: int = 0
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			faces = (node as MeshInstance3D).mesh.get_faces().size() / 3
		elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
			var multi: MultiMesh = (node as MultiMeshInstance3D).multimesh
			if multi.mesh != null:
				faces = multi.mesh.get_faces().size() / 3 * multi.instance_count
		total += faces
		if String(node.name).begins_with("Houses_"):
			houses += faces
			house_nodes += 1
	var count: int = view.geometry.houses.houses.size() if view.geometry != null else 0
	for frame: int in 30:
		await process_frame
	var draws: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var primitives: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	var objects: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME
	)
	var rid: RID = view.stage.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for frame: int in 10:
		await process_frame
	var frames: PackedFloat32Array = PackedFloat32Array()
	var gpu: PackedFloat32Array = PackedFloat32Array()
	var cpu: PackedFloat32Array = PackedFloat32Array()
	var last: int = Time.get_ticks_usec()
	for frame: int in _frames:
		await process_frame
		var now: int = Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	RenderingServer.viewport_set_measure_render_time(rid, false)
	print(
		(
			(
				"NK2_HOUSES perf variant=%s tag=%s houses=%d house_nodes=%d city_tris=%d "
				+ "house_tris=%d tris_per_house=%d draw_calls=%d objects=%d primitives=%d "
				+ "frame_p50=%.2f frame_p95=%.2f gpu_p50=%.2f gpu_p95=%.2f cpu_p50=%.2f cpu_p95=%.2f "
				+ "vsync=%d"
			)
			% [
				variant,
				_tag,
				count,
				house_nodes,
				total,
				houses,
				houses / maxi(1, count),
				draws,
				objects,
				primitives,
				_pct(frames, 0.5),
				_pct(frames, 0.95),
				_pct(gpu, 0.5),
				_pct(gpu, 0.95),
				_pct(cpu, 0.5),
				_pct(cpu, 0.95),
				DisplayServer.window_get_vsync_mode()
			]
		)
	)


static func _pct(values: PackedFloat32Array, q: float) -> float:
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]
