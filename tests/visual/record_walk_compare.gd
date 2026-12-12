# 验收：无（人物行走样片并排对比录像夹具；非 GUT，带窗口运行，不进产品代码）。
# 用户 2026-11-22 晚批准重启人物行走：美术出三路样片（A 3D 离线渲染、B PixelLab、C 人偶驱动视频模型），
# 与现行帧在里斯本街上同屏并排比较“脚是否钉地、帧间是否闪、与立绘像不像”。
# 每一趟（若昂一趟、路人一趟）同屏放五条道：第 0 道是现行帧，走游戏的真实取帧路径（Hd2dCharacter 的 steer_key、
# steer、advance、settle，开关同游戏缺省）；第 1 道同为现行帧但打开行走重启的引擎开关（按位移换帧、
# 8 方向）；其余各道从帧集目录读入（--sets，目录结构见下文），支持 8 方向、每方向任意帧数，按帧集说明
# 按位移或按固定帧率换帧。各道同一路线：直线、斜线、转向、起停各一段，先走后跑。
# 路人一趟只走不跑。每帧存整屏 PNG（main/）与各道脚部放大 4 倍的横条（feet/），再用 ffmpeg 合成视频。
#
# 用法（--fixed-fps 让计时按固定步长推进，存图慢也不丢帧）：
# godot --path . --fixed-fps 30 --position 4056,2094 -s res://tests/visual/record_walk_compare.gd --
#   --outpath <目录> --data <内容目录> [--port 0] [--size 1920x1080]
#   [--sets <A 目录>,<B 目录>,<C 目录>]（必给；自测时三道都传 --export-current 导出的目录）
#   [--npc india:walker_b]（路人趟现行两道的路人，美术定的长袍路人）[--only joao|passer] [--zoom 1.0]
# 导出现行帧为帧集目录（自测、也给美术当样例）：
#   ... -s res://tests/visual/record_walk_compare.gd -- --data <内容目录> --export-current <目录>
#   [--npc ...]
#
# 录游戏里的若昂起停与八方向（单道、开关按角色 gait 段，不用 --sets）：
#   ... -s res://tests/visual/record_walk_compare.gd -- --data <内容目录> --outpath <目录> --gait 1
#
# 帧集目录（一路样片一个目录）：
#   <目录>/set.json            {"label": "A 3D 渲染"}（label 写在画面上与日志里）
#   <目录>/{joao|passer}/meta.json
#     {"pixels_per_meter": 32, "baseline_px": 58,
#      "states": {"walk": {"drive": "distance", "distance_per_cycle_m": 1.5, "rest_frames": [0, 6]},
#                 "run":  {"drive": "fps", "fps": 12}}}
#     drive：distance 按走过的距离换帧（一个循环走 distance_per_cycle_m 米，脚钉地看这个）；fps 按固定帧率。
#     rest_frames：停步时落到其中离当前相位最近的一帧（缺省第 0 帧）。restart_on_turn 为真时换方向从第 0 帧起。
#   <目录>/{joao|passer}/{walk|run|idle}/<方向>/frame_000.png …（画布 66×66、锚点 (32.5, 57)，帧数任意）
#     方向：up、up_right、right、down_right、down、down_left、left、up_left。斜向缺时按现行规则退回 4 方向
#     （|y| 大于 |x| + 0.35 取上下，否则取左右）；idle 缺时停步显示 rest 帧。
extends SceneTree

const DIRS8: Array[String] = [
	"up", "up_right", "right", "down_right", "down", "down_left", "left", "up_left"
]
const DIRS4: Array[String] = ["up", "right", "down", "left"]
const SIDE_BIAS: float = 0.35
## 速度（米/秒）：跑同游戏城市里的连续行走（1 ÷ 0.3 格/秒，一格 1 米）；走取跑的一半。
const RUN_MPS: float = 1.0 / 0.3
const WALK_MPS: float = RUN_MPS * 0.5
## 各道原点相距（米）。
const LANE_GAP: Vector2 = Vector2(4.0, 3.2)
## 每行几道（至多六道：现行、现行＋开关开、A、B、C、D，排成上下两行各三道）。
const LANE_COLUMNS: int = 3
## 一趟的路线（相对道原点，米）：直线、斜线、转向（左转再上）、起停（下 0.8 米停、再下 0.8 米停）。
## 先走一遍再跑一遍，跑的那遍反向回到原点。
const ROUTE: Array[Vector2] = [
	Vector2(2, 0),
	Vector2(1, 1),
	Vector2(-1, 0),
	Vector2(0, -1),
	Vector2(0, 0.8),
	Vector2.INF,
	Vector2(0, 0.8)
]
## --route8：若昂 8 方向并排（主导 11-23：D 若昂 run 8 向到齐后录现行道对 D 道，8 个方向各跑一段加转向）。
## 八边形一圈（右、右下、下、左下、左、左上、上、右上，每段约 2 米），跑一圈顺时针再原路逆着跑回；
## 只录若昂、只跑；道只有现行（开关关）与各帧集道，排成一行相距 ROUTE8_GAP 米。
const ROUTE8: Array[Vector2] = [
	Vector2(2, 0),
	Vector2(1.4, 1.4),
	Vector2(0, 2),
	Vector2(-1.4, 1.4),
	Vector2(-2, 0),
	Vector2(-1.4, -1.4),
	Vector2(0, -2),
	Vector2(1.4, -1.4)
]
const ROUTE8_GAP: float = 6.0
## 八边形相对道原点的范围（米）：x −1.4～3.4，z 0～4.8。
const ROUTE8_LOW: Vector2 = Vector2(-1.4, 0.0)
const ROUTE8_SIZE: Vector2 = Vector2(4.8, 4.8)
## --gait：若昂起停（主导 11-23：含起跑、停步、八方向）。单道，人物开关照游戏按角色 gait 段；八边形每段跑完停
## GAIT_STOP 秒再起跑，随后不停连跑顺、逆各一圈。八边形中心摆在镜头中心，跟拍裁画面的 1 ÷ GAIT_ZOOM。
const GAIT_STOP: float = 0.8
const GAIT_ZOOM: int = 2
## 各道标签所在画布层；录像时层号 0 及以上的其他画布层（顶栏、目标印章、命令钮，层 10 起）都藏掉，
## 移轴等后期在负层号，保留。
const LABEL_LAYER: int = 100
## 统一地面（主导 2026-11-22：各道脚下同一种地面）：盖住各道范围的石板路面，四周各出 FLOOR_MARGIN 米；
## 上面每 DOT_STEP 米一个深色刻度点（世界坐标固定），看滑步。
const FLOOR_MATERIAL: StringName = &"hd2d:city:south_europe:mat:ground_street"
const FLOOR_MARGIN: float = 1.0
const DOT_STEP: float = 0.5
## 脚部特写：脚底点上方取 FEET_BOX 像素（宽、高）放大 FEET_SCALE 倍。
const FEET_BOX: Vector2i = Vector2i(96, 56)
const FEET_SCALE: int = 4
var _output: String
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _port: int = 0
var _size: Vector2i = Vector2i(1920, 1080)
var _zoom: float = 1.0
var _sets: PackedStringArray = []
var _npc: String = "india:walker_b"
var _only: String = ""
var _export: String = ""
var _route8: bool = false
var _gait: bool = false
## --pace walk：--route8、--gait 只走不跑（缺省 run）；--gait 给了 --sets 时录第一个帧集而不是游戏里的若昂。
var _pace: StringName = &"run"
## --south 1：--gait 只录正南、正北来回（下 4 米、停、上 4 米、停，共四趟），看南向步态。
var _south: bool = false
## --follow 1：普通模式也出最后一道的 2 倍跟拍（镜头中心右移，让最后一道落在画面中部）。
var _follow_last: bool = false
var _frame: int = 0
var _recording: bool = false
var _pass: String = ""
var _view: Hd2dCityView
var _lanes: Array[Dictionary] = []
var _labels: Array[Label] = []


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("walk-compare")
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
			"--zoom":
				_zoom = value.to_float()
			"--sets":
				_sets = value.split(",", false)
			"--npc":
				_npc = value
			"--only":
				_only = value
			"--export-current":
				_export = value
			"--route8":
				_route8 = value == "1"
			"--follow":
				_follow_last = value == "1"
			"--pace":
				_pace = StringName(value)
			"--south":
				_south = value == "1"
			"--gait":
				_gait = value == "1"
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
		index += 2
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _recording:
		_hide_ui()
		_update_labels()
		RenderingServer.force_draw(false)
		var image: Image = root.get_texture().get_image()
		var base: String = _output.path_join(_pass)
		image.save_png(base.path_join("main/frame_%05d.png" % _frame))
		_feet_strip(image).save_png(base.path_join("feet/frame_%05d.png" % _frame))
		if _gait or _follow_last or (_route8 and _lanes.size() > 1):
			_follow(image).save_png(base.path_join("follow/frame_%05d.png" % _frame))
		_frame += 1
	return false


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
	Hd2dStage.preferred_tier = Hd2dStage.TIER_HIGH
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	session.adopt(GameState.new_game(data, 0))
	main.session = session
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(_port), _port)
	session.ctx.state.world.current_port_id = _port
	main.switch_stage(GameFlow.Phase.PORT)
	_view = main.interaction.city_view as Hd2dCityView
	while _view.is_building():
		await process_frame
	if not _export.is_empty():
		_export_current()
		ToolQuit.quit(self, 0)
		return
	if _sets.is_empty() and not _gait:
		push_error("NK2_WALKCMP 没给 --sets：先用 --export-current 导出现行帧，再把目录传给 --sets 自测")
		ToolQuit.quit(self, 1)
		return
	var walk: CityWalkState = city._walk
	var origin: Vector2i = _open_area(walk.map, walk.position())
	if origin.x < 0:
		push_error("NK2_WALKCMP 找不到够大的空地")
		ToolQuit.quit(self, 1)
		return
	walk.actors = []
	var center: Vector2i = origin + (Vector2i(6, 3) if _route8 or _gait else Vector2i(6, 2))
	if _route8 and _sets.size() == 1:
		# 帧集道的八边形摆在镜头中心，跟拍不贴边。
		center.x = origin.x + 9
	if _follow_last:
		center.x = origin.x + 10
	walk.camera = Vector2i(clampi(center.x - 11, 0, 72), clampi(center.y - 11, 0, 72))
	walk.relative = center - walk.camera
	_view.refresh()
	_view.hero.visible = false
	_view.stage.rig.distance *= maxf(0.1, _zoom)
	print("NK2_WALKCMP origin=%s center=%s sets=%s" % [origin, center, _sets])
	var base: Vector3 = _view.feet_point(origin + (Vector2i(2, 1) if _route8 else Vector2i(1, 0)))
	if _gait:
		# 八边形中心对准镜头中心那一格。
		base = _view.feet_point(center) - Vector3(1.0, 0.0, 2.4)
		_lay_floor(base)
		await _record_pass("joao", base)
		print("NK2_WALKCMP frames=%d path=%s" % [_frame, _output])
		ToolQuit.quit(self, 0)
		return
	_lay_floor(base)
	for pass_name: String in ["joao", "passer"]:
		if not _only.is_empty() and _only != pass_name:
			continue
		if _route8 and pass_name != "joao":
			continue
		await _record_pass(pass_name, base)
	print("NK2_WALKCMP frames=%d path=%s" % [_frame, _output])
	ToolQuit.quit(self, 0)


## 一趟：建四道、等一秒开录，先走后跑，停一秒半收录，拆掉人物。
func _record_pass(pass_name: String, base: Vector3) -> void:
	_pass = pass_name
	_frame = 0
	for sub: String in ["main", "feet", "follow"]:
		DirAccess.make_dir_recursive_absolute(_output.path_join(pass_name).path_join(sub))
	_lanes.clear()
	if _gait:
		if not _sets.is_empty():
			_lanes.append(_set_lane(_sets[0], pass_name, base))
		else:
			var lane: Dictionary = _engine_lane(pass_name, base, false)
			var hero: Hd2dCharacter = lane["sprite"]
			hero.apply_gait_switches()
			lane["label"] = ""
			print("NK2_WALKCMP gait drive=%s eight=%s" % [hero.motion_drive, hero.eight_directions])
			_lanes.append(lane)
	elif _route8:
		# 一行：第 0 道现行（开关关），其后各帧集道。
		_lanes.append(_engine_lane(pass_name, base, false))
		for index: int in _sets.size():
			var along: Vector3 = base + Vector3((index + 1) * ROUTE8_GAP, 0.0, 0.0)
			_lanes.append(_set_lane(_sets[index], pass_name, along))
	else:
		var count: int = mini(6, _sets.size() + 2)
		for index: int in count:
			var column: int = index % LANE_COLUMNS
			var row: int = index / LANE_COLUMNS
			var at: Vector3 = base + Vector3(column * LANE_GAP.x, 0.0, row * LANE_GAP.y)
			var lane: Dictionary = (
				_engine_lane(pass_name, at, index == 1)
				if index < 2
				else _set_lane(_sets[index - 2], pass_name, at)
			)
			_lanes.append(lane)
	_make_labels()
	await _wait(1.0)
	_hide_ui()
	_recording = true
	await _wait(1.0)
	var speed: float = WALK_MPS if _pace == &"walk" else RUN_MPS
	if _gait and _south:
		for _trip: int in 4:
			await _route(_pace, speed, 1.0, [Vector2(0.0, 4.0)])
			await _wait(GAIT_STOP)
			await _route(_pace, speed, -1.0, [Vector2(0.0, 4.0)])
			await _wait(GAIT_STOP)
	elif _gait:
		for leg: Vector2 in ROUTE8:
			await _route(_pace, speed, 1.0, [leg])
			await _wait(GAIT_STOP)
		await _route(_pace, speed, 1.0, ROUTE8)
		await _wait(GAIT_STOP)
		await _route(_pace, speed, -1.0, ROUTE8)
	elif _route8:
		await _route(_pace, speed, 1.0, ROUTE8)
		await _wait(0.8)
		await _route(_pace, speed, -1.0, ROUTE8)
	else:
		await _route(&"walk", WALK_MPS, 1.0, ROUTE)
		await _wait(0.8)
		# 路人只走不跑（美术 11-22：路人只出 walk），反向那遍也走。
		if pass_name == "joao":
			await _route(&"run", RUN_MPS, -1.0, ROUTE)
		else:
			await _route(&"walk", WALK_MPS, -1.0, ROUTE)
	for lane: Dictionary in _lanes:
		_stop(lane)
	await _wait(1.5)
	_recording = false
	for lane: Dictionary in _lanes:
		var sprite: Hd2dCharacter = lane["sprite"]
		sprite.queue_free()
	for label: Label in _labels:
		label.get_parent().queue_free()
	_labels.clear()
	print("NK2_WALKCMP pass=%s frames=%d" % [pass_name, _frame])


## 第 0、1 道：现行帧，走游戏的取帧路径（steer_key、steer、advance、settle，同城市视图）；boosted 为真时
## 打开行走重启的两个引擎开关（按位移换帧、8 方向），对照素材与引擎各自的功劳。
func _engine_lane(pass_name: String, at: Vector3, boosted: bool) -> Dictionary:
	var sprite: Hd2dCharacter = Hd2dCharacter.new()
	var prefix: String = "original:person:0" if pass_name == "joao" else "hd2d:npc:%s" % _npc
	sprite.setup(_view.resolver, prefix, Hd2dPlaceholder.figure(Color.WHITE))
	sprite.motion_drive = boosted
	sprite.eight_directions = boosted
	var sprites: Dictionary = _view.get(&"_sprites_desc")
	sprite.dress(sprites)
	_view.stage.world.add_child(sprite)
	sprite.position = _view.snap_point(at)
	sprite.play(Hd2dSpriteAnimator.IDLE, &"down")
	var label: String = "现行＋开关开" if boosted else "现行"
	return {"engine": true, "sprite": sprite, "origin": at, "label": label, "facing": ""}


## 帧集道：从 <目录>/<趟>/ 读 meta.json 与各动作各方向的帧。
func _set_lane(directory: String, pass_name: String, at: Vector3) -> Dictionary:
	var info: Dictionary = _json(directory.path_join("set.json"))
	var root_dir: String = directory.path_join(pass_name)
	var meta: Dictionary = _json(root_dir.path_join("meta.json"))
	var frames: Dictionary = {}
	for state: String in ["idle", "walk", "run"]:
		var by_dir: Dictionary = {}
		for direction: String in DIRS8:
			var list: Array[Texture2D] = _load_frames(
				root_dir.path_join(state).path_join(direction)
			)
			if not list.is_empty():
				by_dir[direction] = list
		frames[state] = by_dir
	var sprite: Hd2dCharacter = Hd2dCharacter.new()
	var sprites: Dictionary = _view.get(&"_sprites_desc")
	sprite.dress(sprites)
	sprite.set_pixels_per_meter(Hd2dSceneDesc.number(meta, "pixels_per_meter", 32.0))
	_view.stage.world.add_child(sprite)
	sprite.position = _view.snap_point(at)
	var lane: Dictionary = {
		"engine": false,
		"sprite": sprite,
		"origin": at,
		"label": Hd2dSceneDesc.text(info, "label", directory.get_file()),
		"meta": meta,
		"frames": frames,
		"state": "idle",
		"facing": "down",
		"distance": 0.0,
		"clock": 0.0,
		"frame": 0,
		"note": "",
		"baseline": _foot_line(frames, Hd2dSceneDesc.number(meta, "baseline_px", 58.0)),
	}
	var counts: Array[String] = []
	var gaps: Array[String] = []
	for state: String in frames:
		var by_dir: Dictionary = frames[state]
		for direction: String in by_dir:
			var list: Array = by_dir[direction]
			counts.append("%s/%s×%d" % [state, direction, list.size()])
		if state != "idle" and not by_dir.is_empty() and by_dir.size() < DIRS8.size():
			gaps.append("%s 缺 %d 向" % [state, DIRS8.size() - by_dir.size()])
	if counts.is_empty():
		gaps.append("无帧")
	if not gaps.is_empty():
		# 样片未铺齐时在标签上注明，缺的方向退回最近的已有方向（_pick）。
		lane["label"] = "%s（%s，退回最近方向）" % [lane["label"], "、".join(gaps)]
	print(
		(
			"NK2_WALKCMP lane %s %s: baseline meta=%s 实测=%s; %s"
			% [
				lane["label"],
				pass_name,
				Hd2dSceneDesc.number(meta, "baseline_px", 58.0),
				lane["baseline"],
				", ".join(counts)
			]
		)
	)
	_show_rest(lane)
	return lane


## 按路线走一遍（sign 为 -1 时反向走回）：每帧各道同样前进，Vector2.INF 处停 0.6 秒。
func _route(state: StringName, speed: float, sign: float, route: Array[Vector2]) -> void:
	var legs: Array[Vector2] = route.duplicate()
	if sign < 0.0:
		legs.reverse()
	for leg: Vector2 in legs:
		if leg == Vector2.INF:
			for lane: Dictionary in _lanes:
				_stop(lane)
			await _wait(0.6)
			continue
		var move: Vector2 = leg * sign
		var length: float = move.length()
		var travelled: float = 0.0
		while travelled < length - 0.0001:
			var delta: float = await _tick()
			var step: float = minf(speed * delta, length - travelled)
			travelled += step
			for lane: Dictionary in _lanes:
				_advance(lane, state, move / length * step, delta)
	for lane: Dictionary in _lanes:
		_stop(lane)


## 等一帧，返回这一帧的秒数（--fixed-fps 时为固定步长）。
func _tick() -> float:
	await process_frame
	return maxf(root.get_process_delta_time(), 0.001)


## 一道走 offset 米（地面 x、z）用 delta 秒。
func _advance(lane: Dictionary, state: StringName, offset: Vector2, delta: float) -> void:
	var sprite: Hd2dCharacter = lane["sprite"]
	var origin: Vector3 = lane["origin"]
	origin += Vector3(offset.x, 0.0, offset.y)
	lane["origin"] = origin
	var before: Vector3 = sprite.position
	sprite.position = _view.snap_point(origin)
	var moved: float = before.distance_to(sprite.position)
	if lane["engine"]:
		# 同城市视图：4 向下标按现行偏置规则，画面速度给 8 方向与按实际速度判走跑，最高速度取本段速度。
		var velocity: Vector2 = offset / delta
		var facing: int = DIRS4.find(_four(offset))
		var key: String = sprite.steer_key(facing, velocity, velocity.length())
		if lane["facing"] != key:
			sprite.steer(key)
			lane["facing"] = key
		sprite.advance(moved * Hd2dBillboard.MODERN_PIXELS_PER_METER, delta)
		return
	var frames: Dictionary = lane["frames"]
	var by_dir: Dictionary = frames.get(String(state), {})
	lane["note"] = ""
	if by_dir.is_empty():
		# 缺这个动作的帧时退回另一个有帧的动作（先 walk 后 run），换帧参数也取那个动作的；标签注明“（run 代）”。
		for other: String in ["walk", "run"]:
			var found: Dictionary = frames.get(other, {})
			if not found.is_empty():
				by_dir = found
				state = StringName(other)
				lane["note"] = "（%s 代）" % other
				break
	var direction: String = _pick(by_dir, offset)
	var meta: Dictionary = lane["meta"]
	var spec: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(meta, "states"), state)
	var turned: bool = direction != lane["facing"] or String(state) != lane["state"]
	if turned and Hd2dSceneDesc.flag(spec, "restart_on_turn", false):
		lane["distance"] = 0.0
		lane["clock"] = 0.0
	lane["facing"] = direction
	lane["state"] = String(state)
	var distance: float = lane["distance"]
	var clock: float = lane["clock"]
	distance += moved
	clock += delta
	lane["distance"] = distance
	lane["clock"] = clock
	var list: Array = by_dir.get(direction, [])
	if list.is_empty():
		return
	var count: int = list.size()
	var frame: int = 0
	if Hd2dSceneDesc.text(spec, "drive", "distance") == "fps":
		frame = posmod(floori(clock * Hd2dSceneDesc.number(spec, "fps", 12.0)), count)
	else:
		var cycle: float = maxf(0.05, Hd2dSceneDesc.number(spec, "distance_per_cycle_m", 1.5))
		frame = posmod(floori(fposmod(distance, cycle) / cycle * count), count)
	lane["frame"] = frame
	var texture: Texture2D = list[frame]
	_show(lane, texture)


## 停步：现行道走 settle；帧集道落到 rest_frames 里离当前相位最近的一帧，有 idle 时换 idle。
func _stop(lane: Dictionary) -> void:
	var sprite: Hd2dCharacter = lane["sprite"]
	if lane["engine"]:
		if not str(lane["facing"]).is_empty():
			sprite.settle()
		lane["facing"] = ""
		return
	_show_rest(lane)
	lane["distance"] = 0.0
	lane["clock"] = 0.0


func _show_rest(lane: Dictionary) -> void:
	var frames: Dictionary = lane["frames"]
	var direction: String = lane["facing"]
	var idle: Dictionary = frames.get("idle", {})
	var idle_list: Array = idle.get(direction, idle.get(_fallback4(direction), []))
	if not idle_list.is_empty():
		var still: Texture2D = idle_list[0]
		_show(lane, still)
		return
	var state: String = str(lane["state"])
	if state == "idle":
		state = "walk"
	var by_dir: Dictionary = frames.get(state, {})
	if by_dir.is_empty():
		# 没有 idle 也没有这个动作（A 若昂只出 run）：取任一有帧的动作，免得开头整道不显示。
		for other: String in ["walk", "run"]:
			var found: Dictionary = frames.get(other, {})
			if not found.is_empty():
				by_dir = found
				state = other
				break
	var list: Array = by_dir.get(direction, by_dir.get(_fallback4(direction), []))
	if list.is_empty():
		return
	var meta: Dictionary = lane["meta"]
	var spec: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(meta, "states"), state)
	var rests: Array = spec.get("rest_frames", [0])
	var current: int = lane["frame"]
	var best: int = 0
	var best_gap: int = 1 << 20
	for raw: Variant in rests:
		var candidate: int = posmod(str(raw).to_int(), list.size())
		var gap: int = mini(
			posmod(candidate - current, list.size()), posmod(current - candidate, list.size())
		)
		if gap < best_gap:
			best = candidate
			best_gap = gap
	var rest: Texture2D = list[best]
	_show(lane, rest)


func _show(lane: Dictionary, texture: Texture2D) -> void:
	var sprite: Hd2dCharacter = lane["sprite"]
	var meta: Dictionary = lane["meta"]
	var baseline: float = lane["baseline"]
	sprite.set_pixels_per_meter(Hd2dSceneDesc.number(meta, "pixels_per_meter", 32.0))
	sprite.show_texture(texture, baseline)


## 帧集的脚底线：各帧不透明像素最低一行（贴图像素，取下沿）的中位数。meta 的 baseline_px 与实测差 2 像素以上时
## 用实测值（主导 11-23：A 第一版 meta 写 58、脚底多在 62～64，人沉进地里约 0.18 米，接触影与投影从脚上方起，
## 显得发飘；各道要同样落地才公平）。取中位数不取最低：跑步踢腿、斜向前脚会多伸几像素，取最低会把人抬起来。
static func _foot_line(frames: Dictionary, declared: float) -> float:
	var bottoms: Array[int] = []
	for state: String in frames:
		var by_dir: Dictionary = frames[state]
		for direction: String in by_dir:
			var list: Array = by_dir[direction]
			for texture: Texture2D in list:
				var used: Rect2i = texture.get_image().get_used_rect()
				if used.size.y > 0:
					bottoms.append(used.end.y)
	if bottoms.is_empty():
		return declared
	bottoms.sort()
	var middle: float = float(bottoms[bottoms.size() / 2])
	if absf(middle - declared) < 2.0:
		return declared
	return middle


## 帧集里有的方向中按速度取：有斜向帧时按 45° 扇区取 8 方向，否则同现行规则退回 4 方向。
## 还缺的方向（样片未铺齐 8 向时）：先退回现行 4 方向规则，再退到角度最近的已有方向。
func _pick(by_dir: Dictionary, offset: Vector2) -> String:
	var angle: float = atan2(offset.x, -offset.y)
	var sector: int = posmod(roundi(angle / (PI / 4.0)), 8)
	var eight: String = DIRS8[sector]
	if by_dir.has(eight):
		return eight
	var four: String = _four(offset)
	if by_dir.has(four) or by_dir.is_empty():
		return four
	var best: String = four
	var best_gap: int = 99
	for step: int in 8:
		var candidate: String = DIRS8[step]
		var gap: int = mini(posmod(step - sector, 8), posmod(sector - step, 8))
		if by_dir.has(candidate) and gap < best_gap:
			best = candidate
			best_gap = gap
	return best


## 现行 4 方向规则（gait.facing_side_bias 0.35）：|y| 大于 |x| + 0.35 取上下，否则取左右。
static func _four(offset: Vector2) -> String:
	var unit: Vector2 = offset.normalized()
	if absf(unit.y) > absf(unit.x) + SIDE_BIAS:
		return "down" if unit.y > 0.0 else "up"
	return "right" if unit.x > 0.0 else "left"


static func _fallback4(direction: String) -> String:
	if DIRS4.has(direction):
		return direction
	return "right" if direction.contains("right") else "left"


func _load_frames(directory: String) -> Array[Texture2D]:
	var list: Array[Texture2D] = []
	if not DirAccess.dir_exists_absolute(directory):
		return list
	var names: PackedStringArray = DirAccess.get_files_at(directory)
	var sorted: Array[String] = []
	for name: String in names:
		if name.get_extension().to_lower() == "png":
			sorted.append(name)
	sorted.sort()
	for name: String in sorted:
		var image: Image = Image.load_from_file(directory.path_join(name))
		if image != null and not image.is_empty():
			list.append(ImageTexture.create_from_image(image))
	return list


static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## 藏掉标签层以外、层号不小于 0 的画布层（HUD）；每帧开录前调用，免得界面自己又显示出来。
func _hide_ui() -> void:
	for node: Node in root.find_children("*", "CanvasLayer", true, false):
		var layer: CanvasLayer = node
		if layer.layer >= 0 and layer.layer != LABEL_LAYER:
			layer.visible = false


## 统一地面：各道范围铺一块同一种石板路面（贴图按世界坐标平铺，2 米一张），加每 DOT_STEP 米一个刻度点。
func _lay_floor(base: Vector3) -> void:
	var low: Vector2 = Vector2(base.x, base.z) - Vector2.ONE * FLOOR_MARGIN
	var rows: int = ceili(6.0 / LANE_COLUMNS)
	var span: Vector2 = (
		Vector2((LANE_COLUMNS - 1) * LANE_GAP.x + 3.0, (rows - 1) * LANE_GAP.y + 2.0)
		+ Vector2.ONE * FLOOR_MARGIN * 2.0
	)
	if _route8 or _gait:
		low += ROUTE8_LOW
		span = (
			ROUTE8_SIZE + Vector2(_sets.size() * ROUTE8_GAP, 0.0) + Vector2.ONE * FLOOR_MARGIN * 2.0
		)
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = span
	var material: StandardMaterial3D = StandardMaterial3D.new()
	var texture: Texture2D = _view.resolver.resolve(FLOOR_MATERIAL, &"hd2d") as Texture2D
	material.albedo_texture = texture
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.5
	material.roughness = 0.9
	var slab: MeshInstance3D = MeshInstance3D.new()
	slab.name = "WalkCompareFloor"
	slab.mesh = plane
	slab.material_override = material
	slab.position = Vector3(low.x + span.x * 0.5, 0.004, low.y + span.y * 0.5)
	_view.stage.world.add_child(slab)
	var dot: PlaneMesh = PlaneMesh.new()
	dot.size = Vector2.ONE * 0.05
	var ink: StandardMaterial3D = StandardMaterial3D.new()
	ink.albedo_color = Color(0.12, 0.1, 0.08)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material = ink
	var columns: int = floori(span.x / DOT_STEP) + 1
	var lines: int = floori(span.y / DOT_STEP) + 1
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = dot
	multi.instance_count = columns * lines
	for row: int in lines:
		for column: int in columns:
			var at: Vector3 = Vector3(
				floorf(low.x / DOT_STEP) * DOT_STEP + column * DOT_STEP,
				0.008,
				floorf(low.y / DOT_STEP) * DOT_STEP + row * DOT_STEP
			)
			multi.set_instance_transform(row * columns + column, Transform3D(Basis(), at))
	var dots: MultiMeshInstance3D = MultiMeshInstance3D.new()
	dots.name = "WalkCompareDots"
	dots.multimesh = multi
	_view.stage.world.add_child(dots)
	print("NK2_WALKCMP floor=%s span=%s texture=%s" % [low, span, texture != null])


## 各道标签：画在人物头顶上方。
func _make_labels() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = LABEL_LAYER
	root.add_child(layer)
	for lane: Dictionary in _lanes:
		var label: Label = Label.new()
		label.text = lane["label"]
		label.add_theme_font_size_override(&"font_size", 26)
		label.add_theme_color_override(&"font_color", Color.YELLOW)
		label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		label.add_theme_constant_override(&"outline_size", 6)
		layer.add_child(label)
		_labels.append(label)


func _update_labels() -> void:
	var camera: Camera3D = root.get_viewport().get_camera_3d()
	if camera == null:
		return
	for index: int in _labels.size():
		var lane: Dictionary = _lanes[index]
		var sprite: Hd2dCharacter = lane["sprite"]
		var head: Vector2 = camera.unproject_position(sprite.position + Vector3(0.0, 2.3, 0.0))
		_labels[index].text = str(lane["label"]) + str(lane.get("note", ""))
		_labels[index].position = head - Vector2(_labels[index].size.x * 0.5, 30.0)


## 各道脚部特写横条：脚底点上方 FEET_BOX 像素，最近邻放大 FEET_SCALE 倍，按道序左右排开。
func _feet_strip(image: Image) -> Image:
	var camera: Camera3D = root.get_viewport().get_camera_3d()
	var cell: Vector2i = FEET_BOX * FEET_SCALE
	var strip: Image = Image.create(cell.x * _lanes.size(), cell.y, false, image.get_format())
	if camera == null:
		return strip
	for index: int in _lanes.size():
		var lane: Dictionary = _lanes[index]
		var sprite: Hd2dCharacter = lane["sprite"]
		var feet: Vector2 = camera.unproject_position(sprite.position)
		var corner: Vector2i = Vector2i(
			clampi(roundi(feet.x) - FEET_BOX.x / 2, 0, image.get_width() - FEET_BOX.x),
			clampi(roundi(feet.y) - FEET_BOX.y + 12, 0, image.get_height() - FEET_BOX.y)
		)
		var piece: Image = image.get_region(Rect2i(corner, FEET_BOX))
		piece.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
		strip.blit_rect(piece, Rect2i(Vector2i.ZERO, cell), Vector2i(index * cell.x, 0))
	return strip


## --route8、--gait 的跟拍（主导 11-23：只看 D 道、2 倍放大、人物居中、地面在动）：以最后一道人物腰部为中心裁
## 半幅（--gait 为 1 ÷ GAIT_ZOOM）画面，最近邻放大回整幅尺寸；靠画面边缘时裁框夹在画面内。
func _follow(image: Image) -> Image:
	var camera: Camera3D = root.get_viewport().get_camera_3d()
	var factor: int = GAIT_ZOOM if _gait else 2
	var half: Vector2i = image.get_size() / factor
	var lane: Dictionary = _lanes[_lanes.size() - 1]
	var sprite: Hd2dCharacter = lane["sprite"]
	var middle: Vector2 = Vector2(image.get_size()) * 0.5
	if camera != null:
		middle = camera.unproject_position(sprite.position + Vector3(0.0, 0.9, 0.0))
	var corner: Vector2i = Vector2i(
		clampi(roundi(middle.x) - half.x / 2, 0, image.get_width() - half.x),
		clampi(roundi(middle.y) - half.y / 2, 0, image.get_height() - half.y)
	)
	var piece: Image = image.get_region(Rect2i(corner, half))
	piece.resize(half.x * factor, half.y * factor, Image.INTERPOLATE_NEAREST)
	return piece


## 全图找离主角最近、13 × 7 格连同四周一格都不挡路的空地（六道上下两行各三道加路线余量），返回左上格。
func _open_area(map: CityMapDef, near: Vector2i) -> Vector2i:
	var size: Vector2i
	var best: Vector2i = Vector2i(-1, -1)
	# 13 × 7 都找不到时退到 11 × 6（右侧一道的路线可能贴近建筑）。
	for attempt: Vector2i in [Vector2i(13, 7), Vector2i(11, 6)]:
		if best.x >= 0:
			break
		size = attempt
		best = _scan(map, near, size)
	return best


func _scan(map: CityMapDef, near: Vector2i, size: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_gap: int = 1 << 30
	for y: int in range(2, map.height - size.y - 2):
		for x: int in range(1, map.width - size.x - 1):
			var open: bool = true
			for dy: int in range(-1, size.y + 1):
				for dx: int in range(-1, size.x + 1):
					if open and CityMapRules.is_blocked(map, Vector2i(x + dx, y + dy)):
						open = false
			if open and (Vector2i(x, y) - near).length_squared() < best_gap:
				best = Vector2i(x, y)
				best_gap = (Vector2i(x, y) - near).length_squared()
	return best


## 把现行若昂与 --npc 路人的 idle、walk、run 导出成帧集目录（4 方向；按游戏条目写 meta.json）。
func _export_current() -> void:
	var targets: Dictionary = {"joao": "original:person:0", "passer": "hd2d:npc:%s" % _npc}
	DirAccess.make_dir_recursive_absolute(_export)
	var info: FileAccess = FileAccess.open(_export.path_join("set.json"), FileAccess.WRITE)
	info.store_string(JSON.stringify({"label": "现行帧（导出）"}, "  "))
	info.close()
	for name: String in targets:
		var states: Dictionary = {}
		var meta: Dictionary = {"pixels_per_meter": 32, "baseline_px": 58, "states": states}
		for state: String in ["idle", "walk", "run"]:
			for direction: String in DIRS4:
				var id: StringName = StringName("%s:%s:%s" % [targets[name], state, direction])
				if not _view.resolver.has_frames(id, &"hd2d"):
					continue
				var entry: Dictionary = _view.resolver.resolve_frames(id, &"hd2d")
				var textures: Array = entry.get("textures", [])
				var out: String = _export.path_join(name).path_join(state).path_join(direction)
				DirAccess.make_dir_recursive_absolute(out)
				for index: int in textures.size():
					var texture: Texture2D = textures[index]
					texture.get_image().save_png(out.path_join("frame_%03d.png" % index))
				meta["pixels_per_meter"] = Hd2dSceneDesc.number(entry, "pixels_per_meter", 32.0)
				meta["baseline_px"] = Hd2dSceneDesc.number(entry, "baseline_px", 58.0)
				if state == "idle" or states.has(state):
					continue
				var fps: float = Hd2dSceneDesc.number(entry, "fps", 0.0)
				var cycle: float = (
					Hd2dSceneDesc.number(entry, "distance_per_cycle_px", 128.0) / 64.0
				)
				states[state] = (
					{"drive": "fps", "fps": fps, "restart_on_turn": true}
					if fps > 0.0
					else {"drive": "distance", "distance_per_cycle_m": cycle}
				)
		var file: FileAccess = FileAccess.open(
			_export.path_join(name).path_join("meta.json"), FileAccess.WRITE
		)
		file.store_string(JSON.stringify(meta, "  "))
		file.close()
		print("NK2_WALKCMP export %s → %s %s" % [targets[name], _export.path_join(name), meta])


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
