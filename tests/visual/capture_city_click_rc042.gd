# 验收：无（主导 2026-10-27：RC-042 带窗口复验；非 GUT，带窗口运行）。
# 伊斯坦布尔（港 2）按原版进城后放入原版初始人物，另在路线上放挡路人物；
# 连点旅馆门 3 次（每次间隔两步），走到进门；回到进城点再点造船厂门、点造船厂挂牌。
# 点了没走就原地踏一步（人物随主角走动更新）再点，最多 4 次；门口有人时应停在跟前。
# 每三步连拍一张，日志行 NK2_RC042。
# 用法：godot --path . -s res://tests/visual/capture_city_click_rc042.gd --
#   --outpath <目录> --data <内容目录>
extends SceneTree

const PORT: int = 2
const INN: int = 4
const SHIPYARD: int = 2

var _output: String = ""
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _size: Vector2i = Vector2i(1280, 720)
var _view: Hd2dCityView
var _walk: CityWalkState
var _rng: GameRng = GameRng.create_main(20261027)


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("city-rc042")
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
	for frame: int in 4:
		await process_frame
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	var city: CityService = session.ctx.services.city
	var map: CityMapDef = data.city_map(PORT)
	session.ctx.state.world.current_port_id = PORT
	var inn: Vector2i = CityActorRules.door(map, INN)
	var yard: Vector2i = CityActorRules.door(map, SHIPYARD)
	_enter(city, map, inn + Vector2i(5, 2), inn + Vector2i(2, 1))
	main.switch_stage(GameFlow.Phase.PORT)
	_view = main.interaction.city_view as Hd2dCityView
	_view._loaded_map = -1
	_view.refresh()
	while _view.is_building():
		await process_frame
	await _settle()
	print("NK2_RC042 start=%s inn=%s yard=%s" % [_walk.position(), inn, yard])
	_save("r_inn_00_start")
	# 旅馆：连点门上方的墙 3 次，每次之间走两步。
	await _route("inn", inn + Vector2i(0, -2), 3, 2)
	_enter(city, map, yard + Vector2i(-4, 5), yard + Vector2i(-2, 3))
	_view.refresh()
	await _settle()
	_save("r_yard_00_start")
	await _route("yard", yard + Vector2i(0, -2), 1, 0)
	_enter(city, map, yard + Vector2i(-4, 5), yard + Vector2i(-2, 3))
	_view.refresh()
	await _settle()
	await _route("sign", yard + Vector2i(1, -1), 1, 0)
	# 门口正前方站着人（占格盖住门格）：去不了，应打红叉不动。
	_enter(city, map, inn + Vector2i(0, 3), inn + Vector2i(0, 1))
	_view.refresh()
	await _settle()
	await _route("doorblocked", inn + Vector2i(0, -2), 1, 0)
	ToolQuit.quit(self, 0)


## 进城后从 entry 出发：原版初始人物之外，在 block 处放一个挡路人物。
func _enter(city: CityService, map: CityMapDef, entry: Vector2i, block: Vector2i) -> void:
	_walk = CityWalkRules.enter(map, PORT)
	_walk.daylight = true
	_walk.actors = CityActorRules.initial_actors(map)
	_walk.camera = Vector2i(clampi(entry.x - 12, 0, 72), clampi(entry.y - 13, 0, 72))
	_walk.relative = entry - _walk.camera
	var blocker: CityActor = CityActor.new()
	blocker.slot = 15
	blocker.type = 1
	blocker.position = block
	_walk.actors.append(blocker)
	city._walk = _walk
	if _view != null:
		# 真实流程进门时发 city.door，视图据此清掉点选终点；夹具直接换场，要手动清。
		_view.stop_path()
		_view.walk = _walk
	print(
		(
			"NK2_RC042 enter at %s blocker=%s actors=%d"
			% [entry, blocker.position, _walk.actors.size()]
		)
	)


func _settle() -> void:
	for frame: int in 10:
		await process_frame


## 点 cell：先连点 repeats 次（每次之间走 gap 步）；点了没走（被拒）就原地等人物走开再点，最多 4 次。
## 每走一步按城市流程 _step 更新原版人物。
func _route(label: String, cell: Vector2i, repeats: int, gap: int) -> void:
	var walked: int = 0
	var clicks: int = 0
	var since: int = 0
	var refused: int = 0
	var pending: bool = true
	while walked < 90:
		var waiting: Array[CityCommand] = []
		var ask: Callable = func() -> void: waiting.append(await _view.request_input())
		ask.call()
		await process_frame
		if pending or (clicks < repeats and since >= gap):
			pending = false
			var point: Vector2 = _view.cell_screen_position(cell)
			var aim: Vector2i = Hd2dCityClick.goal(_view, point)
			print("NK2_RC042 %s pick=%s goal=%s" % [label, _view.pick_cell(point), aim])
			await _click(point)
			clicks += 1
			since = 0
			print("NK2_RC042 %s click#%d cell=%s point=%s" % [label, clicks, cell, point])
			_save("r_%s_click%d" % [label, clicks])
		for frame: int in 30:
			if not waiting.is_empty():
				break
			await process_frame
		if waiting.is_empty():
			_view.controls.waiting = false
			refused += 1
			print("NK2_RC042 %s refused#%d at %s" % [label, refused, _walk.position()])
			_save("r_%s_refused%d" % [label, refused])
			if refused >= 4:
				return
			# 原版人物只在主角走动时更新：原地朝下踏一步再点。
			var turn: int = [2, 3, 0, 1][refused % 4]
			await _manual_step(turn)
			pending = true
			continue
		var command: CityCommand = waiting[0]
		if command.action != &"move":
			print("NK2_RC042 %s action=%s after %d steps" % [label, command.action, walked])
			_save("r_%s_action" % label)
			return
		var before: Vector2i = _walk.position()
		await _manual_step(command.value)
		walked += 1
		since += 1
		if before == _walk.position():
			print("NK2_RC042 %s bumped at %s dir=%d" % [label, before, command.value])
		if walked % 3 == 0:
			_save("r_%s_%02d" % [label, walked])
		var building: int = CityMapRules.door_at(_walk.map, _walk.position())
		if building >= 0:
			print(
				(
					"NK2_RC042 %s entered building=%d at %s steps=%d clicks=%d"
					% [label, building, _walk.position(), walked, clicks]
				)
			)
			_save("r_%s_door" % label)
			return
	print("NK2_RC042 %s gave up after %d steps at %s" % [label, walked, _walk.position()])


func _manual_step(direction: int) -> void:
	var before: Vector2i = _walk.position()
	CityWalkRules.step(_walk, direction)
	_walk.prompt_selector = 0
	CityActorRules.update(_walk, _walk.map, _rng)
	_view.refresh()
	await _view.play_step(before, _walk.position(), _walk.direction)


func _click(point: Vector2) -> void:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.position = point
	press.global_position = point
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	var lift: InputEventMouseButton = press.duplicate() as InputEventMouseButton
	lift.pressed = false
	Input.parse_input_event(lift)


func _save(file: String) -> void:
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png(_output.path_join(file + ".png"))
