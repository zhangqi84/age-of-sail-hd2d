# 验收：无（主导 2026-11-11 派单：A2 城市整屏 A 版第 3、4、19 帧实机截图，与原型并排；非 GUT，带窗口运行）。
# 若昂开局在里斯本（港 0），打开 Hd2dCityWayfinding，站到交易所门左下，拍四帧：
#   f02：点地后的落点金环（交易所门南 3 格），鼠标移开；
#   f03：离门 2 格、鼠标悬停交易所门（门描边 + 名签；目标府邸在画面外 → 指引标）；
#   f04：离门 1 格、悬停（名签多一行“▶ 进入”）；
#   fgoal、fgoal2：目标府邸门在画面内，目标版木牌单行与双行；
#   f19：见过公爵（flag_0）后目标换成造船厂，鼠标移开（只剩目标指引标）；f19s 为新目标滑入途中；
#   a_ur、a_dr、a_r、a_dl、a_u：主角站到造船厂门的左下、左上、正左、右上、正下约 20 格外，目标在右上、右下、
#   正右、左下、正上，看指引箭头方向（用户 2026-11-19）。
# 用法：godot --path . -s res://tests/visual/capture_city_wayfinding.gd -- --outpath <目录> --data <内容目录>
#   [--size 1920x1080] [--release 1] [--dry 1]
# --release 1：模拟发布导出（art_release 特性，ArtResolver 严格模式），同 capture_city_ports.gd。
# 输出：<目录>/f02.png、f03.png、f04.png、f19.png、a_*.png；日志行 NK2_WAYFIND shot|tags|markers|box。
extends SceneTree

const MARKET: int = 0
## 方向小图：[名字, 目标相对主角的格方向（x 右、y 南）]；主角站在目标反方向 ARROW_REACH_CELLS 格处。
const ARROW_SHOTS: Array = [
	["a_ur", Vector2i(1, -1)],
	["a_dr", Vector2i(1, 1)],
	["a_r", Vector2i(1, 0)],
	["a_dl", Vector2i(-1, 1)],
	["a_u", Vector2i(0, -1)],
]
const ARROW_REACH_CELLS: int = 20

var _output: String = OS.get_user_data_dir().path_join("city-wayfinding")
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _size: Vector2i = Vector2i(1920, 1080)
var _release: bool = false
## --dry 1：不截图，只打各层可见性与节点数（开窗前先无头空跑，确认名签、描边、指引标、金环都在；主导 2026-11-21）。
var _dry: bool = false


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
			"--size":
				_size = Vector2i(value.get_slice("x", 0).to_int(), value.get_slice("x", 1).to_int())
			"--release":
				_release = value == "1"
			"--dry":
				_dry = value == "1"
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


func _run() -> void:
	if _release:
		# 用静态函数、退出前还原（同 capture_city_ports.gd）：静态变量里留着 lambda 时退出码 134。
		ArtResolver.feature_probe = _release_feature
	Hd2dCityWayfinding.enabled = true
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
	# 顶栏港名与目标条按协调器的会话取（同 capture_city_houses.gd）；不绑时顶栏缺城市名、f19 目标条不换。
	main.presentation.attach_session(session)
	# 底边操作提示亮 5 秒后淡出（HdKeyHints.HOLD）：拍图时常亮，各帧一致（主导 2026-11-19，720 档 f19 淡了一半）。
	main.presentation.hud.key_hints.steady = true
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
	view.animation_speed = 0.0
	# 夹具里没有城市流程：关掉空闲帧（它会交 idle 并清掉“等输入”，等流程再要输入），每拍前置“街上等走路输入”
	# （指引层只在此时显示，RC-347）。
	view.idle_frames = false
	var door: Vector2i = _door(map, MARKET)
	print("NK2_WAYFIND door=%s" % door)
	# 同点地：视图的点地目标与落点圈一致，否则下一帧 update 当“目标已变”收起落点圈。
	view._goal = door + Vector2i(0, 3)
	view.wayfinding.mark_goal(door + Vector2i(0, 3))
	await _shot(main, view, door + Vector2i(-3, 3), Vector2i(-1, -1), "f02")
	view.wayfinding.clear_goal()
	await _shot(main, view, door + Vector2i(-3, 3), door, "f03")
	await _shot(main, view, door + Vector2i(-1, 2), door, "f04")
	# 目标版木牌（右端正圆锚纹火漆，主导 2026-11-21 补拍）：主角站到目标府邸（7 号门）前。fgoal 鼠标移开、单行
	# （目标版切图）；fgoal2 离门 1 格悬停、双行（常态底板叠火漆件）。
	var residence: Vector2i = _door(map, Hd2dCityWayfinding.RESIDENCE_DOOR)
	print("NK2_WAYFIND residence=%s" % residence)
	if residence.x >= 0:
		var near: Vector2i = _walkable_near(map, residence + Vector2i(-3, 3))
		await _shot(main, view, near, Vector2i(-1, -1), "fgoal")
		var close: Vector2i = _walkable_near(map, residence + Vector2i(-1, 2))
		await _shot(main, view, close, residence, "fgoal2")
	StoryVars.new(session.ctx.state.story, "personal").set_flag("flag_0", true)
	# 目标条只在事件后刷新；夹具直接改旗标，手动刷一次（GameUiCoordinator._update_hud）。
	main.presentation.call("_update_hud")
	# 定稿第 19 帧：新目标已滑入、旧目标划线还留着（GoalStrip 交替动画约 1.2 秒，旧行留 4 秒）。
	# f19s：新目标滑入途中（约 0.15 秒，新目标一行半透明、偏右）；f19 接着等到约 1.6 秒（滑完、旧目标划线还在）。
	await _shot(main, view, door + Vector2i(-3, 3), Vector2i(-1, -1), "f19s", 0.0, 0.15)
	await _shot(main, view, door + Vector2i(-3, 3), Vector2i(-1, -1), "f19", 1.2)
	var goals: Array[Vector2i] = Hd2dCityWayfinding.target_doors(view)
	if not goals.is_empty():
		var goal: Vector2i = goals[0]
		for item: Array in ARROW_SHOTS:
			var bearing: Vector2i = item[1]
			var stand: Vector2i = _walkable_near(map, goal - bearing * ARROW_REACH_CELLS)
			await _shot(main, view, stand, Vector2i(-1, -1), str(item[0]))
	ArtResolver.feature_probe = OS.has_feature
	ToolQuit.quit(self, 0)


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


func _door(map: CityMapDef, building: int) -> Vector2i:
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var id: int = door["building_id"]
		if id == building and Hd2dCitySigns.is_valid_door(map, Vector2i(x, y), id):
			return Vector2i(x, y)
	return Vector2i(-1, -1)


## 离 cell 最近的可走格（往外一圈圈找，最多 6 格）；都不行时原样返回。
func _walkable_near(map: CityMapDef, cell: Vector2i) -> Vector2i:
	var target: Vector2i = Vector2i(
		clampi(cell.x, 1, map.width - 2), clampi(cell.y, 1, map.height - 2)
	)
	for radius: int in 7:
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var near: Vector2i = target + Vector2i(dx, dy)
				if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
					continue
				if not CityMapRules.is_blocked(map, near):
					return near
	return target


## 主角站 cell，鼠标停在 hover 门格上（-1 表示移到画面左下角空地），等几帧再拍。
func _shot(
	_main: GameMain,
	view: Hd2dCityView,
	cell: Vector2i,
	hover: Vector2i,
	name: String,
	settle: float = 0.4,
	strip_at: float = -1.0
) -> void:
	var walk: CityWalkState = view.walk
	walk.camera = Vector2i(clampi(cell.x - 12, 0, 72), clampi(cell.y - 13, 0, 72))
	walk.relative = cell - walk.camera
	walk.actors = [] as Array[CityActor]
	view.refresh()
	view.controls.waiting = true
	for frame: int in 3:
		await process_frame
	var mouse: Vector2 = Vector2(40, _size.y - 40)
	if hover.x >= 0:
		mouse = await _hover_point(view, hover)
	_move_mouse(mouse)
	view.hero._process(0.0)
	for frame: int in 4:
		await process_frame
	view.wayfinding.update(mouse)
	await create_timer(settle).timeout
	# strip_at≥0：把目标条定在滑入第 strip_at 秒再拍（窗口帧率不稳，等帧拍不到滑入中途）。
	var strips: Array[Node] = root.find_children("*", "GoalStrip", true, false)
	for strip: Node in strips:
		if strip_at >= 0.0:
			strip.set_process(false)
			strip.set("_since", strip_at)
			strip.call("_slide", strip_at)
	await process_frame
	var path: String = _output.path_join(name + ".png")
	if _dry:
		path = "(dry)"
	else:
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_png(path)
	for strip: Node in strips:
		strip.set_process(true)
	var overlay: Hd2dCityWayfindingOverlay = view.wayfinding.overlay
	for marker: Dictionary in overlay.markers:
		var box: Rect2 = marker["box"]
		var angle: float = marker["angle"]
		print(
			(
				"NK2_WAYFIND box=%s shot=%s angle=%.1f rect=%d,%d,%d,%d"
				% [
					name,
					name,
					rad_to_deg(angle),
					box.position.x,
					box.position.y,
					box.size.x,
					box.size.y
				]
			)
		)
	print(
		(
			"NK2_WAYFIND shot=%s hero=%s hover=%s layer=%s tags=%d outline=%d markers=%d ring=%s path=%s"
			% [
				name,
				cell,
				view.wayfinding.hovered,
				view.wayfinding._layer.visible,
				overlay.tags.size(),
				overlay.outline.size(),
				overlay.markers.size(),
				view.wayfinding._ring.visible,
				path
			]
		)
	)


## 悬停点按格子取：从门格屏幕点往上（门楣、挂牌）逐档试，取第一个命中这道门的点（1280×720 时固定像素偏移
## 会落到隔壁银行门上，主导 2026-11-18）；都不中时退回门格本身。
func _hover_point(view: Hd2dCityView, door: Vector2i) -> Vector2:
	var base: Vector2 = view.cell_screen_position(door)
	var k: float = _size.y / 1080.0
	for lift: float in [60.0, 30.0, 0.0]:
		var point: Vector2 = base + Vector2(0, -lift * k)
		_move_mouse(point)
		await process_frame
		view.wayfinding.update(point)
		if view.wayfinding.hovered == door:
			return point
	return base


## 移鼠标：带窗口时挪真光标；另发一个鼠标移动事件，无头（--dry）下视口的鼠标位置也跟着变，
## 城市视图每帧按视口鼠标位置重算悬停，不会把夹具给的悬停冲掉（11-21 空跑帧 3、4 悬停为空）。
func _move_mouse(point: Vector2) -> void:
	Input.warp_mouse(point)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
