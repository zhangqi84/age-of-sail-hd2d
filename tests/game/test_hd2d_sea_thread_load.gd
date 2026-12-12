# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# M7-6 / #567：Godot 4.7.2 在工作线程里 ResourceLoader.load 一个不在缓存里的资源，每次漏一个引擎内部 RefCounted
# （退出时 --verbose 列为 RefCounted、引用计数 0）；主线程发起 load_threaded_request 不漏。海上地形因此改由主线程
# 发起区块文件、shared.res 与树模型的载入，后台任务只拼节点。这里留两条：主线程发起的载入放掉后不留对象，
# 以及海上视图反复进出对象数不增长。引擎缺陷本身的对照不放在 GUT 里：它漏的对象会留到退出，让 GUT 以
# “ObjectDB instances were leaked” 退 1（10-26 全量分片 5）；复现步骤见 #567 与 docs/release/perf.md。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
const TREE: String = "res://content/art/hd2d/sea/chunks/trees/boreal_conifer2.res"
const ROUNDS: int = 4
## 载入对照的轮数（前两轮不计）
const LOAD_ROUNDS: int = 5
const READY_WAIT_S: float = 20.0
## 对象数连续这么多帧不变才算稳住；最多等 SETTLE_MAX_FRAMES 帧
const STABLE_FRAMES: int = 10
const SETTLE_MAX_FRAMES: int = 240


func objects() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_COUNT))


## 等对象数稳住（连续 STABLE_FRAMES 帧不变）。对象数是整个进程的：同一分片里前面用例 queue_free、
## 后台任务收尾的对象会晚几帧才释放，落在本用例的测量里就是一次 −1（线 4 全量 m708cfull 读到 [-1, 0, 0]）。
func settle_objects() -> void:
	var last: int = objects()
	var same: int = 0
	for frame: int in SETTLE_MAX_FRAMES:
		await wait_process_frames(1)
		var now: int = objects()
		same = same + 1 if now == last else 0
		last = now
		if same >= STABLE_FRAMES:
			return


## 泄漏是逐轮增长；别处残留的对象恰在测量中释放只会让某轮变少。所以只要求每轮都不增长。
func assert_no_growth(deltas: Array[int], message: String) -> void:
	var grown: Array = deltas.filter(func(delta: int) -> bool: return delta > 0)
	assert_true(grown.is_empty(), "%s：各轮增量 %s" % [message, deltas])


## 每轮载入后放掉，返回第 3 轮起各轮的对象数增量：前两轮含首次载入时引擎建的常驻对象（Windows 服务器上
## 主线程一路第二轮还多 1 个），不计。
func load_deltas() -> Array[int]:
	await settle_objects()
	var counts: Array[int] = []
	for round: int in LOAD_ROUNDS:
		assert_eq(
			ResourceLoader.load_threaded_request(TREE, "", false, ResourceLoader.CACHE_MODE_REUSE),
			OK
		)
		assert_not_null(ResourceLoader.load_threaded_get(TREE))
		await settle_objects()
		counts.append(objects())
	var deltas: Array[int] = []
	for index: int in range(2, counts.size()):
		deltas.append(counts[index] - counts[index - 1])
	return deltas


func test_main_thread_request_leaves_nothing() -> void:
	var main: Array[int] = await load_deltas()
	assert_no_growth(main, "主线程发起的线程载入，放掉后对象数回落")


func test_sea_view_enter_leave_does_not_grow_objects() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var art: ArtResolver = ArtResolver.new()
	await settle_objects()
	var counts: Array[int] = []
	var streamed: bool = false
	for round: int in ROUNDS:
		var stage: Node3D = HD2D_SEA.instantiate()
		add_child(stage)
		var view: Hd2dSeaView = stage.get_node("View")
		view.configure(session, art, 1000.0)
		view.enter(session.ctx.state)
		streamed = view.ground.is_streaming()
		# 逐帧轮询而不用 wait_for_signal：后者会让 GUT 监听视图的信号，视图在本测试里就释放，测试结束时
		# GUT 清理监听（signal_watcher.clear → is_not_freed）卡住、占满一个核（10-26 服务器与本机都复现）。
		var deadline: int = Time.get_ticks_msec() + int(READY_WAIT_S * 1000.0)
		while streamed and not view.presented and Time.get_ticks_msec() < deadline:
			await wait_process_frames(1)
		assert_true(not streamed or view.presented, "第 %d 轮：区块载好、遮罩揭开" % round)
		view.leave()
		remove_child(stage)
		stage.free()
		await settle_objects()
		counts.append(objects())
	if not streamed:
		pending("没有正式区块数据，不测区块载入")
		return
	var deltas: Array[int] = []
	for index: int in range(1, counts.size()):
		deltas.append(counts[index] - counts[index - 1])
	gut.p("NK2_SEA_ENTER_LEAVE objects=%s deltas=%s" % [counts, deltas])
	assert_no_growth(deltas, "进出海上视图 %d 次，对象数不增长（#567）" % ROUNDS)
