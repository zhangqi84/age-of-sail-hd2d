# 验收：ACC-M13-PRESENT。使用 NEWKOUKAI2_DATA 和 Metal Forward+ 复拍海上贴底栏及四档风流。
extends SceneTree

var _output: String = ProjectSettings.globalize_path("res://.godot/v2-shots")
var _size := Vector2i(1920, 1080)


func _initialize() -> void:
	HdReleaseTest.use_release()
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output)
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	main.content_directory = OS.get_environment("NEWKOUKAI2_DATA")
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
	for frame: int in 6:
		await process_frame
	main.ui.text_service._load_directory("res://content/text/ui", true)
	var session := GameSession.new(data, main.interaction, EventBus.new())
	session.reset_title()
	var hero: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero
	session.ctx.state.meta.hero = hero
	NewGameFlow.commit(session)
	main.session = session
	main.presentation.attach_session(session)
	var state: GameState = session.ctx.state
	var fleet: FleetService = session.ctx.services.fleet
	var uid: int = fleet.acquire_ship_at(10, 0, false, &"fixture")
	fleet.prepare_ship(uid, 0, 185)
	fleet.descriptor(uid).crew = 75
	state.player.money = 12560
	state.ship(uid).custom_name = "圣克鲁斯号"
	var cargo: ShipInventory = ShipRules.inventory(state, uid)
	cargo.captain_id = hero
	cargo.crew_health = 95
	cargo.food = 1700
	cargo.water = 1500
	cargo.materials = 30
	cargo.ammunition = 60
	state.world.current_port_id = -1
	state.world.total_charted = 12
	var port: PortDef = data.port(0)
	var player: Fleet = state.player_fleet()
	player.world_x = port.world_x - 5
	player.world_y = port.world_y + 2
	player.heading = 4
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
	state.calendar.tick = 30
	var voyage: VoyageControl = state.voyage
	voyage.anchored = false
	voyage.wind_direction = 7
	voyage.current_direction = 5
	voyage.wind_speed = 5
	voyage.current_speed = 4
	main.switch_stage(GameFlow.Phase.SEA)
	var view: Hd2dSeaView = main.interaction.sea_view as Hd2dSeaView
	for frame: int in 600:
		if view.presented:
			break
		await process_frame
	var hud: GameHud = main.presentation.hud
	main.presentation._update_hud()
	print(
		"海面 ",
		view.ground.is_streaming(),
		" 船型 ",
		view.player.ship_type,
		" 桅旗 ",
		view.player.pennant
	)
	for frame: int in 60:
		await process_frame
	if "--bench" in OS.get_cmdline_user_args():
		await _benchmark(view, player, world, voyage)
		ToolQuit.quit(self, 0)
		return
	await _shot("hud_1080_slim", hud)
	hud.fleet_bar.set_collapsed(false)
	await _shot("hud_1080_expanded", hud)
	hud.fleet_bar.close_details()
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _shot("hud_720_slim", hud)
	DisplayServer.window_set_size(_size)
	hud.hide()
	view.zoom.set_scale(.7, true)
	player.heading = 2
	view.player.set_heading(2)
	voyage.wind_direction = 6
	for frame: int in 30:
		await process_frame
	Engine.time_scale = 0.0
	view.ground.surface.swell.time = 4.25
	view.ground.surface.current_phase = 0.0
	var flags := Image.create(960, 640, false, Image.FORMAT_RGB8)
	var currents := Image.create(1920, 1080, false, Image.FORMAT_RGB8)
	var level: int = 0
	for index: int in 4:
		level = index * 2
		voyage.wind_speed = level
		voyage.current_speed = 0
		view.refresh()
		view.wind.advance(.3)
		await _settle()
		var pos := Vector2i(index % 2, index / 2)
		var frame_image: Image = root.get_texture().get_image()
		frame_image.convert(Image.FORMAT_RGB8)
		flags.blit_rect(frame_image, Rect2i(680, 362, 480, 320), pos * Vector2i(480, 320))
		voyage.wind_speed = 4
		voyage.current_speed = level
		view.refresh()
		view.wind.advance(.3)
		view.ground.surface.advance(0.0)
		await _settle()
		frame_image = root.get_texture().get_image()
		frame_image.convert(Image.FORMAT_RGB8)
		currents.blit_rect(frame_image, Rect2i(570, 240, 960, 540), pos * Vector2i(960, 540))
	flags.save_png(_output.path_join("flag_levels_0_2_4_6.png"))
	currents.save_png(_output.path_join("current_levels_0_2_4_6.png"))
	ToolQuit.quit(self, 0)


func _settle() -> void:
	for frame: int in 20:
		await process_frame
	await RenderingServer.frame_post_draw


func _shot(label: String, hud: GameHud) -> void:
	await _settle()
	var shot: Image = root.get_texture().get_image()
	print(
		label,
		" ",
		shot.get_size(),
		" ",
		hud.fleet_bar.get_global_rect(),
		" ",
		hud.fleet_bar.weather_label.text
	)
	shot.save_png(_output.path_join(label + ".png"))


## 传 -- --bench 对照同一场景的开关成本。基线为静态原旗和零流层，保持同一风力与船型。
func _benchmark(
	view: Hd2dSeaView, player: Fleet, world: WorldService, voyage: VoyageControl
) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid: RID = view.player.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var ships: Array[Hd2dSeaShip] = []
	for i: int in 12:
		var ship := Hd2dSeaShip.new()
		view.player.get_parent().add_child(ship)
		ship.show_type(view.resolver, view._ships_desc, view.player.ship_type, Color.RED)
		var offset := Vector3((i % 4 - 2) * 4.2, 0, (floori(i / 4.) - 1) * 3.6)
		ship.position = view.player.position + offset + Vector3(-2.1, 0, 0)
		ships.append(ship)
	for scene: String in ["港外船群", "外海", "暴风"]:
		if scene == "外海":
			player.world_x -= 25
			world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
			for ship: Hd2dSeaShip in ships:
				ship.hide()
		voyage.anomaly = HudStatus.STORM if scene == "暴风" else 0
		for active: bool in [false, true]:
			voyage.current_speed = 6 if active else 0
			view.refresh()
			view.player.set_wind(view.wind if active else null)
			for ship: Hd2dSeaShip in ships:
				ship.set_wind(view.wind if active and ship.visible else null)
			for frame: int in 60:
				await process_frame
			await _sample_cost(scene, active, rid)


func _sample_cost(scene: String, active: bool, rid: RID) -> void:
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var draws: Array[int] = []
	var mem: Array[float] = []
	var frames: Array[float] = []
	var last: int = Time.get_ticks_usec()
	for i: int in 120:
		await process_frame
		var now: int = Time.get_ticks_usec()
		frames.append((now - last) / 1000.)
		last = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		draws.append(
			RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
			)
		)
		mem.append(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6)
	for samples: Array in [frames, cpu, gpu, draws, mem]:
		samples.sort()
	print(
		(
			"P95 %s %s 总帧 %.2f ms 渲染 CPU %.2f ms GPU %.2f ms 绘制 %d 显存 %.1f MB"
			% [scene, active, frames[113], cpu[113], gpu[113], draws[113], mem[113]]
		)
	)
