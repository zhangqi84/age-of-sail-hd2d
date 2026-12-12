# 验收：无（RC-181 航海图取景、缩放与港名；非 GUT，带窗口运行）。
# 按新游戏流程选主角（默认 2 号奥托），把地中海一带（测绘列 0..16、行 11..17）标为已测绘、其中的港口标为已知，
# 旗舰放在 --at 世界格，在海上打开“情报 → 航海图”（真实 SeaChartFlow 与 HD 界面），截默认取景，
# 再按 PgDn 放大 --zoom-steps 次截一张。
# 用法：godot --path . -s res://tests/visual/capture_sea_chart.gd --
#   --data <内容目录> --outpath <目录> [--hero 2] [--at 330,368] [--size 1282x686]
#   [--zoom-steps 3] [--label x]
extends SceneTree

var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _output: String = "user://capture_chart"
var _hero: int = 2
var _at: Vector2i = Vector2i(330, 368)
var _size: Vector2i = Vector2i(1282, 686)
var _zoom_steps: int = 3
var _label: String = "chart"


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
			"--hero":
				_hero = value.to_int()
			"--at":
				_at = Vector2i(value.get_slice(",", 0).to_int(), value.get_slice(",", 1).to_int())
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--zoom-steps":
				_zoom_steps = value.to_int()
			"--label":
				_label = value
		index += 2
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output)
	var main: GameMain = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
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
	session.adopt(GameState.new_game(data, _hero))
	var hero_id: int = data.selectable_heroes()[_hero]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, EventBus.new())
	main.session = session
	main.presentation.attach_session(session)
	var state: GameState = session.ctx.state
	_explore(state, data)
	state.world.current_port_id = -1
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = _at.x
	fleet.world_y = _at.y
	var world: WorldService = session.ctx.services.world
	world.initialize_sea_view()
	main.switch_stage(GameFlow.Phase.SEA)
	for frame: int in 30:
		await process_frame
	SeaChartFlow.run(session.ctx, InformationText.menu(InfoMenuFlow.OFFSETS[7]))
	for frame: int in 20:
		await process_frame
	var view: SeaChartView = main.ui.sea_chart
	print("NK2_CHART open zoom=%.2f center=%s" % [view.camera.zoom, view.camera.center])
	await _shot("%s_fit" % _label)
	for step: int in _zoom_steps:
		var event: InputEventAction = InputEventAction.new()
		event.action = &"app_page_down"
		event.pressed = true
		main.ui._unhandled_input(event)
	await _shot("%s_zoom" % _label)
	print("NK2_CHART zoomed zoom=%.2f" % view.camera.zoom)
	ToolQuit.quit(self, 0)


## 地中海一带标为已测绘，其中的港口标为已知（模拟奥托跑过亚得里亚海与希腊一带）。
func _explore(state: GameState, data: GameData) -> void:
	var area: Rect2i = Rect2i(0, 11, 17, 7)
	for row: int in range(area.position.y, area.end.y):
		for column: int in range(area.position.x, area.end.x):
			state.world.charted_cells[row * SeaChartRules.STRIDE + column] = true
	var known: int = 0
	for location: PortLocation in state.port_locations:
		var definition: PortDef = data.port(location.id)
		if definition == null:
			continue
		var cell: Vector2i = SeaChartRules.start_cell(
			Vector2i(definition.world_x, definition.world_y)
		)
		if area.has_point(cell):
			location.known = true
			known += 1
	print("NK2_CHART known_ports=%d" % known)


func _shot(label: String) -> void:
	for frame: int in 10:
		await process_frame
	var path: String = _output.path_join(label + ".png")
	root.get_texture().get_image().save_png(path)
	print("NK2_CHART shot %s" % path)
