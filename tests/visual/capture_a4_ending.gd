# 验收：无（A4 结局演出实拍，供“定稿帧｜实拍”对照；主导 11-14 派）
# 装配真实 GameMain（发布配置：art_release 特性、HD 皮肤），按主角开新局后进结局舞台，逐段停帧截图：
# 章题、对白（右侧说话人）、收尾旁白、后日谈、片尾滚动、终、制作名单、名单末帧、统计卡、跳过确认，
# 以及标题画面的结局短讯卡。只截图，不改存档、不碰偏好（user:// 隔离）。
# 用法（要窗口，不能无头）：
#   godot --path <repo> --resolution 1280x720 -s res://tests/visual/capture_a4_ending.gd -- \
#     --data <内容目录> --outpath <目录> --size 1280x720 [--heroes 0,1,2,3,4,5] [--career 1]
extends SceneTree

const CAREER_RETIRED: int = 0x10
const CAREER_DUKE: int = 0x0f

var _main: GameMain
var _out: String = ""
var _size: Vector2i = Vector2i(1280, 720)


func _initialize() -> void:
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-a4cap/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	var release: Callable = _release_feature
	ArtResolver.feature_probe = release
	ViewSet.feature_probe = release
	UiSkin.feature_probe = release
	_run.call_deferred()


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


func _arg(key: String, fallback: String) -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = args.find(key)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else fallback


func _run() -> void:
	var parts: PackedStringArray = _arg("--size", "1280x720").split("x")
	_size = Vector2i(int(parts[0]), int(parts[1]))
	DisplayServer.window_set_size(_size)
	root.size = _size
	_out = _arg("--outpath", "user://a4cap")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.content_directory = _arg("--data", "")
	root.add_child(_main)
	# 发布配置会先放片头（约一分钟），等到标题菜单出来再拍。
	# 窗口在后台时会降帧，按时间等（最多 400 秒），不按帧数。
	var deadline: int = Time.get_ticks_msec() + 400_000
	var ready: bool = false
	while not ready and Time.get_ticks_msec() < deadline:
		ready = _main.session != null and _main.stage != null and _main.ui.active
		await process_frame
	if not ready:
		push_error("等不到标题菜单")
		ToolQuit.quit(self, 1)
		return
	await _frames(30)
	# 结-13：标题画面右侧的结局短讯卡。
	_main._title_notice(TextRef.ui(EndingFlow.TITLE_NOTICE))
	await _frames(10)
	await _shot("13_title_notice")
	var heroes: PackedStringArray = _arg("--heroes", "0,1,2,3,4,5").split(",")
	for raw: String in heroes:
		if not raw.strip_edges().is_empty():
			await _main_ending(raw.to_int())
	if _arg("--career", "1") == "1":
		await _career(CAREER_RETIRED, 0)
		await _career(CAREER_DUKE, 0)
	print("A4_CAPTURE_DONE " + _out)
	ToolQuit.quit(self, 0)


## 主线结局：章题、对白、收尾、后日谈、片尾滚动、终、名单、末帧；若昂另拍跳过确认。
func _main_ending(hero: int) -> void:
	var state: GameState = _new_game(hero)
	var catalog: Dictionary = _main.session.ctx.data.ending_sequences()
	var routes: Dictionary = catalog.get("routes", {})
	var route: Array = routes.get(str(hero), [])
	var history: Array = catalog.get("history", [])
	var lines: Array[Dictionary] = EndingFlow._original_lines(
		route, EndingFlow._names(state.person(hero))
	)
	var switch_at: int = lines.size()
	lines.append_array(EndingFlow._original_lines(history))
	var spec: Dictionary = {
		"kind": &"main",
		"param": hero,
		"hero": hero,
		"key": EndingFlow.ending_key(hero, false),
		"lines": lines,
		"music_switch": switch_at
	}
	var view: EndingView = await _enter()
	var tag: String = "main%d" % hero
	_play(view, spec)
	await _until_segment(view, "chapter")
	await _seconds(1.2)
	await _shot(tag + "_03_chapter")
	view.advanced.emit()
	if hero in [0, 2, 3, 4]:
		await _until_segment(view, "dialogue")
		await _all_speakers(view, tag + "_04_dialogue")
	await _until_segment(view, "closing")
	await _seconds(1.0)
	await _shot(tag + "_06_closing")
	if hero == 0:
		view.request_skip_prompt()
		await _frames(6)
		await _shot(tag + "_12_skip_first")
		view.set_seen_check(func(_key: String) -> bool: return true)
		view._close_prompt()
		view.request_skip_prompt()
		await _frames(6)
		await _shot(tag + "_12_skip_seen")
		view._close_prompt()
	view.request_skip()
	await _until_segment(view, "epilogue")
	await _seconds(1.0)
	await _shot(tag + "_07_epilogue")
	view.request_skip()
	await _until_segment(view, "history")
	if hero == 0:
		await _seconds(9.0)
		await _shot(tag + "_08_history")
	view.request_skip()
	await _until_segment(view, "fin")
	await _seconds(1.6)
	await _shot(tag + "_09_fin")
	view.advanced.emit()
	await _until_segment(view, "credits")
	if hero == 0:
		await _seconds(12.0)
		await _shot(tag + "_10_credits")
	view.request_skip()
	await _until(func() -> bool: return view._logo.visible or not view.playing, 300)
	await _seconds(0.5)
	if hero == 0:
		await _shot(tag + "_10_logo")
	view.advanced.emit()
	await _until(func() -> bool: return not view.playing, 300)


## 生涯结局：章题、授爵对白、名单、统计卡。
func _career(param: int, hero: int) -> void:
	var state: GameState = _new_game(hero)
	var catalog: Dictionary = _main.session.ctx.data.ending_sequences()
	var lines: Array[Dictionary] = []
	if param == CAREER_DUKE:
		state.person(hero).nation_id = 0
		var extra: Array = catalog.get("extra_175d", [])
		lines.append_array(EndingFlow._original_lines(extra, EndingFlow._names(state.person(hero))))
	var switch_at: int = lines.size()
	lines.append_array(EndingFlow._career_lines(_main.session.ctx, state, param))
	var spec: Dictionary = {
		"kind": &"career",
		"param": param,
		"hero": hero,
		"key": EndingFlow.ending_key(param, true),
		"lines": lines,
		"music_switch": switch_at if param == CAREER_DUKE else -1,
		"card": EndingFlow.career_card(_main.session.ctx, state, param)
	}
	var tag: String = "duke" if param == CAREER_DUKE else "retired"
	var view: EndingView = await _enter()
	_play(view, spec)
	await _until_segment(view, "chapter")
	await _seconds(1.2)
	await _shot(tag + "_03_chapter")
	view.advanced.emit()
	if param == CAREER_DUKE:
		await _until_segment(view, "duke")
		await _all_speakers(view, tag + "_05_duke")
	await _until_segment(view, "credits")
	view.request_skip()
	await _until_segment(view, "card")
	await _seconds(1.0)
	await _shot(tag + "_11_card")
	view.advanced.emit()
	await _until(func() -> bool: return not view.playing, 300)


func _new_game(hero: int) -> GameState:
	var data: GameData = _main.session.ctx.data
	var state: GameState = GameState.new_game(data, hero)
	_main.session.adopt(state)
	return state


func _enter() -> EndingView:
	# 标题菜单的等待还挂着（脚本不走标题流程）：收起菜单层与标题画面，只看结局舞台。
	_main.ui.visible = false
	if is_instance_valid(_main.presentation.title_screen):
		_main.presentation.title_screen.visible = false
	_main.switch_stage(GameFlow.Phase.ENDING)
	await _frames(4)
	var view: EndingView = _main.stage.get_node_or_null("View") as EndingView
	return view


func _play(view: EndingView, spec: Dictionary) -> void:
	await view.play(spec)


## 对白逐页翻到本段结束：每出现一个新的“左右立绘图号＋说话方”组合拍一张（头顶核对用）。
## 第一张存为 <名>.png（对照图沿用），之后依次 <名>_2.png、<名>_3.png……
func _all_speakers(view: EndingView, name: String) -> void:
	var box: GameTextBox = _main.text_box
	var segment: String = str(view.snapshot()["segment"])
	var seen: Dictionary = {}
	for page: int in 60:
		var active: bool = await _until(
			func() -> bool: return box.active or str(view.snapshot()["segment"]) != segment, 600
		)
		if not active or str(view.snapshot()["segment"]) != segment:
			return
		await _seconds(1.2)
		var key: String = "%s|%s" % [view._stand_set.images, view.snapshot()["speaking"]]
		if not seen.has(key):
			seen[key] = true
			await _shot(name if seen.size() == 1 else "%s_%d" % [name, seen.size()])
		box.advance()
		await _frames(2)
		box.advance()
		await _frames(4)


## 对白推到右侧说话人那一句、打完字。
func _right_speaker(view: EndingView) -> void:
	var box: GameTextBox = _main.text_box
	var segment: String = str(view.snapshot()["segment"])
	# 有的主角整段对白只有一侧说话：最多翻 12 页，段落变了就停，拍当时的画面。
	for step: int in 12:
		await _until(func() -> bool: return box.active, 300)
		await _seconds(1.2)
		if str(view.snapshot()["speaking"]) == "right":
			return
		if str(view.snapshot()["segment"]) != segment:
			return
		box.advance()
		await _frames(2)
		box.advance()
		await _frames(2)


func _until_segment(view: EndingView, segment: String) -> void:
	var found: bool = await _until(
		func() -> bool: return str(view.snapshot()["segment"]) == segment, 1200
	)
	print(
		(
			"A4_SEGMENT want=%s found=%s now=%s t=%d timeline=%s"
			% [segment, found, view.snapshot()["segment"], Time.get_ticks_msec(), view.timeline]
		)
	)


func _until(condition: Callable, frames: int) -> bool:
	for frame: int in frames:
		if condition.call():
			return true
		await process_frame
	return condition.call()


func _seconds(seconds: float) -> void:
	await create_timer(seconds).timeout


func _frames(count: int) -> void:
	for frame: int in count:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = _out.path_join("%s_%dx%d.png" % [name, _size.x, _size.y])
	image.save_png(path)
	print("A4_SHOT " + path)
