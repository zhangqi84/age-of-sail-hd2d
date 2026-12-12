# P0 界面可达性走查的共用底座：HD 皮肤、发布特性（art_release）下用真实内容实例化 main.tscn，
# 生产启动流程由脚本交互停在标题后退出，再用 main 的真实交互自建会话，供走查器驱动。
# 需要真实内容：服务器 rgut 设 NEWKOUKAI2_DATA；没有时 main 为空，用例记待定。
class_name UiWalkTest
extends GutTest

const NAME_TEXT: String = "测试"
## unwind_flows 释放输入后等的帧数：挂起的流程逐层返回，每层一般一帧。
const UNWIND_FRAMES: int = 10

var main: GameMain
var session: GameSession
var data: GameData
var _walk_probes: Array[Callable] = []
var _walk_mark: int = 0


func before_each() -> void:
	main = null
	# C2：整个走查在发布特性下跑（要赶在 main 实例化之前），用例后核对缺图再还原。
	_walk_probes = HdReleaseTest.use_release()
	_walk_mark = Diagnostics.history().size()
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		return
	main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	main.content_directory = directory
	data = GameData.load_from(directory)
	main.injected_data = data
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(_message: String) -> void: pass
	)
	add_child(main)
	for frame: int in 6:
		await get_tree().process_frame
	get_window().size = Vector2i(1920, 1080)
	place_window()
	# 事件接到 main（与生产 boot 相同），战斗视图、音乐、设施名签才收得到。
	var events: EventBus = EventBus.new()
	events.emitted.connect(main._event)
	session = GameSession.new(data, main.interaction, events)
	# RC-475：单挑规则与生产 boot 走同一入口（GameMain._duel_rules，默认甲板读招）；之前用会话默认值，走查一直在打已退役的暗牌交锋。
	# 要在 adopt 之前定：adopt 重建服务时把它交给 CombatService。新手引导另有用例，这里保持会话默认（不进教学）。
	session.duel_rules = GameMain._duel_rules(OS.get_cmdline_user_args())
	session.adopt(GameState.new_game(data, 0))
	# 按新游戏流程选第一位主角并提交，开局状态与真实游戏一致（旗舰有船长、在母港）。
	var hero: Dictionary = data.selectable_heroes()[0]
	var hero_id: int = hero["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	session.supports_quit = true
	session.music_can_toggle = func() -> bool: return true
	session.save_store = SaveStore.new(MemorySaveBackend.new(), data, EventBus.new())
	main.session = session
	main.presentation.attach_session(session)
	# 同生产 boot：战斗/单挑宿主也接这份会话（否则单挑视图读到的是标题会话，港口为 -1，剧情单挑只搭甲板）。
	main.combat_host.configure(session, main.interaction, main.ui, ArtResolver.new(directory))
	session.ctx.state.player.money = 50000
	await get_tree().process_frame


func after_each() -> void:
	# 没有真实内容的用例记待定，不追加断言；释放后的实例不好再与 null 比，先记下。
	var walked: bool = is_instance_valid(main)
	if is_instance_valid(main):
		await unwind_flows()
		main.ui.release_for_quit()
		main.text_box.release_for_quit()
		main.queue_free()
		await get_tree().process_frame
	if walked:
		HdReleaseTest.check_strict_missing(self, _walk_mark)
	HdReleaseTest.restore_release(_walk_probes)


## 收尾前展开用例里挂起的流程（11-12 主导定，统一放在底座）：用例常自己起 SeaPhaseFlow、run_walk、设施流程等，
## 不经 GameMain 的流程循环，结束时协程停在已释放视图或界面的信号上，连带整个会话泄漏到进程退出，
## 退出析构时偶发 abort（recursive_mutex lock failed，GUT 退出码 -6）。这里走生产关机：先 prepare_shutdown，
## 再放弃上下文、反复释放各处输入等待几帧，让协程按“读档/退出”分支走完；旧上下文的 state 已清空，改不到状态。
func unwind_flows() -> void:
	await main.prepare_shutdown()
	if is_instance_valid(main.session) and main.session.phase != GameFlow.Phase.QUIT:
		main.session.abandon_for_quit()
	for frame: int in UNWIND_FRAMES:
		main.shutdown._release_inputs()
		await get_tree().process_frame


## 带窗口跑时把窗口挪到 NK2_TEST_WINDOW_POS（"x,y"，屏幕像素）：游戏启动时按窗口偏好摆窗口，命令行
## --position 会被摆回原处，GUT 又不认 --keep-window；这里在游戏摆完之后再挪一次。只给本机带窗口验证用，
## 避开用户光标；无头或没设时不动。
func place_window() -> void:
	var raw: String = OS.get_environment("NK2_TEST_WINDOW_POS")
	if raw.is_empty() or DisplayServer.get_name() == "headless":
		return
	var parts: PackedStringArray = raw.split(",")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		push_warning("NK2_TEST_WINDOW_POS 应为 x,y：%s" % raw)
		return
	DisplayServer.window_set_position(Vector2i(parts[0].to_int(), parts[1].to_int()))
	print(
		(
			"NK2_TEST_WINDOW 位置=%s 大小=%s"
			% [DisplayServer.window_get_position(), DisplayServer.window_get_size()]
		)
	)


## 没有真实内容时记待定并返回假。
func ready_to_walk() -> bool:
	if main == null:
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return false
	return true


func report(walker: UiWalker, device: StringName, ended: bool, note: String = "") -> void:
	for line: String in walker.issues:
		gut.p(line)
	if not note.is_empty():
		gut.p("%s %s" % [device, note])
	assert_true(ended, "%s 流程正常结束" % device)
	assert_eq(walker.issues, [] as Array[String], "%s 走查无问题" % device)
