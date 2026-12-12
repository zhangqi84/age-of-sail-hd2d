# 验收：无（行走专项 B0/B1，用户 2026-11-10：“人物精灵走动的效果太差”；非 GUT，带窗口运行，配 --fixed-fps 60）。
# 与 record_city_hold 同样走真实开局进首港，之后按 --keys 脚本模拟玩家按键：每段“键:帧数”，键为 U/R/D/L 的组合
# （RD 即同时按右与下），“-” 为松手，“C dx,dy” 为鼠标点选主角当前格偏移 (dx, dy) 的格（如 C7,-6:150）。
# 逐帧打印主角位置、屏幕位置、速度、朝向与显示帧号；给了 --shots 时逐帧存图，
# 用 ffmpeg 按 60 帧/秒合成即为正常速度的录像（--fixed-fps 60 下每帧游戏时间正好 1/60 秒）。
# 用法：godot --path . --fixed-fps 60 -s res://tests/visual/record_city_walk_feel.gd -- --data <内容目录>
#   [--port 0] [--size 1280x720] [--keys "R:90;-:30;D:90"] [--near 1] [--shots <目录>]
#   [--at x,y]（开录前把主角摆到这一格） [--feel before|jia|yi|bing]（行走专项 B1 的方案：改前；甲 换帧上限；
#   乙 步幅放大；丙 甲加起伏、帧等分，即现在的缺省。甲乙丙都带朝向滞回与路人缓动；不给 --feel 时用缺省）
# 日志行：NK2_FEEL frame=… keys=… x=… z=… sx=… sy=… speed=… dir=… state=… anim=…
extends "res://tests/visual/record_city_hold.gd"

var _keys: String = "R:90;-:30;D:90;-:30;RD:120;-:6;R:40;U:40;L:40;D:30;-:40"
var _held: Dictionary = {}
var _at: String = ""


func _initialize() -> void:
	# 与走跑切换之前的录像同速：按跑走。
	GameInputActions.register()
	Input.action_press(&"app_run")
	var args: PackedStringArray = user_args()
	var index: int = 0
	while index + 1 < args.size():
		if args[index].trim_prefix("--") == "keys":
			_keys = args[index + 1].to_upper()
		elif args[index].trim_prefix("--") == "at":
			_at = args[index + 1]
		elif args[index].trim_prefix("--") == "feel":
			_feel(args[index + 1])
		index += 2
	super._initialize()


## 设定行走专项 B1 的方案参数（静态开关，城市视图搭建前设）。
static func _feel(name: String) -> void:
	var after: bool = name != "before"
	Hd2dCityWalker.facing_hysteresis = 1.5 if after else 0.0
	Hd2dCityStroll.smooth = after
	Hd2dCharacter.walk_cycle_cap_hz = 1.6 if name in ["jia", "bing"] else 0.0
	Hd2dCharacter.walk_stride_scale = 2.0 if name == "yi" else 1.0
	Hd2dCharacter.walk_bob_px = 1 if name == "bing" else 0
	Hd2dCharacter.walk_even_frames = name == "bing"
	print("NK2_FEEL feel=%s" % name)


## 按 --keys 逐段按键，逐帧记主角（基类 _run 进港后调用）。
func _walk(view: Hd2dCityView, walk: CityWalkState) -> void:
	while view.is_building():
		await process_frame
	_pump.call_deferred(view, walk)
	await process_frame
	if _near:
		_stand_near_actor(view, walk)
		await process_frame
	if not _at.is_empty():
		var cell: Vector2i = Vector2i(
			_at.get_slice(",", 0).to_int(), _at.get_slice(",", 1).to_int()
		)
		walk.relative = cell - walk.camera
		view.refresh()
		for tick: int in 30:
			await process_frame
	var camera: Camera3D = view.stage.camera()
	var frame: int = 0
	for segment: String in _keys.split(";", false):
		var letters: String = segment.get_slice(":", 0)
		var count: int = segment.get_slice(":", 1).to_int()
		if letters.begins_with("C"):
			var offset: Vector2i = Vector2i(
				letters.substr(1).get_slice(",", 0).to_int(),
				letters.substr(1).get_slice(",", 1).to_int()
			)
			_hold_keys("-")
			_click(view, walk.position() + offset)
		else:
			_hold_keys(letters)
		for tick: int in count:
			await process_frame
			var at: Vector3 = view.hero.position
			var screen: Vector2 = camera.unproject_position(at)
			var animator: Hd2dSpriteAnimator = view.hero.animator
			print(
				(
					"NK2_FEEL frame=%d keys=%s x=%.4f z=%.4f sx=%.1f sy=%.1f speed=%.3f dir=%s state=%s anim=%d"
					% [
						frame,
						letters,
						at.x,
						at.z,
						screen.x,
						screen.y,
						view.walker.body.velocity.length(),
						animator.direction,
						animator.state,
						animator.frame
					]
				)
			)
			if not _shots.is_empty():
				RenderingServer.force_draw(false)
				root.get_texture().get_image().save_png(_shots.path_join("f%04d.png" % frame))
			frame += 1
	_hold_keys("-")
	print("NK2_FEEL summary frames=%d steps=%d idles=%d" % [frame, _steps[0], _idles[0]])


## 鼠标左键点选格 cell（按下、松开，走真实的输入路径）。
func _click(view: Hd2dCityView, cell: Vector2i) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = view.cell_screen_position(cell)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)


## 只按住 letters 里的键（U/R/D/L），其余松开。
func _hold_keys(letters: String) -> void:
	for letter: String in KEYS.keys():
		var want: bool = letters.contains(letter)
		if want == _held.get(letter, false):
			continue
		_held[letter] = want
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEYS[letter]
		event.physical_keycode = event.keycode
		event.pressed = want
		Input.parse_input_event(event)
