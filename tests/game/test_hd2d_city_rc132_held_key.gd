# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-132（RCW-0065）：伦敦旅馆、造船厂、交易所点“返”后时间推进 40–80 分钟仍在设施里；造船厂打烊后站在门里反复
# “关门了”，方向键挪不开。连续移动时 TravelInput 只靠松键事件清掉按住的方向，按着上键进门、在设施菜单里松手，
# 松键被 GameUi 当菜单键截走（_mapped_menu_key），回城后上键一直“按着”，主角当帧又走进门（门里推墙也照样判门）。
# 进门（city.door）时清掉按住的方向；仍按着的键要松开再按才算，自动重复的按键不重新算按住。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const FRAME: float = 1.0 / 60.0

var host: GameUi


## 等城市输入并按固定步长逐帧推进，只数交给规则的走步（move）。空闲帧等别的答复（idle 等）记进 others，
## 收到后接着等输入，不算走步：#830 关掉空闲帧与真实帧后，半核慢机的全量复验（pr822）仍偶发多收一条
## 值为 0 的答复，结果不能取决于机器快慢（主导 2026-10-31）。
class Steps:
	var view: Hd2dCityView
	var moves: Array[int] = []
	var others: Array[String] = []
	var _answers: Array[CityCommand] = []
	var _asking: bool = false

	func _init(source: Hd2dCityView) -> void:
		view = source

	## 开始等一次输入（已在等时不重复）。
	func ask() -> void:
		if _asking:
			return
		_asking = true
		var answer: CityCommand = await view.request_input()
		_asking = false
		_answers.append(answer)

	## 推进 count 帧；until_move 时收到第一条走步就停。走步后 again_after_move 为真才接着等输入。
	func frames(count: int, until_move: bool = false, again_after_move: bool = true) -> void:
		for frame: int in count:
			view._walk_frame(FRAME)
			while not _answers.is_empty():
				var answer: CityCommand = _answers.pop_front()
				if answer.cancelled:
					others.append("cancelled")
					continue
				if answer.action == &"move":
					moves.append(answer.value)
					if again_after_move:
						ask()
				else:
					others.append(String(answer.action))
					ask()
			if until_move and not moves.is_empty():
				return


func before_each() -> void:
	Hd2dCityView.continuous_default = true
	GameInputBindings.reset()
	Input.flush_buffered_events()


func after_each() -> void:
	Hd2dCityView.continuous_default = false
	if is_instance_valid(host):
		host.release_for_quit()
		host.free()
	GameInputBindings.reset()
	await wait_process_frames(2)


## 空地图，主角正上方一格是门（建筑 4 旅馆）。isolated 为真时（前两个用例）视图只走用例手动推进的帧、
## 输入只收用例直接喂的按键，并关掉空闲帧（#783）：站着等输入时真实帧每 IDLE_FRAME_MODERN_MSEC 毫秒交一次
## idle（值 0），全量里机器忙、一帧卡过这个时长，probe 就收到 idle 而不是走步（主导 2026-10-31：
## --seq 全量里第 109、119 行失败、单跑通过）。视口里残留的真实输入事件也一并挡掉。
func _fixture(isolated: bool = true) -> Array:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	var door: Vector2i = walk.position() + Vector2i.UP
	walk.map.doors.append({"x": door.x, "y": door.y, "building_id": 4})
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1.0)
	view.enter(0, walk)
	assert_true(view.continuous_walk)
	if isolated:
		view.idle_frames = false
		view.set_process(false)
		view.controls.set_process_input(false)
		view.controls.set_process_unhandled_input(false)
		view.controls.release_held()
	return [session, walk, view]


func _key(view: Hd2dCityView, keycode: Key, pressed: bool, echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	event.echo = echo
	view.controls._unhandled_input(event)


func _wait_input(view: Hd2dCityView, probe: Array[CityCommand]) -> void:
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame


func _door_event(building: int) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = &"city.door"
	event.data = {"building_id": building}
	return event


## 走进门：按住上键直到交出一步，规则把主角挪进门格、判门，再按设施开门把落点下移一格（CityService.begin_visit）。
func _walk_in(view: Hd2dCityView, walk: CityWalkState) -> void:
	var steps: Steps = Steps.new(view)
	steps.ask()
	_key(view, KEY_UP, true)
	steps.frames(60, true, false)
	assert_eq(steps.moves, [CityWalkRules.DIRECTIONS.find(Vector2i.UP)] as Array[int], "走到门格界交一步")
	walk.relative += Vector2i.UP
	view.on_event(_door_event(4))
	walk.relative += Vector2i.DOWN


func test_key_held_into_door_does_not_walk_back_in() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var outside: Vector2i = walk.position()
	_walk_in(view, walk)
	# 松键在设施菜单里被截走：这里不发松键事件。
	assert_eq(view.controls.move_vector(), Vector2.ZERO, "进门时清掉按住的方向")
	var steps: Steps = Steps.new(view)
	steps.ask()
	assert_eq(view.walker.body.cell(), outside, "回城落在门下一格")
	_key(view, KEY_UP, true, true)
	steps.frames(40)
	assert_eq(steps.moves, [] as Array[int], "仍按着的上键（自动重复）不再走回门里（其他答复：%s）" % [steps.others])
	assert_eq(view.walker.body.cell(), outside, "主角停在门口")
	_key(view, KEY_UP, false)
	_key(view, KEY_DOWN, true)
	steps.frames(60, true)
	var down: Array[int] = [CityWalkRules.DIRECTIONS.find(Vector2i.DOWN)]
	assert_eq(steps.moves, down, "重新按方向键照常走")
	view.leave()


func test_pressing_again_after_release_walks_in_again() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	_walk_in(view, walk)
	var steps: Steps = Steps.new(view)
	steps.ask()
	_key(view, KEY_UP, false)
	_key(view, KEY_UP, true)
	steps.frames(60, true)
	assert_eq(steps.moves.size(), 1, "松开再按上键，玩家主动再进门")
	view.leave()


## 原因：设施菜单打开时 GameUi 把方向键的松开也当菜单键截走，TravelInput 收不到。
func test_open_menu_swallows_direction_release() -> void:
	var parts: Array = _fixture(false)
	var view: Hd2dCityView = parts[2]
	host = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child(host)
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	_push_key(KEY_UP, true)
	assert_ne(view.controls.move_vector(), Vector2.ZERO, "没有菜单时按键照常记下")
	var spec: MenuSpec = MenuSpec.make(&"facility.inn")
	for index: int in 3:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	host.choose(spec)
	await wait_process_frames(4)
	_push_key(KEY_UP, false)
	assert_ne(view.controls.move_vector(), Vector2.ZERO, "菜单开着时松键到不了 TravelInput")
	host.cancel()
	view.leave()


func _push_key(keycode: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	get_viewport().push_input(event, true)
