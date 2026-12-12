# 验收：无（主导 2026-10-27 派单：逐港进城核查；非 GUT，带窗口运行，窗口须在前台）。
# 按 --ports 列出的港逐个进城（CityWalkRules.enter，站在码头门下），记进城搭建耗时；主角依次站到每道门下一格
# 拍一张图（看灰屏、穿模、门被挡），在进城处连续 --frames 帧量帧间隔与渲染时间（帧率掉到 30 以下记 SLOW）。
# 用法：godot --path . -s res://tests/visual/capture_city_ports.gd --
#   --outpath <目录> --data <内容目录> [--ports 1,2,8] [--size 1280x720] [--tier 2] [--frames 120]
#   [--release 1] [--entry-only 1] [--overview 4] [--no-goal 1] [--at 55,35;85,35]
# --at：每港另让主角站到列出的格（分号分隔）各拍一张游玩镜头（p<港>_at_<x>_<y>.png，按挪后的格命名），看前景遮挡；
#   挡格挪到最近的可站格并记 NK2_PORT at_moved。
# --release 1：模拟发布导出（art_release 特性，ArtResolver 严格模式：不读原版图像），每港新增的缺图记 NK2_PORT missing；
# --entry-only 1：只在进城处拍一张游玩镜头（p<港>_entry.png），不逐门拍；--frames 0 不量帧率。
# --no-goal 1：把剧情推过开局章（personal_phase 第 2 章），不出若昂开局的目标条，给用户看的图用。
# --overview <倍数>：另拍一张全港拉远图（p<港>_overview.png）：镜头距离乘这个倍数、不限位，对准地图中心；
#   --overview-at x,z 时对准这一格（如王宫城堡全貌）。
# --burst x1,z1;x2,z2：镜头区域进出连拍（RC-457 王宫区拉远）：主角先站 x1,z1（区域外）等镜头到位，瞬移到 x2,z2
#   （区域内）后每 0.07 秒拍一张共 10 张（p<港>_burst_in_NN.png），再瞬移回 x1,z1 同样拍 10 张（_burst_out_NN）。
# 输出：<目录>/p<港>_<门序>_b<建筑号>.png；日志行 NK2_PORT build|name|door|entry|missing|perf。
extends SceneTree

var _output: String = ""
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _ports: PackedStringArray = ["1"]
var _size: Vector2i = Vector2i(1280, 720)
var _tier: int = 2
var _frames: int = 120
var _release: bool = false
var _entry_only: bool = false
var _overview: float = 0.0
var _overview_at: Vector2i = Vector2i(-1, -1)
var _no_goal: bool = false
var _dry: bool = false
var _at: Array[Vector2i] = []
var _burst: Array[Vector2i] = []
## 严格模式的缺图清单是累计的：只打这一港新增的条目。
var _missing_seen: Dictionary = {}


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("city-ports")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
			"--ports":
				_ports = value.split(",", false)
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--tier":
				_tier = value.to_int()
			"--frames":
				_frames = value.to_int()
			"--release":
				_release = value == "1"
			"--entry-only":
				_entry_only = value == "1"
			"--overview":
				_overview = value.to_float()
			"--burst":
				for pair: String in value.split(";"):
					var xz: PackedStringArray = pair.split(",")
					if xz.size() == 2:
						_burst.append(Vector2i(xz[0].to_int(), xz[1].to_int()))
			"--overview-at":
				var parts: PackedStringArray = value.split(",")
				if parts.size() == 2:
					_overview_at = Vector2i(parts[0].to_int(), parts[1].to_int())
			"--no-goal":
				_no_goal = value == "1"
			"--dry":
				_dry = value == "1"
			"--at":
				for item: String in value.split(";", false):
					_at.append(
						Vector2i(item.get_slice(",", 0).to_int(), item.get_slice(",", 1).to_int())
					)
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	if _release:
		# 用静态函数、退出前还原（同 playtest_driver、release_story_ending_walk）：
		# 静态变量里留着 lambda 时，退出清理会报 recursive_mutex lock failed、退出码 134。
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
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = _tier
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	if _no_goal:
		session.ctx.state.story.personal_phase = 2
	main.session = session
	# 顶栏港名、目标条按协调器的会话取（同 capture_city_houses.gd）。
	main.presentation.attach_session(session)
	# 底边操作提示亮 5 秒后淡出（HdKeyHints.HOLD）；各港搭建耗时不同，拍图时一律常亮，免得有的港有、有的港没有。
	main.presentation.hud.key_hints.steady = true
	var city: CityService = session.ctx.services.city
	var empty: Array[CityActor] = []
	for text: String in _ports:
		var port: int = text.to_int()
		var map: CityMapDef = data.city_map(port)
		if map == null:
			print("NK2_PORT build port=%d result=no_map" % port)
			continue
		city._walk = CityWalkRules.enter(map, port)
		session.ctx.state.world.current_port_id = port
		var started: int = Time.get_ticks_msec()
		main.switch_stage(GameFlow.Phase.PORT)
		var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
		view._loaded_map = -1
		view.refresh()
		while view.is_building():
			await process_frame
		print(
			(
				"NK2_PORT build port=%d region=%s tileset=%d ms=%d"
				% [port, view.region, map.tileset_id, Time.get_ticks_msec() - started]
			)
		)
		_report_even(view, port)
		if _dry:
			# 空跑（主导 2026-11-21：开窗前先无头过一遍）：只建城、出普查日志，不拍。
			continue
		view.animation_speed = 0.0
		var entry: Vector2i = city._walk.camera + city._walk.relative
		print("NK2_PORT name port=%d name=%s" % [port, _port_name(main, session, port)])
		if _entry_only:
			var shot: String = _output.path_join("p%d_entry.png" % port)
			await _shoot(view, shot)
			var strict: bool = view.resolver != null and view.resolver.strict
			print(
				(
					"NK2_PORT entry port=%d region=%s strict=%s path=%s"
					% [port, view.region, strict, shot]
				)
			)
		if _overview > 0.0:
			await _shoot_overview(view, map, port)
		for wanted: Vector2i in _at:
			var cell: Vector2i = _standable(map, wanted)
			if cell != wanted:
				print("NK2_PORT at_moved port=%d from=%s to=%s" % [port, wanted, cell])
			city._walk.camera = Vector2i(clampi(cell.x - 12, 0, 72), clampi(cell.y - 13, 0, 72))
			city._walk.relative = cell - city._walk.camera
			city._walk.actors = empty
			view.refresh()
			var spot: String = _output.path_join("p%d_at_%d_%d.png" % [port, cell.x, cell.y])
			await _shoot(view, spot)
			print("NK2_PORT at port=%d cell=%s path=%s" % [port, cell, spot])
		if _burst.size() == 2:
			await _shoot_burst(city, view, port)
		if _release:
			_report_missing(view.resolver, port)
		if _frames > 0:
			await _measure(view, port)
		if _entry_only:
			continue
		var index: int = 0
		for door: Dictionary in map.doors:
			var x: int = door["x"]
			var y: int = door["y"]
			var building: int = door["building_id"]
			if x > 94 or y > 93:
				continue
			var cell: Vector2i = Vector2i(x, y + 1)
			var blocked: bool = CityMapRules.is_blocked(map, cell)
			city._walk.camera = Vector2i(clampi(cell.x - 12, 0, 72), clampi(cell.y - 13, 0, 72))
			city._walk.relative = cell - city._walk.camera
			city._walk.actors = empty
			view.refresh()
			var path: String = _output.path_join("p%d_%02d_b%d.png" % [port, index, building])
			await _shoot(view, path)
			print(
				(
					"NK2_PORT door port=%d index=%d building=%d cell=%s blocked=%s path=%s"
					% [port, index, building, cell, blocked, path]
				)
			)
			index += 1
		city._walk.camera = Vector2i(clampi(entry.x - 12, 0, 72), clampi(entry.y - 13, 0, 72))
		city._walk.relative = entry - city._walk.camera
	ArtResolver.feature_probe = OS.has_feature
	ToolQuit.quit(self, 0)


## 港名：补给港改过名的用 custom_name，其余用港名文本。
## 等比摆放普查：用了 _door 补件、换件、回退的户数（开关关时全为 0）。
func _report_even(view: Hd2dCityView, port: int) -> void:
	if view.geometry == null or view.geometry.houses == null:
		return
	var houses: Hd2dCityHouses = view.geometry.houses
	var door_variants: int = 0
	# 房型 → [户数, 现状高合计, 等比后高合计]（米，模型包围盒高乘高度缩放；檐口高按同一比例变）
	var heights: Dictionary = {}
	for house: Hd2dCityHouses.House in houses.houses:
		if not house.has_meta(Hd2dCityHouseModels.PICK_META):
			continue
		var picked: String = house.get_meta(Hd2dCityHouseModels.PICK_META)
		if picked.ends_with("_door"):
			door_variants += 1
		if not house.has_meta(Hd2dCityHouseModels.META):
			continue
		var entry: Dictionary = house.get_meta(Hd2dCityHouseModels.META)
		var key: Vector2i = Vector2i(house.x0, house.z0)
		var original: String = picked
		if houses.door_swaps.has(key):
			var pair: Array = houses.door_swaps[key]
			original = str(pair[0])
		var art: ArtResolver = view.geometry.art
		var old_box: AABB = Hd2dCityHouseModels.model_box(art, original, entry)
		var new_box: AABB = Hd2dCityHouseModels.model_box(art, picked, entry)
		if old_box.size == Vector3.ZERO or new_box.size == Vector3.ZERO:
			continue
		var old_h: float = (
			old_box.size.y * Hd2dCityHouseEven.before_height_scale(house, entry, old_box.size)
		)
		var even: Vector3 = Hd2dCityHouseEven.scale(houses, house, entry, new_box, picked)
		var new_h: float = old_h if even == Vector3.ZERO else new_box.size.y * even.y
		var row: Array = heights.get(original, [0, 0.0, 0.0])
		row[0] += 1
		row[1] += old_h
		row[2] += new_h
		heights[original] = row
	for model: String in heights:
		var row: Array = heights[model]
		var count: int = row[0]
		var old_sum: float = row[1]
		var new_sum: float = row[2]
		print(
			(
				"NK2_PORT even_height port=%d model=%s houses=%d before_m=%.2f after_m=%.2f ratio=%.2f"
				% [
					port,
					model.get_slice(":model:", 1),
					count,
					old_sum / count,
					new_sum / count,
					new_sum / maxf(old_sum, 0.001)
				]
			)
		)
	print(
		(
			"NK2_PORT even port=%d on=%s door_variants=%d swaps=%d short=%d"
			% [
				port,
				not Hd2dCityHouseEven.rule(view.geometry).is_empty(),
				door_variants,
				houses.door_swaps.size(),
				houses.door_short.size()
			]
		)
	)


func _port_name(main: GameMain, session: GameSession, port: int) -> String:
	for location: PortLocation in session.ctx.state.port_locations:
		if location.id != port:
			continue
		if not location.custom_name.is_empty():
			return location.custom_name
		return main.ui.label(TextRef.of(StringName(location.name_text_id)))
	return "?"


func _report_missing(resolver: ArtResolver, port: int) -> void:
	if resolver == null:
		return
	for row: Dictionary in resolver.strict_report():
		var key: String = "%s|%s" % [row.get("id", ""), row.get("requested", "")]
		if _missing_seen.has(key):
			continue
		_missing_seen[key] = true
		print(
			(
				"NK2_PORT missing port=%d id=%s requested=%s reason=%s"
				% [port, row.get("id", ""), row.get("requested", ""), row.get("reason", "")]
			)
		)


## 全港拉远：镜头距离乘 _overview、去掉限位，对准地图中心拍一张，拍完还原。
func _shoot_overview(view: Hd2dCityView, map: CityMapDef, port: int) -> void:
	var rig: Hd2dCameraRig = view.stage.rig
	var keep_distance: float = rig.distance
	var keep_bounds: Rect2 = rig.bounds
	rig.distance = keep_distance * _overview
	rig.bounds = Rect2()
	var middle: Vector3 = Vector3(
		map.width * view.cell_size * 0.5, 0.0, map.height * view.cell_size * 0.5
	)
	if _overview_at.x >= 0:
		middle = Vector3(_overview_at.x + 0.5, 0.0, _overview_at.y + 0.5) * view.cell_size
	view.stage.focus_on(middle)
	for frame: int in 3:
		await process_frame
	view.stage.focus_on(middle)
	await create_timer(0.4).timeout
	RenderingServer.force_draw(false)
	var path: String = _output.path_join("p%d_overview.png" % port)
	root.get_texture().get_image().save_png(path)
	print("NK2_PORT overview port=%d path=%s" % [port, path])
	rig.distance = keep_distance
	rig.bounds = keep_bounds


## --at 指定的格是挡格（脚下那行走不上去，原版人物占 2×2、脚踩下一行）时挪到最近的可站格：
## 人物不会画到水里或墙里（主导 2026-11-21：卑尔根 41 拍出“站在水里”是夹具把人放到挡格的假象）。
static func _standable(map: CityMapDef, cell: Vector2i) -> Vector2i:
	if not CityMapRules.is_blocked(map, cell):
		return cell
	for reach: int in range(1, 12):
		for dy: int in range(-reach, reach + 1):
			for dx: int in range(-reach, reach + 1):
				if maxi(absi(dx), absi(dy)) != reach:
					continue
				var other: Vector2i = cell + Vector2i(dx, dy)
				if not CityMapRules.is_blocked(map, other):
					return other
	return cell


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


## 主角瞬移到 cell（同 --at 的摆法）。
func _place(city: CityService, view: Hd2dCityView, cell: Vector2i) -> void:
	city._walk.camera = Vector2i(clampi(cell.x - 12, 0, 72), clampi(cell.y - 13, 0, 72))
	city._walk.relative = cell - city._walk.camera
	view.refresh()


func _shoot_burst(city: CityService, view: Hd2dCityView, port: int) -> void:
	for leg: int in 2:
		var from: Vector2i = _burst[leg]
		var to: Vector2i = _burst[1 - leg]
		_place(city, view, from)
		await _settle(view)
		_place(city, view, to)
		for index: int in 10:
			await create_timer(0.07).timeout
			RenderingServer.force_draw(false)
			var name: String = "p%d_burst_%s_%02d.png" % [port, "in" if leg == 0 else "out", index]
			root.get_texture().get_image().save_png(_output.path_join(name))
			print(
				(
					"NK2_PORT burst port=%d leg=%d frame=%d factor=%.3f"
					% [port, leg, index, view.zoom.factor]
				)
			)


## 等镜头区域的拉远、拉回走完（最多 2 秒）。
func _settle(view: Hd2dCityView) -> void:
	for frame: int in 3:
		await process_frame
	var waited: float = 0.0
	while view.zoom.progress < 1.0 and waited < 2.0:
		await create_timer(0.1).timeout
		waited += 0.1


func _shoot(view: Hd2dCityView, path: String) -> void:
	await _settle(view)
	view.hero._process(0.0)
	await create_timer(0.4).timeout
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png(path)


## 进城处连续 _frames 帧：帧间隔、渲染时间、一帧绘制调用与图元；帧间隔 p95 超过 33.3 毫秒记 SLOW。
func _measure(view: Hd2dCityView, port: int) -> void:
	for frame: int in 30:
		await process_frame
	var draws: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var primitives: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	var rid: RID = view.stage.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var frames: PackedFloat32Array = PackedFloat32Array()
	var gpu: PackedFloat32Array = PackedFloat32Array()
	var last: int = Time.get_ticks_usec()
	for frame: int in _frames:
		await process_frame
		var now: int = Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	RenderingServer.viewport_set_measure_render_time(rid, false)
	var p95: float = _pct(frames, 0.95)
	print(
		(
			(
				"NK2_PORT perf port=%d tier=%d draw_calls=%d primitives=%d "
				+ "frame_p50=%.2f frame_p95=%.2f gpu_p50=%.2f %s"
			)
			% [
				port,
				_tier,
				draws,
				primitives,
				_pct(frames, 0.5),
				p95,
				_pct(gpu, 0.5),
				"SLOW" if p95 > 33.3 else "ok"
			]
		)
	)


static func _pct(values: PackedFloat32Array, q: float) -> float:
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]
