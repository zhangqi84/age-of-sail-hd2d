# HD-2D 海上视图的地形与海面区块管理：按焦点在后台线程预载相邻区块、越过块边时切换显示、东西向环绕时整块平移、
# 树扇区按焦点半径上传或释放。不依赖 WorldService 与任何全局变量；只认世界格绝对坐标（1 格 = cell_meters 个单位，
# 目前只支持 1），+x 东、+z 南，x 超出 0–2160 时按东西向环绕取模。
#
# 用法（正式视图与航行 demo 相同）：
#   var t := Hd2dSeaTerrain.new()
#   add_child(t)
#   t.configure({"tier": 2, "focus": Vector2i(x, y)}, Hd2dSeaChunkSource.new(根目录))
#   每帧 t.set_focus_point(船的世界格坐标)、t.set_heading(航向单位向量)
#   等 t.is_ready_at(格) 为真再撤掉载入遮罩（或连 chunk_ready 信号）
# 海面材质的每帧参数（浪、航迹、天气）由 Hd2dSeaSurface 经 water_materials() 设置。
class_name Hd2dSeaTerrain
extends Node3D

signal chunk_ready(chunk: Vector2i)

## 一块载入超过这么久（毫秒）仍没完成，就当卡住：丢开那个后台任务（完成后再释放），重新排队载入
const LOAD_STALL_MS: int = 8000
## 读不到或读坏（拼节点返回空）时最多重试几次，之后才记为缺块
const LOAD_RETRIES: int = 2
## 已载入的邻块在预载排序里的加分：大过相邻方位之间的分差（约 0.5），航向真的掉头才换块
const KEEP_BONUS: float = 0.6
## 显示中的区块四边有 40 格边距：点离它的边至少这么多格（镜头半宽约 17 格再留余量）就算画得出来
const READY_MARGIN: float = 24.0

## 真正派到后台的渲染资源构建数（见 _dispatch_build；无头时应保持 0）。
static var threaded_builds: int = 0

var source: Hd2dSeaChunkSource = null
var shared: Hd2dSeaShared = null
var tier: int = Hd2dSeaQuality.HIGH
var focus: Vector2 = Vector2.ZERO
var heading: Vector2 = Vector2(1, 0)
## 当前镜头可视半宽（格）：拉远缩放时同步扩大接缝并排与预载半径（不超过 40 格区块边距）。
var view_half_width: float = READY_MARGIN:
	set(value):
		view_half_width = clampf(value, READY_MARGIN, 39.0)
## 本帧做过的重活（挂载、切换、卸载），供性能统计打印
var last_event: String = ""
## 已释放全部区块、暂停载入（海战、单挑叠层盖住海上舞台时）；resume() 后按焦点重新载入。
var suspended: bool = false
## Vector2i → {"state": "loading"/"ready"/"missing", "task": int,
## "node": Hd2dSeaChunk, "place": float, "res": 区块文件, "trees": 待取回的树模型名}。
## 载入分两段：主线程 load_threaded_request 区块文件与它用到的树模型（task 为 −1），都取回后才派后台任务拼节点。
## 不在工作线程里 ResourceLoader.load：Godot 4.7.2 每载一次漏一个引擎内部对象（#567，见 Hd2dSeaShared）。
## 无头（GUT、空渲染器）时改在主线程同步载：空渲染器的着色器、网格 RID 表不是线程安全的，引擎载入线程建资源时
## 与主线程的渲染调用相撞（Windows 服务器 GUT 报 Initializing already initialized RID）；城市搭建同理（Hd2dCityBuildJob）。
## 正式渲染器（Windows、macOS 的 Forward+，都是 RenderingDevice 后端）的着色器与网格存储用线程安全的 RID 表，
## 引擎的 load_threaded_request 本就是为这种用法设计的；旧版在后台任务里拼区块网格、长跑也一直在正式渲染器下进行。
var _chunks: Dictionary = {}
var _cur: Vector2i = Vector2i(-1, -1)
var _mutex: Mutex = Mutex.new()
var _shared_task: int = -1
## shared.res 已由主线程发起载入、还没取回
var _shared_requested: bool = false
var _tree_task: int = -1
var _tree_job: Dictionary = {}  # {"chunk": Vector2i, "sector": Vector2i, "bufs": Array}
var _tree_t: float = 0.0
## 判为卡住而丢开的载入任务（{"task", "node"}）：完成后在主线程释放它拼出的节点
var _stale: Array[Dictionary] = []
## Vector2i → 本轮已失败（读不到、卡住）的次数；resume() 时清零
var _failures: Dictionary = {}


## desc 可带 "tier"（画质档位，缺省高档）与 "focus"（起点世界格）。cell_meters 预留，目前只支持 1。
func configure(desc: Dictionary, src: Hd2dSeaChunkSource, cell_meters: float = 1.0) -> void:
	LoadingPulse.beat()
	assert(is_equal_approx(cell_meters, 1.0), "Hd2dSeaTerrain 目前只支持 1 格 = 1 单位")
	source = src
	var wanted: int = desc.get("tier", Hd2dSeaQuality.HIGH)
	tier = Hd2dSeaQuality.clamp_tier(wanted)
	var f: Vector2i = desc.get("focus", Vector2i.ZERO)
	focus = Vector2(f) + Vector2(0.5, 0.5)
	shared = Hd2dSeaShared.new(source)
	if _sync_loads():
		var res: Resource = ResourceLoader.load(
			source.shared_path(), "", ResourceLoader.CACHE_MODE_REUSE
		)
		if shared.load_all(res):
			Hd2dSeaShared.remember(shared)
		return
	_shared_requested = (
		ResourceLoader.load_threaded_request(
			source.shared_path(), "", false, ResourceLoader.CACHE_MODE_REUSE
		)
		== OK
	)
	if not _shared_requested:
		_shared_task = _dispatch_build(shared.load_all)


## 无头时在主线程同步载入（见 _chunks 的说明）。
static func _sync_loads() -> bool:
	return DisplayServer.get_name() == "headless"


## 派建渲染资源（贴图、材质、网格）的后台任务。无头时空渲染器的 RID 表不是线程安全的：后台建资源与主线程每帧的
## 相机、曝光、水面调用相撞会踩坏堆（GUT 偶发 signal 11，崩溃点随机落在 hd2d_sea_view._process 一带，
## 2026-11-08～11 共 10 份），所以无头时就地在主线程跑完，再派一个空任务占住任务号，_poll 的状态机不变。
## threaded_builds 记真正派到后台的构建数（测试据此断言无头时为 0）。
func _dispatch_build(job: Callable) -> int:
	if _sync_loads():
		job.call()
		return WorkerThreadPool.add_task(_built)
	threaded_builds += 1
	return WorkerThreadPool.add_task(job)


static func _built() -> void:
	pass


## 取回 shared.res（还在载时阻塞），交给后台任务建共用贴图与网格。
func _take_shared() -> void:
	_shared_requested = false
	var res: Resource = ResourceLoader.load_threaded_get(source.shared_path())
	_shared_task = _dispatch_build(shared.load_all.bind(res))


func set_focus(cell: Vector2i) -> void:
	set_focus_point(Vector2(cell) + Vector2(0.5, 0.5))


func set_focus_point(p: Vector2) -> void:
	focus = p


func set_heading(dir: Vector2) -> void:
	if dir.length_squared() > 1e-6:
		heading = dir.normalized()


## 换档（设置菜单里改画质时）：网格、材质参数立即换；树按新的抽稀比例在主线程同步重新解码焦点附近的扇区（约 0.1–0.3 秒）。
## 低档与中、高档之间切换时贴图分辨率不同，整批重载区块
func set_tier(t: int) -> void:
	t = Hd2dSeaQuality.clamp_tier(t)
	if t == tier:
		return
	tier = t
	_join_tree("海上树（换档）")
	# 贴图分辨率随档位变（低档减半）时整批重载：卸掉全部区块，按焦点重新载入（约半秒，视图按 is_ready_at 盖载入遮罩）
	var reload: bool = false
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "ready" and _chunk(k).tex_half != Hd2dSeaQuality.TEX_HALF[tier]:
			reload = true
	if reload:
		wait_idle()
		for k: Vector2i in _chunks.keys():
			if _chunks[k]["state"] == "ready":
				_chunk(k).queue_free()
		_chunks.clear()
		_cur = Vector2i(-1, -1)
		last_event += "换档重载 "
		return
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "ready":
			var c: Hd2dSeaChunk = _chunks[k]["node"]
			c.set_tier(tier)
			if c.visible:
				c.upload_trees_near(focus)


## 释放全部区块（贴图、网格、树）并暂停载入：海战、单挑叠层整屏盖住海上舞台时调用，省下区块贴图显存
## （1080p 高档约 271 MiB）。共享网格与材质（Hd2dSeaShared）保留，重新载入时不用再建。
func suspend() -> void:
	if suspended:
		return
	suspended = true
	wait_idle()
	for k: Vector2i in _chunks.keys():
		if _chunks[k]["state"] == "ready":
			_chunk(k).queue_free()
	_chunks.clear()
	_cur = Vector2i(-1, -1)
	last_event += "释放全部区块 "


## 恢复载入：下一帧起按焦点重新载入区块（视图按 is_ready_at 盖载入遮罩）。
func resume() -> void:
	suspended = false
	_failures.clear()


func loaded_chunks() -> int:
	var n: int = 0
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "ready":
			n += 1
	return n


## 该格画得出来（镜头可以放过去、不用盖载入遮罩）：所在区块已载好并在显示，或者显示中的区块（含四边边距）
## 离该格的边还有 READY_MARGIN 格。RC-078：旗舰格在块边上一格时（如 y = 404，下一行从 405 起），焦点取的是
## 船 2×2 占地的中心、已换到下一块，原来只认旗舰格所在的块（已隐藏）就一直盖着遮罩，航行中整屏深蓝 20 秒。
func is_ready_at(cell: Vector2i) -> bool:
	var k: Vector2i = Hd2dSeaChunkSource.chunk_of(Vector2(cell))
	var p: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	if _chunks.has(k) and _chunks[k]["state"] == "ready" and _chunk(k).visible:
		if _seam_covered(k, p):
			return true
		if seam_partner(k, p, view_half_width).x >= 0:
			return false
	for c: Hd2dSeaChunk in visible_chunks():
		if not _seam_covered(c.chunk, p):
			continue
		var inner: Rect2 = c.rect.grow(-view_half_width)
		for shift: float in [0.0, Hd2dSeaChunkSource.WORLD_W, -Hd2dSeaChunkSource.WORLD_W]:
			if inner.has_point(p + Vector2(shift, 0.0)):
				return true
	return false


## RC-145：第 0 列、第 8 列在大西洋接缝一侧没有边距，点离接缝不到 READY_MARGIN 格时，接缝另一侧的同行区块也要
## 在显示，否则镜头露出区块外的背景（浅青色）。那一块缺文件或已判缺块时不等它。
func _seam_covered(k: Vector2i, p: Vector2) -> bool:
	var partner: Vector2i = seam_partner(k, p, view_half_width)
	if partner.x < 0 or (source != null and not source.has(partner)):
		return true
	if not _chunks.has(partner):
		return false
	var state: String = _chunks[partner]["state"]
	return state == "missing" or (state == "ready" and _chunk(partner).visible)


## 点 p（世界格）离区块 k 的大西洋接缝一侧不到 margin 格时，返回接缝另一侧的同行区块，否则 (-1, -1)。
static func seam_partner(k: Vector2i, p: Vector2, margin: float = READY_MARGIN) -> Vector2i:
	var local: float = posmod(p.x, Hd2dSeaChunkSource.WORLD_W) - k.x * Hd2dSeaChunkSource.CHUNK_W
	if k.x == 0 and local < margin:
		return Vector2i(Hd2dSeaChunkSource.COLS - 1, k.y)
	if k.x == Hd2dSeaChunkSource.COLS - 1 and local > Hd2dSeaChunkSource.CHUNK_W - margin:
		return Vector2i(0, k.y)
	return Vector2i(-1, -1)


## 载入遮罩超时的退路（RC-078）：焦点所在块没载好时，改显示离焦点最近的已载区块；返回块号，没有为空串。
func show_nearest() -> String:
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: float = INF
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] != "ready":
			continue
		var d: float = _chunk(k).core.get_center().distance_to(focus)
		if d < best_d:
			best_d = d
			best = k
	if best_d == INF:
		return ""
	if best != _cur:
		_show(best)
	return str(best)


## 各区块的状态（日志用）：块号:状态[:显示]，加上当前块与焦点。
func describe() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for k: Vector2i in _chunks:
		var state: String = _chunks[k]["state"]
		if state == "ready" and _chunk(k).visible:
			state += ":shown"
		parts.append("%s:%s" % [k, state])
	return "cur=%s focus=%s %s" % [_cur, focus.floor(), " ".join(parts)]


## 焦点所在、正在显示的区块号（还没有载好任何块时为 (-1, -1)）
func current_chunk() -> Vector2i:
	return _cur


## 已载入的区块节点（没载好或没有时为 null）；港口层等可以把自己的节点挂在区块下，随区块显示、隐藏、平移
func chunk_node(k: Vector2i) -> Hd2dSeaChunk:
	if _chunks.has(k) and _chunks[k]["state"] == "ready":
		return _chunks[k]["node"]
	return null


## 已载入区块占的显存估计（字节，见 Hd2dSeaChunk.vram_bytes）
func vram_bytes() -> int:
	var n: int = 0
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "ready":
			n += _chunk(k).vram_bytes()
	return n


## 正在显示的区块（当前块，以及在大西洋接缝处与它并排的那一块）
func visible_chunks() -> Array[Hd2dSeaChunk]:
	var out: Array[Hd2dSeaChunk] = []
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "ready" and _chunk(k).visible:
			out.append(_chunks[k]["node"])
	return out


## 世界格坐标 point 处的离岸距离（格，0–6）：取含它的显示中区块；都不含时当外海 6
func shore_distance(point: Vector2) -> float:
	for c: Hd2dSeaChunk in visible_chunks():
		if c.rect.has_point(point):
			return c.shore_distance(point)
	return 6.0


## 所有已载入区块的海面材质（显示中的在前）：Hd2dSeaSurface 每帧给它们设浪与航迹
func water_materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for c: Hd2dSeaChunk in visible_chunks():
		out.append(c.water_mat)
	return out


func all_water_materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "ready":
			out.append(_chunk(k).water_mat)
	return out


## 当前显示的区块里，镜头不会露出区块外的焦点范围（margin 为镜头半宽、半高，格）
func safe_rect(margin: Vector2) -> Rect2:
	if not _chunks.has(_cur) or _chunks[_cur]["state"] != "ready":
		return Rect2()
	var r: Rect2 = _chunk(_cur).rect
	return r.grow_individual(-margin.x, -margin.y, -margin.x, -margin.y * 0.8)


func _exit_tree() -> void:
	wait_idle()


## 等后台任务结束（退出、切场景、整批重载前调用）；还没挂上场景树的区块直接释放
func wait_idle() -> void:
	if _shared_requested:
		_take_shared()
	if _shared_task >= 0:
		Hd2dTaskWait.join(_shared_task, "海上共用资源", Callable(), [shared])
		_shared_task = -1
	for k: Vector2i in _chunks.keys():
		if _chunks[k]["state"] == "loading":
			if _task_of(_entry(k)) < 0:
				_abandon_request(k, _entry(k))
			else:
				_stale.append(_entry(k))
			_chunks.erase(k)
	for info: Dictionary in _stale:
		# RC-409：边等边替后台任务处理渲染命令，不死等；超时就放手，它拼出的节点等任务结束后再释放。
		Hd2dTaskWait.join(
			_task_of(info), "海上区块", Hd2dSeaTerrain._free_late.bind(info, _mutex), [shared]
		)
	_stale.clear()
	_join_tree("海上树")


func _process(delta: float) -> void:
	# 逐帧日志打开时记本帧地形耗时合计（RC-411 慢帧明细）；关着时 begin 返回 0，lap 不记
	var t0: int = FrameLog.begin()
	_step(delta)
	FrameLog.lap(&"sea_terrain", t0)


func _step(delta: float) -> void:
	last_event = ""
	if suspended:
		return
	if _shared_requested:
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(
			source.shared_path()
		)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_take_shared()
	if _shared_task >= 0:
		if not WorkerThreadPool.is_task_completed(_shared_task):
			return
		WorkerThreadPool.wait_for_task_completion(_shared_task)
		_shared_task = -1
		Hd2dSeaShared.remember(shared)
	_poll()
	_schedule()
	_tree_t -= delta
	if _tree_t <= 0.0:
		_tree_t = 0.25
		_trees_step()


func _place_for(k: Vector2i) -> float:
	# 区块左上角的摆放位置：取离焦点最近的那一份（东西向环绕）
	var x0: float = k.x * Hd2dSeaChunkSource.CHUNK_W
	var n: float = round(
		(focus.x - (x0 + Hd2dSeaChunkSource.CHUNK_W / 2.0)) / Hd2dSeaChunkSource.WORLD_W
	)
	return x0 + n * Hd2dSeaChunkSource.WORLD_W


func _request(k: Vector2i) -> void:
	if not source.has(k):
		_chunks[k] = {"state": "missing"}
		push_warning("缺少海上区块 %s" % source.path(k))
		return
	# 字典的键要在派任务前全部建好：后台线程写 "node" 的同时主线程若插入新键（原来先派任务再插 "task"），
	# 字典扩容会弄坏存下的任务号（is_task_completed 报 Invalid Task ID，这块永远“载入中”，遮罩不揭）
	var place: float = _place_for(k)
	var none: Array[String] = []
	var info: Dictionary = {
		"state": "loading",
		"node": null,
		"place": place,
		"t0": Time.get_ticks_msec(),
		"task": -1,
		"res": null,
		"trees": none
	}
	_chunks[k] = info
	var path: String = source.path(k)
	if _sync_loads():
		var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
		if res == null:
			_chunks.erase(k)
			_note_failure(k, "读不到或格式不符")
			return
		info["res"] = res
		shared.load_trees(res)
		return
	if ResourceLoader.load_threaded_request(path, "", false, ResourceLoader.CACHE_MODE_REUSE) != OK:
		_chunks.erase(k)
		_note_failure(k, "发起载入失败")


## 主线程：区块文件取回后再发起它的树模型，全部取回才派后台任务拼节点。
func _advance_request(k: Vector2i, info: Dictionary) -> void:
	if info["res"] == null:
		var path: String = source.path(k)
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		var res: Resource = ResourceLoader.load_threaded_get(path)
		if res == null:
			_chunks.erase(k)
			_note_failure(k, "读不到或格式不符")
			return
		info["res"] = res
		info["trees"] = shared.request_trees(res)
	var trees: Array[String] = info["trees"]
	for tree_name: String in trees.duplicate():
		if shared.collect_tree(tree_name):
			trees.erase(tree_name)
	if not trees.is_empty():
		return
	var place: float = info["place"]
	var loaded: Resource = info["res"]
	info["t0"] = Time.get_ticks_msec()
	var job: Callable = Hd2dSeaTerrain._load_job.bind(
		shared, _mutex, source.path(k), info, loaded, place, focus, tier
	)
	var task: int = _dispatch_build(job)
	_mutex.lock()
	info["task"] = task
	_mutex.unlock()


## 还没派后台任务就撤（退出、暂停、换档重载）：把发起了的载入取回丢掉，不留在引擎的载入表里。
func _abandon_request(k: Vector2i, info: Dictionary) -> void:
	if info["res"] == null:
		var path: String = source.path(k)
		if (
			ResourceLoader.load_threaded_get_status(path)
			!= ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		):
			ResourceLoader.load_threaded_get(path)
	var trees: Array[String] = info["trees"]
	for tree_name: String in trees:
		shared.collect_tree(tree_name, true)
	info["res"] = null


## 后台线程：按主线程载好的区块文件拼节点（place 为核心块左上角的摆放位置）。info 只写已有的 "node" 键，并且加锁。
## 静态、只用绑定进来的参数（RC-409）：等待超时放手后地形节点可能先释放，任务晚结束时不能再碰它。
static func _load_job(
	common: Hd2dSeaShared,
	lock: Mutex,
	path: String,
	info: Dictionary,
	res: Resource,
	place: float,
	f: Vector2,
	t: int
) -> void:
	var c: Hd2dSeaChunk = Hd2dSeaChunk.build_at_core(common, res, path, place, f, t)
	lock.lock()
	info["node"] = c
	lock.unlock()


func _poll() -> void:
	for info: Dictionary in _stale.duplicate():
		if WorkerThreadPool.is_task_completed(_task_of(info)):
			WorkerThreadPool.wait_for_task_completion(_task_of(info))
			_free_loaded(info)
			_stale.erase(info)
	var now: int = Time.get_ticks_msec()
	for k: Vector2i in _chunks.keys():
		var info: Dictionary = _chunks[k]
		if info["state"] != "loading":
			continue
		if _task_of(info) < 0:
			_advance_request(k, info)
			continue
		if not WorkerThreadPool.is_task_completed(_task_of(info)):
			var started: int = info["t0"]
			if now - started > LOAD_STALL_MS:
				# 卡住：任务没法取消，先丢开（完成后释放），本块从登记里去掉，下一帧按焦点重新排队
				_stale.append(info)
				_chunks.erase(k)
				_note_failure(k, "卡住 %d 毫秒" % (now - started))
			continue
		WorkerThreadPool.wait_for_task_completion(_task_of(info))
		# RC-369：拼好后仍留着区块文件的引用（只留当前块与刚预载的块，换块时放掉别的），开海战时同一块
		# 直接命中资源缓存，海战地形当场起算，不再等载入线程。
		info["held"] = info["res"]
		info["res"] = null
		if info["node"] == null:
			_chunks.erase(k)
			_note_failure(k, "读不到或格式不符")
			continue
		info["state"] = "ready"
		var c: Hd2dSeaChunk = info["node"]
		c.visible = false
		if c.tier != tier:
			c.set_tier(tier)
		var t0: int = Time.get_ticks_usec()
		add_child(c)  # 挂上场景树但不显示，换块时只切换显示
		last_event += "挂载块%s（%.1f 毫秒）" % [k, (Time.get_ticks_usec() - t0) / 1000.0]
		chunk_ready.emit(k)


## 需要留着的块：焦点所在块加预载的相邻块，排在前面的优先，不超过常驻块数。
func _wanted() -> Array[Vector2i]:
	# 预载：焦点离块边不到 PRELOAD 格就载那一侧的相邻块（含对角），航向前方的先载，一次只载一块
	var cw: float = Hd2dSeaChunkSource.CHUNK_W
	var ch: float = Hd2dSeaChunkSource.CHUNK_H
	var tt: Vector2i = Hd2dSeaChunkSource.chunk_of(focus)
	var lx: float = posmod(focus.x, Hd2dSeaChunkSource.WORLD_W) - tt.x * cw
	var ly: float = focus.y - tt.y * ch
	var pre: float = maxf(Hd2dSeaQuality.PRELOAD[tier], view_half_width + 4.0)
	var dxs: Array[int] = [0]
	var dys: Array[int] = [0]
	if lx < pre:
		dxs.append(-1)
	if lx > cw - pre:
		dxs.append(1)
	if ly < pre and tt.y > 0:
		dys.append(-1)
	if ly > ch - pre and tt.y < Hd2dSeaChunkSource.ROWS - 1:
		dys.append(1)
	var cand: Array = []
	for dx: int in dxs:
		for dy: int in dys:
			if dx != 0 or dy != 0:
				var score: float = (
					-(heading.x * dx + heading.y * dy) + (0.5 if dx != 0 and dy != 0 else 0.0)
				)
				# RC-145：接缝另一侧的同行块与当前块并排显示（接缝一侧没有边距），排在所有邻块之前，
				# 不让常驻块数把它挤掉（原来往南走时会先载下方两块，镜头露出接缝外的背景）
				if dy == 0 and (tt.x + dx < 0 or tt.x + dx >= Hd2dSeaChunkSource.COLS):
					score = -10.0
				var near: Vector2i = Vector2i(Hd2dSeaChunkSource.wrap_col(tt.x + dx), tt.y + dy)
				# 已载入的块优先留下：自动航行的航向在相邻方位间来回跳，否则排名靠后的两块不停互换重载
				if _chunks.has(near):
					score -= KEEP_BONUS
				cand.append([score, near])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var want: Array[Vector2i] = [tt]
	for c: Array in cand:
		want.append(c[1])
	return want.slice(0, Hd2dSeaQuality.RESIDENT[tier])


func _schedule() -> void:
	var tt: Vector2i = Hd2dSeaChunkSource.chunk_of(focus)
	var resident: int = Hd2dSeaQuality.RESIDENT[tier]
	var want: Array[Vector2i] = _wanted()
	var loading: bool = false
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "loading":
			loading = true
	for w: Vector2i in want:
		if not _chunks.has(w) and not loading:
			_request(w)
			loading = true
	# 东西向环绕：已载入的块按焦点重新摆放（只在块离焦点超过半个地球时才会真的挪动）
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "ready":
			_chunk(k).place_at_core(_place_for(k))
	# 换块：焦点进了另一块，那块载好了就切过去；没载好就先留在旧块（旧块四边有 40 格边距，镜头还看不到边）
	if tt != _cur and _chunks.has(tt) and _chunks[tt]["state"] == "ready":
		_show(tt)
	else:
		_update_visibility()
	# 淘汰：多于常驻块数时卸掉不在需要列表里、离焦点最远的块
	var ready: Array[Vector2i] = []
	for k: Vector2i in _chunks:
		if _chunks[k]["state"] == "ready":
			ready.append(k)
	if ready.size() > resident:
		var far: Vector2i = Vector2i(-1, -1)
		var fd: float = -1.0
		for k: Vector2i in ready:
			if want.has(k) or k == _cur:
				continue
			var d: float = _chunk(k).core.get_center().distance_to(focus)
			if d > fd:
				fd = d
				far = k
		if fd >= 0.0:
			_unload(far)


## 载入失败记一次：没超过重试次数就留空让 _schedule 重新排队，超过了记为缺块。都打 NK2 日志
func _note_failure(k: Vector2i, why: String) -> void:
	var n: int = _failures.get(k, 0) + 1
	_failures[k] = n
	if n <= LOAD_RETRIES:
		print("NK2_SEA_CHUNK_RETRY chunk=%s try=%d reason=%s" % [k, n, why])
		return
	_chunks[k] = {"state": "missing"}
	print("NK2_SEA_CHUNK_MISSING chunk=%s tries=%d reason=%s" % [k, n, why])
	push_warning("海上区块 %s 载入 %d 次失败（%s），按缺块处理" % [k, n, why])


## 释放后台任务拼出、还没挂上场景树的区块节点。静态：地形节点自己可能已经释放（超时放手后才结束的任务）。
static func _free_late(info: Dictionary, lock: Mutex) -> void:
	lock.lock()
	var n: Node = info["node"]
	info["node"] = null
	lock.unlock()
	if n != null and is_instance_valid(n):
		n.free()


func _free_loaded(info: Dictionary) -> void:
	_mutex.lock()
	var n: Node = info["node"]
	info["node"] = null
	_mutex.unlock()
	if n != null:
		n.free()


func _unload(k: Vector2i) -> void:
	if _tree_task >= 0 and _tree_job.get("chunk", Vector2i(-1, -1)) == k:
		_join_tree("海上树（卸块）")
		if not _chunks.has(k):
			return
	_chunk(k).queue_free()
	_chunks.erase(k)
	last_event += "卸载块%s " % k


func _show(k: Vector2i) -> void:
	last_event += "切换到块%s " % k
	_cur = k
	for other: Vector2i in _chunks:
		if other != k:
			var info: Dictionary = _chunks[other]
			info.erase("held")
	_update_visibility()


## 只显示当前块，以及大西洋接缝（第 0 列与第 8 列在接缝一侧没有边距）处与它并排的那一块，内容不重叠。
## RC-145：每帧都核一次。原来只在换块那一刻决定并排，接缝另一块晚一步载好就一直隐藏，接缝外露出背景（浅青色）。
func _update_visibility() -> void:
	if not _chunks.has(_cur) or _chunks[_cur]["state"] != "ready":
		return
	var c: Hd2dSeaChunk = _chunks[_cur]["node"]
	for o: Vector2i in _chunks:
		if _chunks[o]["state"] != "ready":
			continue
		var shown: bool = o == _cur
		if not shown and o.y == _cur.y:
			var r2: Rect2 = _chunk(o).rect
			shown = (
				absf(r2.end.x - c.rect.position.x) < 1.0 or absf(c.rect.end.x - r2.position.x) < 1.0
			)
		if _chunk(o).visible != shown:
			_chunk(o).visible = shown


func _trees_step() -> void:
	# 树扇区：一次在后台解码一个（焦点半径内最近的），解码完在主线程交给 MultiMesh；半径外的释放
	if _tree_task >= 0:
		if not WorkerThreadPool.is_task_completed(_tree_task):
			return
		WorkerThreadPool.wait_for_task_completion(_tree_task)
		_tree_task = -1
		var k: Vector2i = _tree_job["chunk"]
		if _chunks.has(k) and _chunks[k]["state"] == "ready":
			var sector: Vector2i = _tree_job["sector"]
			var bufs: Array[PackedFloat32Array] = _tree_job["bufs"]
			_chunk(k).apply_trees(sector, bufs)
		_tree_job = {}
	var order: Array = _chunks.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a == _cur and b != _cur)
	for k: Vector2i in order:
		if _chunks[k]["state"] != "ready":
			continue
		var c: Hd2dSeaChunk = _chunks[k]["node"]
		c.release_far_trees(focus)
		var want: Array[Vector2i] = c.tree_sectors_wanted(focus)
		if not want.is_empty():
			_tree_job = {"chunk": k, "sector": want[0], "bufs": []}
			_tree_task = WorkerThreadPool.add_task(
				Hd2dSeaTerrain._decode_job.bind(_mutex, c, want[0], _tree_job)
			)
			return


## 后台线程：解码一个树扇区。静态、只用绑定进来的参数（RC-409，同 _load_job）。
static func _decode_job(lock: Mutex, c: Hd2dSeaChunk, sk: Vector2i, job: Dictionary) -> void:
	var bufs: Array[PackedFloat32Array] = c.decode_trees(sk)
	lock.lock()
	job["bufs"] = bufs
	lock.unlock()


## 等树解码任务结束（RC-409：带泵、有上限）。超时放手时任务还在读它的区块节点：把那个区块从场景树上摘下来、
## 从登记里去掉，不随地形一起释放，等任务结束后再释放。
func _join_tree(what: String) -> void:
	if _tree_task < 0:
		return
	var task: int = _tree_task
	var k: Vector2i = _tree_job.get("chunk", Vector2i(-1, -1))
	_tree_task = -1
	_tree_job = {}
	if Hd2dTaskWait.join(task, what, Callable(), [shared]):
		return
	if not _chunks.has(k) or _chunks[k]["state"] != "ready":
		return
	var c: Hd2dSeaChunk = _chunk(k)
	_chunks.erase(k)
	if _cur == k:
		_cur = Vector2i(-1, -1)
	if c.get_parent() != null:
		c.get_parent().remove_child(c)
	Hd2dTaskWait.after_late(task, Hd2dSeaTerrain._free_node.bind(c))


static func _free_node(node: Node) -> void:
	if is_instance_valid(node):
		node.free()


## 已登记区块的节点（调用方先确认状态为 ready）
func _chunk(k: Vector2i) -> Hd2dSeaChunk:
	var node: Hd2dSeaChunk = _chunks[k]["node"]
	return node


func _task_of(info: Dictionary) -> int:
	var task: int = info["task"]
	return task


func _entry(k: Vector2i) -> Dictionary:
	var info: Dictionary = _chunks[k]
	return info
