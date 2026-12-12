# 验收：无（海上奇异事件插图、发现物与宝箱覆盖层；非 GUT，带窗口运行）。
# 进海上后依次发出 world.sea_event（--kind 号奇异事件，同 SeaEventFlow 的载荷）并弹出它的第一句文字、
# world.discovery_chest（--discovery 号发现物）、world.discovery_card 并打开发现物卡，各截一张。
# 用法：godot --path . -s res://tests/visual/capture_sea_event_pictures.gd --
#   --data <内容目录> --outpath <目录> [--kind 1] [--discovery 5] [--size 1920x1080]
extends SceneTree

var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _output: String = "user://capture_sea_event"
var _kind: int = 1
var _discovery: int = 5
var _size: Vector2i = Vector2i(1920, 1080)
var _main: GameMain


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--data":
				_data = value
			"--outpath":
				_output = value
			"--kind":
				_kind = value.to_int()
			"--discovery":
				_discovery = value.to_int()
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
		index += 2
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output)
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main = main
	main.views = ViewSet.new()
	main.content_directory = _data
	var data: GameData = GameData.load_from(_data)
	main.injected_data = data
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(_message: String) -> void: pass
	)
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	var events: EventBus = EventBus.new()
	events.emitted.connect(main._event)
	var session: GameSession = GameSession.new(data, main.interaction, events)
	session.adopt(GameState.new_game(data, 0))
	var hero_id: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, EventBus.new())
	main.session = session
	main.presentation.attach_session(session)
	var state: GameState = session.ctx.state
	state.world.current_port_id = -1
	var port: PortDef = data.port(0)
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = port.world_x - 4
	fleet.world_y = port.world_y
	var world: WorldService = session.ctx.services.world
	world.initialize_sea_view()
	main.switch_stage(GameFlow.Phase.SEA)
	var view: Hd2dSeaView = main.interaction.sea_view as Hd2dSeaView
	for frame: int in 600:
		if view.presented:
			break
		await process_frame
	var ctx: FlowContext = session.ctx
	ctx.events.emit(
		&"world.sea_event",
		{"kind": _kind, "sound": 0x30, "count": 2, "picture_id": SeaEventFlow.picture_id(_kind)}
	)
	ctx.ui.show_text(TextRef.ui("world.sea_event", [510 + 2 * _kind]))
	await _shot("sea_event")
	main.text_box.advance()
	main.text_box.advance()
	var definition: DiscoveryDef = data.discovery(_discovery)
	ctx.events.emit(
		&"world.discovery_chest", {"id": _discovery, "picture_id": definition.picture_id}
	)
	ctx.ui.show_text(TextRef.ui("world.message", [431, WorldText.category(definition.category)]))
	await _shot("discovery_chest")
	main.text_box.advance()
	main.text_box.advance()
	ctx.events.emit(
		&"world.discovery_card", {"id": _discovery, "picture_id": definition.picture_id}
	)
	ctx.ui.choose(WorldText.discovery_card(ctx, _discovery, &"world.discovery_card"))
	await _shot("discovery_card")
	ToolQuit.quit(self, 0)


func _shot(label: String) -> void:
	for frame: int in 20:
		await process_frame
	var path: String = _output.path_join(label + ".png")
	root.get_texture().get_image().save_png(path)
	var overlay: SeaOverlay = _main.presentation.overlay
	print(
		(
			"NK2_SEA_EVENT_SHOT %s panel=%s rect=%s picture=%s"
			% [
				path,
				overlay._panel.visible,
				Rect2(overlay._panel.position, overlay._panel.size),
				overlay.picture.texture != null
			]
		)
	)
