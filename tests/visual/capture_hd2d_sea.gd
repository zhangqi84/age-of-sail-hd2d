# hd2d.md §11.4 V3 验收 4：海上视图白天、夜晚、暴风、雾四张截图，附帧时间与显存（带窗口运行）。
# 用法：godot --path . -s res://tests/visual/capture_hd2d_sea.gd -- --outpath <目录> --data <内容目录>
#   [--port 0] [--tier high] [--size 1920x1080] [--chunks <海上区块目录>] [--only day|night|storm|fog]
# --only 只拍一种天气（调参时用，省时间）。--heading 0–7 设旗舰航向（与 demo 对照时用 6，即 demo 默认的 270°）。
# --peek：窗口留一角在主屏右下（不抢屏、不被挂起）；--freeze <秒>：画面就绪后把海面时刻定在这一秒、时间倍率归零
# （改海面着色器时前后逐像素对比用，RC-372；先拍两次同版本看底噪）。
# 给了 --chunks 用正式区块地形，否则按美术目录找，找不到退回占位。
# 旗舰放在 --port 港口的海上格；天气只改 voyage.anomaly，夜晚只改 calendar.tick（只读展示，不跑流程）。
extends SceneTree

var _output: String = "user://capture"
var _data: String = ""
var _port: int = 0
var _tier: String = "high"
var _size: Vector2i = Vector2i(1920, 1080)
var _chunks: String = ""
var _only: String = ""
var _heading: int = -1
var _peek: bool = false
var _freeze: float = -1.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_peek = args.has("--peek")
	for index: int in args.size() - 1:
		match args[index]:
			"--outpath":
				_output = args[index + 1]
			"--data":
				_data = args[index + 1]
			"--port":
				_port = args[index + 1].to_int()
			"--tier":
				_tier = args[index + 1]
			"--chunks":
				_chunks = args[index + 1]
			"--only":
				_only = args[index + 1]
			"--freeze":
				_freeze = args[index + 1].to_float()
			"--heading":
				_heading = args[index + 1].to_int()
			"--size":
				var parts: PackedStringArray = args[index + 1].split("x")
				_size = Vector2i(parts[0].to_int(), parts[1].to_int())
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output)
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
	if _peek:
		var screen: int = DisplayServer.get_primary_screen()
		var corner: Vector2i = (
			DisplayServer.screen_get_position(screen) + DisplayServer.screen_get_size(screen)
		)
		DisplayServer.window_set_position(corner - Vector2i(40, 40))
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(_tier, Hd2dStage.TIER_HIGH)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	var state: GameState = session.ctx.state
	state.world.current_port_id = -1
	var port: PortDef = data.port(_port)
	var player: Fleet = state.player_fleet()
	if port != null:
		player.world_x = port.world_x
		player.world_y = port.world_y
	if _heading >= 0:
		player.heading = posmod(_heading, 8)
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
	state.calendar.tick = 30
	state.voyage.anomaly = 0
	Hd2dSeaView.chunk_root = _chunks
	main.switch_stage(GameFlow.Phase.SEA)
	var view: Hd2dSeaView = main.interaction.sea_view as Hd2dSeaView
	# 等海上视图报“画面就绪”（遮罩已揭、旗舰处地形已载好、光照到位）再拍；固定帧数会拍到载入遮罩。
	for frame: int in 600:
		if view.presented:
			break
		await process_frame
	print("NK2_HD2D_SEA streaming=%s ready=%s" % [view.ground.is_streaming(), view.presented])
	# 侧栏四个按钮的文字来自数据目录的 text/ui；旧数据缺新键（如 #326 的 menu.sea.menu27/28）时按钮空白，
	# 截出来像界面出了错。这里直接报错，提示换用最新生成的数据目录。
	for button: Button in main.presentation.overlay.sidebar_buttons:
		if button.text.strip_edges().is_empty():
			push_error("NK2_HD2D_SEA 侧栏按钮文字为空：--data 数据目录太旧（缺 text/ui 新键），请换用最新生成的数据")
			ToolQuit.quit(self, 1)
			return
	if _freeze >= 0.0:
		for frame: int in 120:
			await process_frame
		Engine.time_scale = 0.0
		view.ground.surface.swell.time = _freeze
	if _wants("day"):
		await _shot("sea_day_%s" % _tier)
	state.calendar.tick = 0
	view.refresh()
	if _wants("night"):
		await _shot("sea_night_%s" % _tier)
	state.calendar.tick = 30
	state.voyage.anomaly = 1
	view.refresh()
	if _wants("storm"):
		await _shot("sea_storm_%s" % _tier)
	state.voyage.anomaly = 3
	view.refresh()
	if _wants("fog"):
		await _shot("sea_fog_%s" % _tier)
	print("NK2_HD2D_SEA chunks=%d" % view.ground.loaded_chunks())
	ToolQuit.quit(self, 0)


func _wants(key: String) -> bool:
	return _only.is_empty() or _only == key


func _shot(label: String) -> void:
	for frame: int in 12:
		await process_frame
	var started: int = Time.get_ticks_usec()
	for frame: int in 30:
		await process_frame
	var frame_ms: float = (Time.get_ticks_usec() - started) / 30000.0
	var image: Image = root.get_texture().get_image()
	var path: String = _output.path_join(label + ".png")
	image.save_png(path)
	var memory: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var textures: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED
	)
	var buffers: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_BUFFER_MEM_USED
	)
	print(
		(
			"NK2_HD2D_SHOT %s frame_ms=%.2f video_mem_mib=%.1f texture_mib=%.1f buffer_mib=%.1f path=%s"
			% [label, frame_ms, memory / 1048576.0, textures / 1048576.0, buffers / 1048576.0, path]
		)
	)
