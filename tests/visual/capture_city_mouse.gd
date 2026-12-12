# 验收：无（主导 2026-10-27：#642 实机鼠标点城市连拍；非 GUT，带窗口运行）。
# 里斯本进城后用 Input.parse_input_event 注入左键：点地面、点最近一道设施门上方的墙、点海面，
# 每走两步拍一张；日志行 NK2_MOUSE。视图的 request_input 由本夹具代替城市流程逐步应答。
# 用法：godot --path . -s res://tests/visual/capture_city_mouse.gd -- --outpath <目录> --data <内容目录>
extends SceneTree

var _output: String = ""
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _size: Vector2i = Vector2i(1280, 720)
var _tier: int = 2


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("city-mouse")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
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
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = _tier
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	var city: CityService = session.ctx.services.city
	var map: CityMapDef = data.city_map(0)
	city._walk = CityWalkRules.enter(map, 0)
	session.ctx.state.world.current_port_id = 0
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	view._loaded_map = -1
	view.refresh()
	while view.is_building():
		await process_frame
	var walk: CityWalkState = city._walk
	var start: Vector2i = walk.position()
	print("NK2_MOUSE start=%s" % start)
	# 1) 点东边 6 格的地面；2) 点交易所（建筑 1）门上方的墙；3) 点海面（去不了）。
	var door: Vector2i = Vector2i(-1, -1)
	for entry: Dictionary in map.doors:
		var building: int = entry["building_id"]
		var x: int = entry["x"]
		var y: int = entry["y"]
		var near: Vector2i = Vector2i(x, y)
		if (
			building != 3
			and x < 95
			and (door.x < 0 or (near - start).length() < (door - start).length())
		):
			door = near
	var shots: int = 0
	var plan: Array = [["ground", start + Vector2i(6, 0)], ["house", door + Vector2i(1, -2)]]
	for item: Array in plan:
		var label: String = item[0]
		var cell: Vector2i = item[1]
		var walked: int = 0
		var clicked: bool = false
		while walked < 40:
			var waiting: Array[CityCommand] = []
			var ask: Callable = func() -> void: waiting.append(await view.request_input())
			ask.call()
			await process_frame
			if not clicked:
				clicked = true
				var point: Vector2 = view.cell_screen_position(cell)
				var release: InputEventMouseButton = InputEventMouseButton.new()
				release.position = point
				release.global_position = point
				release.button_index = MOUSE_BUTTON_LEFT
				release.pressed = true
				Input.parse_input_event(release)
				await process_frame
				var up: InputEventMouseButton = release.duplicate() as InputEventMouseButton
				up.pressed = false
				Input.parse_input_event(up)
				print("NK2_MOUSE click %s cell=%s point=%s" % [label, cell, point])
			for frame: int in 20:
				if not waiting.is_empty():
					break
				await process_frame
			if waiting.is_empty():
				view.controls.waiting = false
				print(
					"NK2_MOUSE %s stopped after %d steps at %s" % [label, walked, walk.position()]
				)
				break
			var command: CityCommand = waiting[0]
			if command.action != &"move":
				print("NK2_MOUSE %s action=%s after %d steps" % [label, command.action, walked])
				break
			var before: Vector2i = walk.position()
			CityWalkRules.step(walk, command.value)
			view.refresh()
			await view.play_step(before, walk.position(), walk.direction)
			walked += 1
			if walked % 2 == 0:
				_save("m_%s_%02d" % [label, shots])
				shots += 1
			var building: int = CityMapRules.door_at(walk.map, walk.position())
			if building >= 0:
				print(
					(
						"NK2_MOUSE %s entered building=%d at %s steps=%d"
						% [label, building, walk.position(), walked]
					)
				)
				_save("m_%s_door" % label)
				break
	# 3) 点海面：去不了，打红叉。
	var waiting2: Array[CityCommand] = []
	var ask2: Callable = func() -> void: waiting2.append(await view.request_input())
	ask2.call()
	await process_frame
	var sea: Vector2 = Vector2(_size.x * 0.2, _size.y * 0.92)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.position = sea
	click.global_position = sea
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	await process_frame
	var lift: InputEventMouseButton = click.duplicate() as InputEventMouseButton
	lift.pressed = false
	Input.parse_input_event(lift)
	await create_timer(0.15).timeout
	_save("m_refused")
	print(
		(
			"NK2_MOUSE refused moved=%s marker=%s"
			% [
				not waiting2.is_empty(),
				not view.stage.world.find_children("ClickRefused", "", true, false).is_empty()
			]
		)
	)
	ToolQuit.quit(self, 0)


func _save(file: String) -> void:
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png(_output.path_join(file + ".png"))
