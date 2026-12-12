# 验收：无（DEC-MOVE-CONTINUOUS 第 2 期帧级证据；非 GUT，带窗口运行，配 --fixed-fps 60）。
# 与 record_city_entry_walk 同样走真实开局进首港（城市流程在跑、真的在等输入），之后不走 --route，改为模拟玩家
# 按住方向键：第 --press 帧按下 --key（U/R/D/L），按住 --hold 帧后松开，再看 --after 帧。逐帧打印主角世界位置、
# 屏幕位置、连续移动的速度与已交给规则的步数；给了 --shots 时逐帧存图。--discrete 1 时关掉连续移动（改前：逐格补间）。
# 用法：godot --path . --fixed-fps 60 -s res://tests/visual/record_city_hold.gd -- --data <内容目录>
#   [--port 0] [--size 1280x720] [--key R] [--press 10] [--hold 40] [--after 30]
#   [--discrete 1] [--near 1] [--shots <目录>]
# 日志行：NK2_HOLD frame=… key=down|up x=… z=… sx=… speed=… cell=… steps=…；
#   NK2_HOLD summary first_move=… stop=… idles=…（主角站着时交的空闲帧数，#783；--press 大于总帧数即全程站着）
extends "res://tests/visual/record_city_entry_walk.gd"

const KEYS: Dictionary = {"U": KEY_UP, "R": KEY_RIGHT, "D": KEY_DOWN, "L": KEY_LEFT}

var _key: String = "R"
var _press: int = 10
var _hold: int = 40
var _after: int = 30
## 已交给规则的步数（_pump 里累计）。
var _steps: Array[int] = [0]
## 已交的空闲帧数（主角站着时路人照原版走动，#783）。
var _idles: Array[int] = [0]
var _pumping: bool = true
## --near 1：开录前把主角挪到第一个路人南北 3 格内的空地上，让画面里有路人（空闲帧录像，#783）。
var _near: bool = false


func _initialize() -> void:
	# 与走跑切换之前的录像同速：按跑走。
	GameInputActions.register()
	Input.action_press(&"app_run")
	var args: PackedStringArray = user_args()
	var index: int = 0
	while index + 1 < args.size():
		var value: String = args[index + 1]
		match args[index].trim_prefix("--"):
			"key":
				_key = value.to_upper()
			"press":
				_press = value.to_int()
			"hold":
				_hold = value.to_int()
			"after":
				_after = value.to_int()
			"near":
				_near = value == "1"
			"discrete":
				Hd2dCityView.continuous_default = value == "0"
		index += 2
	super._initialize()


## 不走路线：按住、松开方向键，逐帧记主角位置（基类 _run 进港后调用）。
func _walk(view: Hd2dCityView, walk: CityWalkState) -> void:
	while view.is_building():
		await process_frame
	# 开局剧情还占着城市流程（不在等城市输入）：夹具自己按城市流程的样子等输入、按规则走一步、发 city.moved。
	_pump.call_deferred(view, walk)
	await process_frame
	if _near:
		_stand_near_actor(view, walk)
		await process_frame
	var camera: Camera3D = view.stage.camera()
	var steps: Array[int] = _steps
	var start: Vector3 = view.hero.position
	var first_move: int = -1
	var stopped: int = -1
	var last: Vector3 = start
	for frame: int in _press + _hold + _after:
		if frame == _press:
			_send(true)
		elif frame == _press + _hold:
			_send(false)
		await process_frame
		var at: Vector3 = view.hero.position
		var screen: Vector2 = camera.unproject_position(at)
		var moved: bool = at.distance_to(last) > 0.0005
		if frame >= _press and first_move < 0 and at.distance_to(start) > 0.0005:
			first_move = frame - _press
		if frame >= _press + _hold and stopped < 0 and not moved:
			stopped = frame - _press - _hold
		last = at
		print(
			(
				"NK2_HOLD frame=%d key=%s x=%.4f z=%.4f sx=%.1f speed=%.3f cell=%s steps=%d"
				% [
					frame,
					"down" if frame >= _press and frame < _press + _hold else "up",
					at.x,
					at.z,
					screen.x,
					view.walker.body.velocity.length() if view.continuous_walk else -1.0,
					walk.position(),
					steps[0]
				]
			)
		)
		if not _shots.is_empty():
			RenderingServer.force_draw(false)
			root.get_texture().get_image().save_png(_shots.path_join("h%04d.png" % frame))
	print(
		(
			(
				"NK2_HOLD summary continuous=%s first_move_frames=%d"
				+ " stop_frames_after_release=%d steps=%d idles=%d"
			)
			% [view.continuous_walk, first_move, stopped, steps[0], _idles[0]]
		)
	)


func _stand_near_actor(view: Hd2dCityView, walk: CityWalkState) -> void:
	# 夹具不跑城市流程，路人由 CityActorFlow 生成那一步要自己补上。
	if walk.actors.is_empty():
		walk.actors = CityActorRules.initial_actors(walk.map)
	for actor: CityActor in walk.actors:
		if actor.slot >= 4:
			continue
		for offset: Vector2i in [Vector2i(0, 3), Vector2i(0, -3), Vector2i(3, 0), Vector2i(-3, 0)]:
			var cell: Vector2i = actor.position + offset
			if CityMapRules.is_blocked(walk.map, cell):
				continue
			walk.relative = cell - walk.camera
			view.refresh()
			print("NK2_HOLD near actor=%d at=%s hero=%s" % [actor.slot, actor.position, cell])
			return


## 城市流程的最小替身：等视图交来的移动，按 CityWalkRules.step 走一步，再像流程那样发 city.moved 给视图。
func _pump(view: Hd2dCityView, walk: CityWalkState) -> void:
	while _pumping:
		var command: CityCommand = await view.request_input()
		if command.action == &"idle":
			# 空闲帧（#783）：照 CityWalkFlow._idle 只更新路人。
			CityActorRules.update(walk, walk.map, view.session.ctx.rng.main)
			_idles[0] += 1
			continue
		if command.cancelled or command.action != &"move":
			continue
		var moved: bool = CityWalkRules.step(walk, command.value)
		_steps[0] += 1
		var event: GameEvent = GameEvent.new()
		event.type = &"city.moved"
		event.data = {"moved": moved}
		view.on_event(event)


func _send(pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEYS.get(_key, KEY_RIGHT)
	event.physical_keycode = event.keycode
	event.pressed = pressed
	Input.parse_input_event(event)
