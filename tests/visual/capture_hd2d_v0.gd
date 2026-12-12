# 验收：无（hd2d.md §11.4 V0/V1 截图夹具；非 GUT，带窗口运行）。用真实内容与真实组合根，经 ViewSet 进入 hd2d
# 港口、海上、海战、单挑，各截一张。用法：
# godot --path . -s res://tests/visual/capture_hd2d_v0.gd -- --outpath <目录> --data <内容目录>
#   [--port 0] [--tier high] [--size 1920x1080] [--doors 0,1]（门前站位截图的建筑号）
#   [--cells 86,69;80,66]（按人物左上格取景）
# 防呆（#532）：海上等画面就绪再拍；某张的帧时间明显快于屏幕刷新间隔（窗口没上屏，读回的是旧帧），
# 或与上一张逐字节相同，就报错，全部拍完后以退出码 1 结束。
extends SceneTree

## 帧时间低于刷新间隔的这个比例时，判为窗口没有上屏（被遮挡、不在前台或锁屏时 macOS 不再呈现）。
const STALE_FRAME_RATIO: float = 0.75
## 海上最多等这么多帧画面就绪。
const SEA_READY_FRAMES: int = 600

var _output: String
var _port: int = 0
var _tier: String = "high"
var _size: Vector2i = Vector2i(1920, 1080)
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _doors: Array[int] = [0, 1]
var _cells: Array[Vector2i] = []
var _last_pixels: PackedByteArray = PackedByteArray()
var _failures: int = 0


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("hd2d-v0-shots")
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
			"--tier":
				_tier = value
			"--doors":
				_doors.clear()
				for part: String in value.split(","):
					_doors.append(part.to_int())
			"--cells":
				for spot: String in value.split(";"):
					_cells.append(
						Vector2i(spot.get_slice(",", 0).to_int(), spot.get_slice(",", 1).to_int())
					)
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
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
	# 组合根启动时会按偏好设定窗口；截图尺寸在其后设定。
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	for frame: int in 4:
		await process_frame
	Hd2dStage.preferred_tier = Hd2dStage.tier_from(_tier, Hd2dStage.TIER_HIGH)
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(_port), _port)
	CityActorFlow.initialize(session.ctx, city._walk)
	session.ctx.state.world.current_port_id = _port
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	# 城市几何在后台线程搭（进港长帧），挂上之后再拍。
	while view.is_building():
		await process_frame
	await _shot("port_%d_%s" % [_port, _tier])
	var dawn: int = session.ctx.state.calendar.tick
	session.ctx.state.calendar.tick = 0
	view.refresh()
	await _shot("port_%d_%s_night" % [_port, _tier])
	session.ctx.state.calendar.tick = dawn
	view.refresh()
	# V1：另在市场、酒馆门前各拍一张（站在门位下一格，与进港站位同法），看挂牌与街道。
	for building: int in _doors:
		for door: Dictionary in city._walk.map.doors:
			if door["building_id"] != building:
				continue
			var x: int = door["x"]
			var y: int = door["y"]
			city._walk.camera = Vector2i(clampi(x - 12, 0, 72), clampi(y - 13, 0, 72))
			city._walk.relative = Vector2i(x, y + 1) - city._walk.camera
		view.refresh()
		await _shot("port_%d_%s_door%d" % [_port, _tier, building])
	# 指定人物左上格取景（核对某片地形用，不要求可站）。
	for cell: Vector2i in _cells:
		city._walk.camera = Vector2i(clampi(cell.x - 12, 0, 72), clampi(cell.y - 13, 0, 72))
		city._walk.relative = cell - city._walk.camera
		view.refresh()
		await _shot("port_%d_%s_cell%d_%d" % [_port, _tier, cell.x, cell.y])
	session.ctx.state.world.current_port_id = -1
	var port: PortDef = data.port(_port)
	var player: Fleet = session.ctx.state.player_fleet()
	if port != null:
		player.world_x = port.world_x
		player.world_y = port.world_y
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(player.world_x - 11, player.world_y - 11)
	main.switch_stage(GameFlow.Phase.SEA)
	# 等海上视图报“画面就绪”（遮罩已揭、旗舰处地形已载好、光照到位）再拍；固定帧数会拍到载入遮罩。
	var sea_view: Hd2dSeaView = main.interaction.sea_view as Hd2dSeaView
	for frame: int in SEA_READY_FRAMES:
		if sea_view.presented:
			break
		await process_frame
	if not sea_view.presented:
		_fail("海上 %d 帧内未就绪，截图会是载入遮罩" % SEA_READY_FRAMES)
	await _shot("sea_%s" % _tier)
	var battle_session: BattleSession = CombatFixture.session([], func(_m: String) -> void: pass)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var combat_owner: GameSession = GameSession.new(
		battle_session.ctx.data,
		ScriptedInteraction.new([], func(_m: String) -> void: pass),
		battle_session.ctx.events
	)
	combat_owner.ctx = battle_session.ctx
	main.combat_host.configure(combat_owner, main.interaction, main.ui, null)
	main.combat_host.on_event(_event(&"combat.started", {}))
	# V1：右栏战斗记录与命令框——播一条记录，再请求一次移动命令，截图后撤销。
	var battle_view: Hd2dBattleView = main.combat_host.battle as Hd2dBattleView
	main.combat_host.on_event(_event(&"combat.log", {"type": 2, "text": CombatText.message(563)}))
	await battle_view.drain_events()
	var combat: CombatService = battle_session.services.combat
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.move"
	spec.unit_uid = combat.list_visible_units()[0].id()
	var ask: Callable = func() -> void: await main.interaction.battle_input(spec)
	ask.call()
	await _shot("battle_%s" % _tier)
	battle_view.submit_command(&"undo", 0)
	main.combat_host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	var duel_view: Hd2dDuelView = main.combat_host.duel as Hd2dDuelView
	main.combat_host.on_event(
		_event(
			&"combat.duel_round",
			{"exchange": 0, "balance": 112, "actor": 0, "actions": [1, 2], "damage": 6}
		)
	)
	await duel_view.drain_events()
	await _shot("duel_%s" % _tier)
	main.combat_host.clear()
	ToolQuit.quit(self, 1 if _failures > 0 else 0)


func _shot(label: String) -> void:
	for frame: int in 12:
		await process_frame
	var started: int = Time.get_ticks_usec()
	for frame: int in 30:
		await process_frame
	var frame_ms: float = (Time.get_ticks_usec() - started) / 30000.0
	var image: Image = root.get_texture().get_image()
	var refresh: float = DisplayServer.screen_get_refresh_rate()
	var interval_ms: float = 1000.0 / (refresh if refresh > 0.0 else 60.0)
	if frame_ms < interval_ms * STALE_FRAME_RATIO:
		_fail("%s 帧时间 %.2f ms 低于刷新间隔 %.2f ms：窗口可能没上屏（被遮挡或不在前台）" % [label, frame_ms, interval_ms])
	var pixels: PackedByteArray = image.get_data()
	if pixels == _last_pixels:
		_fail("%s 与上一张逐字节相同：画面没有重绘" % label)
	_last_pixels = pixels
	var path: String = _output.path_join(label + ".png")
	image.save_png(path)
	var memory: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	print(
		(
			"NK2_HD2D_SHOT %s frame_ms=%.2f video_mem_mib=%.1f path=%s"
			% [label, frame_ms, memory / 1048576.0, path]
		)
	)


func _fail(message: String) -> void:
	_failures += 1
	push_error("NK2_HD2D_SHOT_GUARD " + message)


func _event(kind: StringName, data: Dictionary) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message
