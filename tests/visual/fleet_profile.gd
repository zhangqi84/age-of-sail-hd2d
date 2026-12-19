# #1897 用同一海面、镜头、船位比较旧版和现版。只测稳态渲染，不计载入、截图、AI 与航行结算。
# 在 record_sea_voyage.gd 的参数后加 --fleet-profile <旧版 content/art 目录>，不要用 --fixed-fps。
extends RefCounted

const ORDER: Array[int] = [
	16, 17, 10, 24, 23, 22, 15, 20, 21, 14, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 18, 19
]
const WARMUP: int = 48
const FRAMES: int = 180


static func run(view: Hd2dSeaView, output: String, baseline: String) -> int:
	var tree: SceneTree = view.get_tree()
	view.idle_steps = false
	view.refresh()
	for frame: int in 600:
		if view.presented:
			break
		await tree.process_frame
	if not view.presented or not FileAccess.file_exists(baseline.path_join("hd2d/index.json")):
		push_error("海面没有就绪，或旧版素材目录无效")
		return 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	view.player.hide()
	view.fleets.hide()
	var old: ArtResolver = ArtResolver.new(view.resolver.data_directory, baseline)
	var groups: Dictionary = {}
	for version: String in ["old", "new"]:
		var resolver: ArtResolver = old if version == "old" else view.resolver
		var ships: Array[Hd2dSeaShip] = []
		for i: int in ORDER.size():
			var ship: Hd2dSeaShip = Hd2dSeaShip.new()
			view.player.get_parent().add_child(ship)
			ship.hide()
			ship.show_type(resolver, view._ships_desc, ORDER[i], Color("c8312c"))
			if ship.model == null:
				push_error("船模载入失败 %s %s" % [version, ORDER[i]])
				return 1
			var cell: int = (i * 7 + 12) % 25
			ship.position = (
				view.player.position
				+ Vector3((cell % 5 - 2) * 5.0, 0, (floori(cell / 5.0) - 2) * 3.3)
			)
			ships.append(ship)
		groups[version] = ships
	var rid: RID = view.player.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var csv: FileAccess = FileAccess.open(output.path_join("fleet.csv"), FileAccess.WRITE)
	if csv == null:
		return 1
	csv.store_line("ships,version,pass,frame,ms,gpu_ms,draws,primitives")
	for count: int in [1, 10, 25]:
		var trial: int = 0
		for version: String in ["old", "new", "new", "old"]:
			var ships: Array[Hd2dSeaShip] = groups[version]
			for i: int in count:
				ships[i].show()
			var rows: PackedStringArray = []
			var previous: int = Time.get_ticks_usec()
			for frame: int in WARMUP + FRAMES:
				for i: int in count:
					ships[i].turn_to(Vector2.from_angle(2.34 + 0.22 * sin(frame * 0.034 + i)), true)
				await tree.process_frame
				var now: int = Time.get_ticks_usec()
				if frame >= WARMUP:
					var gpu: float = RenderingServer.viewport_get_measured_render_time_gpu(rid)
					var draws: int = RenderingServer.get_rendering_info(
						RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
					)
					var primitives: int = RenderingServer.get_rendering_info(
						RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
					)
					rows.append(
						(
							"%d,%s,%d,%d,%.3f,%.4f,%d,%d"
							% [
								count,
								version,
								trial,
								frame - WARMUP,
								(now - previous) * 0.001,
								gpu,
								draws,
								primitives
							]
						)
					)
				previous = now
			csv.store_line("\n".join(rows))
			csv.flush()
			print("FLEET ", count, " ", version, " ", trial, " ", rows[FRAMES - 1])
			if trial < 2 and count == ORDER.size():
				await RenderingServer.frame_post_draw
				tree.root.get_texture().get_image().save_png(output.path_join(version + ".png"))
			for ship: Hd2dSeaShip in ships:
				ship.hide()
			trial += 1
	csv.close()
	for group: Array in groups.values():
		for ship: Hd2dSeaShip in group:
			ship.queue_free()
	await tree.process_frame
	await tree.process_frame
	return 0


## 找一片能完整放下阵列的外海，避免岛屿遮挡船模。
static func open_water(map: WorldMapDef, port: Vector2i) -> Vector2i:
	for radius: int in range(0, 150, 6):
		for dx: int in range(-radius, radius + 1, 6):
			for dy: int in range(-radius, radius + 1, 6):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = port + Vector2i(dx, dy)
				if _clear(map, cell):
					print("FLEET sea ", cell)
					return cell
	return Vector2i(-1, -1)


static func _clear(map: WorldMapDef, center: Vector2i) -> bool:
	for dx: int in range(-16, 17):
		for dy: int in range(-11, 12):
			if not MoveRules.passable(map, center + Vector2i(dx, dy)):
				return false
	return true
