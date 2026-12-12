# 验收：无（M7-17 发布严格模式走查：剧情演出与结局部分，非业务验收，只列缺失素材）。
# 场景夹具（scenario_runner）走不到剧情演出和结局：剧情由 StoryReplay 播放，结局在 GameMain 的结局舞台。
# 这里把 ArtResolver、ViewSet、UiSkin 的导出特性查询换成“有 art_release”，装配真实 GameMain，
# 依次播放回想画廊里的每个剧情事件（跳过，跳过时仍逐拍应用插图与舞台），再按六条主线路线、退休、
# 授爵三类结局逐段快放，收集 art.strict_missing 诊断。同一缺图只在首次出现处记一次。
# 用法（可无头）：
#   godot --headless --path <repo> --script res://tests/art/release_story_ending_walk.gd --
#     --data <本次内容目录> --out <输出.json>
extends SceneTree

const STRICT_CODE: StringName = &"art.strict_missing"
const CAREER_RETIRED: int = 0x10
const CAREER_DUKE: int = 0x0f

var _directory: String = OS.get_environment("NEWKOUKAI2_DATA")
var _output: String = "user://release_story_ending_walk.json"
var _main: GameMain
var _seen: Dictionary = {}
## 装配时的会话（标题流程挂在它上面）；结局段换上的会话在换下时就放掉，收尾前换回它再有序收尾（RC-448）。
var _original: GameSession


## 结局台词经会话的 ui.show_text 弹出；空应答的 ScriptedInteraction 会在首句就 quit(1)，这里一律直接确认。
class AutoConfirm:
	extends ScriptedInteraction

	func _next(_expected: String) -> Dictionary:
		return {}


func _initialize() -> void:
	# 与 GUT 启动钩子同样隔离 user://，不读写玩家真实的偏好与存档。
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting(
		"application/config/custom_user_dir_name",
		"NewKoukai2-walk/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		if args[index] not in ["--data", "--out"] or index + 1 >= args.size():
			push_error("未知参数或缺值：" + args[index])
			quit(2)
			return
		match args[index]:
			"--data":
				_directory = args[index + 1]
			"--out":
				_output = args[index + 1]
		index += 2
	if _directory.is_empty():
		push_error("必须用 --data 指定本次构建的内容目录")
		quit(2)
		return
	# 用静态函数而不是 lambda：特性查询会在后台线程搭场景时调用（城市几何、区块载入），
	# 首版用 lambda 时 GameMain 起到标题后 C++ 报 recursive_mutex lock failed 崩溃（−6），疑与此有关。
	var release: Callable = _release_feature
	ArtResolver.feature_probe = release
	ViewSet.feature_probe = release
	UiSkin.feature_probe = release
	_run.call_deferred()


static func _release_feature(feature: String) -> bool:
	return feature == ArtResolver.RELEASE_FEATURE or OS.has_feature(feature)


func _run() -> void:
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.content_directory = _directory
	root.add_child(_main)
	for frame: int in 600:
		await process_frame
		if _main.session != null and _main.stage != null:
			break
	if _main.session == null:
		push_error("游戏未能装配会话")
		quit(1)
		return
	_original = _main.session
	Diagnostics.clear()
	var report: Dictionary = {"release_views": _main.views.release, "story": [], "endings": []}
	report["story"] = await _walk_story()
	report["endings"] = await _walk_endings()
	var missing: Array = _seen.keys()
	missing.sort()
	report["missing"] = missing
	var file: FileAccess = FileAccess.open(_output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ", false) + "\n")
	file.close()
	var story_events: Array = report["story"]
	var endings: Array = report["endings"]
	print(
		(
			"RELEASE_STORY_ENDING story_events=%d endings=%d missing=%d release_views=%s out=%s"
			% [
				story_events.size(),
				endings.size(),
				missing.size(),
				report["release_views"],
				_output
			]
		)
	)
	print("RELEASE_STORY_ENDING_MISSING " + JSON.stringify(missing))
	await _shutdown()
	quit(0)


## RC-448：写完结果后先有序收尾再退出，与玩家退出同一条路（GameShutdown.prepare／unwind）。
## 原来直接 quit(0)：挂起的流程协程和被换下的会话留到引擎清理阶段才析构，某些脚本加载顺序下访问已释放的锁，
## macOS 上退出码 -6（libc++abi recursive_mutex lock failed）。
func _shutdown() -> void:
	_retire(_main.session)
	_main.session = _original
	await _main.prepare_shutdown()
	root.remove_child(_main)
	_main.queue_free()
	_main = null
	for frame: int in 4:
		await process_frame
	ArtResolver.feature_probe = OS.has_feature
	ViewSet.feature_probe = OS.has_feature
	UiSkin.feature_probe = OS.has_feature


## 换下的结局会话放掉上下文（原装配会话留到收尾由 prepare_shutdown 处理）。
func _retire(session: GameSession) -> void:
	if session != null and session != _original:
		session.abandon_for_quit()


## 回想画廊的每个剧情事件：开播后下一帧请求跳过；跳过仍逐拍应用插图、舞台与人物。
func _walk_story() -> Array:
	var rows: Array = []
	var catalog: StoryGalleryCatalog = StoryGalleryCatalog.new()
	for key: String in catalog.event_keys():
		var description: StoryPresentation = catalog.description(key)
		if description == null:
			continue
		var mark: int = Diagnostics.history().size()
		_main.replay.play(description)
		await process_frame
		_main.replay.request_skip()
		for frame: int in 600:
			if not _main.replay.playing:
				break
			await process_frame
		rows.append(
			{"event": key, "missing": _new_missing(mark), "finished": not _main.replay.playing}
		)
	return rows


## 六条主线路线（结局目录 routes 的键即主角槽）、退休、授爵（授爵主角按 DUKE_NATIONALITIES）。
func _walk_endings() -> Array:
	var rows: Array = []
	var catalog: Dictionary = _main.session.ctx.data.ending_sequences()
	var routes: Dictionary = catalog.get("routes", {})
	var keys: Array = routes.keys()
	keys.sort()
	for raw: Variant in keys:
		var key: String = str(raw)
		var param: int = key.to_int()
		var hero: int = param if param < EndingCutscenePlan.HERO_IMAGES else 0
		var state: GameState = _new_game(hero)
		var route: Array = routes[key]
		var history: Array = catalog.get("history", [])
		var lines: Array[Dictionary] = EndingFlow._original_lines(
			route, EndingFlow._names(state.person(hero))
		)
		lines.append_array(EndingFlow._original_lines(history))
		rows.append(await _play_ending("main:%s" % key, &"main", param, hero, lines))
	var career: GameState = _new_game(0)
	var retired: Array[Dictionary] = EndingFlow._career_lines(
		_main.session.ctx, career, CAREER_RETIRED
	)
	rows.append(await _play_ending("career:retired", &"career", CAREER_RETIRED, 0, retired))
	for raw: Variant in EndingFlow.DUKE_NATIONALITIES.keys():
		var hero: int = raw
		var state: GameState = _new_game(hero)
		var extra: Array = catalog.get("extra_175d", [])
		var lines: Array[Dictionary] = EndingFlow._original_lines(
			extra, EndingFlow._names(state.person(hero))
		)
		lines.append_array(EndingFlow._career_lines(_main.session.ctx, state, CAREER_DUKE))
		rows.append(
			await _play_ending("career:duke:%d" % hero, &"career", CAREER_DUKE, hero, lines)
		)
	return rows


func _new_game(hero: int) -> GameState:
	var data: GameData = GameData.load_from(_main.content_directory)
	var session: GameSession = GameSession.new(
		data, AutoConfirm.new([], func(_m: String) -> void: pass), EventBus.new()
	)
	var state: GameState = GameState.new_game(data, hero)
	session.adopt(state)
	_retire(_main.session)
	_main.session = session
	return state


## 进结局舞台并快放：auto_advance 不等确认、fast_forward 跳过停顿，每段的插图与人物照常解析。
func _play_ending(
	label: String, kind: StringName, param: int, hero: int, lines: Array[Dictionary]
) -> Dictionary:
	var mark: int = Diagnostics.history().size()
	_main.switch_stage(GameFlow.Phase.ENDING)
	var view: EndingView = _main.stage.get_node_or_null("View") as EndingView
	if view == null:
		return {"ending": label, "missing": [], "error": "结局舞台不是 EndingView"}
	view.auto_advance = true
	view.fast_forward = true
	var spec: Dictionary = {"kind": kind, "param": param, "hero": hero, "lines": lines}
	var completed: bool = await view.play(spec)
	await process_frame
	return {
		"ending": label,
		"missing": _new_missing(mark),
		"completed": completed,
		"timeline": view.timeline.duplicate()
	}


## mark 之后新出现的 art.strict_missing；同一 ID 在整次走查里只记首次。
func _new_missing(mark: int) -> Array:
	var result: Array = []
	var history: Array[Dictionary] = Diagnostics.history()
	for index: int in range(mark, history.size()):
		var entry: Dictionary = history[index]
		if entry["code"] != STRICT_CODE:
			continue
		var data: Dictionary = entry["data"]
		var id: String = str(data.get("id", ""))
		if _seen.has(id):
			continue
		_seen[id] = true
		result.append({"id": id, "reason": str(data.get("reason", ""))})
	return result
