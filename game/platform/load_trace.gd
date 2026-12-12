# RC-409：载入分阶段日志＋看门狗。发布包里“正在载入”卡死时没有转储可看，这里把主线程的阶段与后台搭建线程的
# 步骤逐条写进 user://logs/load_trace.log（每条立即落盘），另起一个看门狗线程：主线程超过 stall_ms 没有新的一帧，
# 就把“主线程最后阶段、后台线程最后一步、各停了多久”写出来（之后每 REPEAT_MS 再写一条，恢复时写 RESUMED）。
# 不改画面、不参与流程。锁只包住字符串赋值与写文件，持锁期间不调任何渲染或场景接口。
# RC-409（RC26 果阿再现）：STALL 行另写主线程在等哪把锁、各锁由谁持有多久（lock_wait/lock_got/lock_free，
# 现接美术解析器的锁）、main_art 距今多久、主线程是否正停在某个小段里（main_in，如载入底板补画一帧）。
# 注意：Windows 上拖动窗口标题栏等系统模态循环也会让主循环暂停，日志里会出现 STALL/RESUMED，属正常。
class_name LoadTrace
extends RefCounted

const PATH: String = "user://logs/load_trace.log"
const STALL_MS: int = 10000
const REPEAT_MS: int = 30000
## 日志超过这么大就在下次启动时挪成 .1 重新开始。
const MAX_BYTES: int = 262144
## 主线程多久没出新的一帧算停住（毫秒）；测试里调短。
static var stall_ms: int = STALL_MS
## 日志路径；测试里改到临时文件。
static var path: String = PATH
static var _file: FileAccess
static var _io: Mutex = Mutex.new()
static var _dog: Thread
static var _running: bool = false
static var _beat: int = 0
static var _main_stage: String = ""
static var _main_at: int = 0
static var _worker_step: String = ""
static var _worker_at: int = 0
## 正在跑的搭城任务号（-1 表示没有）；STALL 里据此写任务是否已结束。
static var _task: int = -1
## 主线程最近一次向美术解析器要的素材（取锁前记下）与记下的时刻。
static var _main_art: String = ""
static var _main_art_at: int = 0
## 主线程当前所在的小段（如 pulse.draw：载入底板补画一帧），空为不在任何小段；与记下的时刻。
static var _main_in: String = ""
static var _main_in_at: int = 0
## 后台搭建线程的线程号（step 时记下），STALL 里据此把锁的持有者写成 worker。
static var _worker_thread: int = 0
## 正在等锁的线程：线程号 → [锁名, 开始等的时刻]。
static var _waiting: Dictionary = {}
## 被持有的锁：锁名 → [持有线程号, 重入层数, 拿到的时刻]。
static var _held: Dictionary = {}


## 打开日志并启动看门狗（重复调用无效）；tree 给了就每帧记一次心跳，并在根节点离开时收尾。
static func start(tree: SceneTree = null) -> void:
	if _running:
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if FileAccess.file_exists(path):
		var old: FileAccess = FileAccess.open(path, FileAccess.READ)
		if old != null and old.get_length() > MAX_BYTES:
			old = null
			DirAccess.rename_absolute(path, path + ".1")
	_file = FileAccess.open(
		path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE
	)
	if _file == null:
		return
	_file.seek_end()
	_running = true
	_waiting.clear()
	_held.clear()
	_main_in = ""
	_beat = Time.get_ticks_msec()
	_write("START %s pid=%d" % [Time.get_datetime_string_from_system(), OS.get_process_id()])
	_dog = Thread.new()
	_dog.start(_watch)
	if tree != null and not tree.process_frame.is_connected(beat):
		tree.process_frame.connect(beat)
		tree.root.tree_exiting.connect(stop)


static func stop() -> void:
	if not _running:
		return
	_running = false
	_dog.wait_to_finish()
	_dog = null
	_write("STOP")
	# RC-485 审计：清 _file 与锁表时持 _io，避免仍在收尾的后台线程并发走 _write 撞上置空。
	_io.lock()
	_file = null
	_waiting.clear()
	_held.clear()
	_io.unlock()


static func running() -> bool:
	return _running


## 主线程每帧调一次。
static func beat() -> void:
	_beat = Time.get_ticks_msec()


## 主线程进入一个阶段。
static func stage(name: String) -> void:
	if not _running:
		return
	_io.lock()
	_main_stage = name
	_main_at = Time.get_ticks_msec()
	_io.unlock()
	_write("main %s" % name)


## 后台搭建线程走到一步（任何线程都可调）。
static func step(name: String) -> void:
	if not _running:
		return
	_io.lock()
	_worker_step = name
	_worker_at = Time.get_ticks_msec()
	_worker_thread = OS.get_thread_caller_id()
	_io.unlock()
	_write("work %s" % name)


## 搭城任务启动（task >= 0）或收尾（-1）。
static func task(id: int) -> void:
	_io.lock()
	_task = id
	_io.unlock()


## 主线程向美术解析器要素材前调（别的线程调用无效）。
static func art(id: StringName) -> void:
	if _running and OS.get_thread_caller_id() == OS.get_main_thread_id():
		_io.lock()
		_main_art = String(id)
		_main_art_at = Time.get_ticks_msec()
		_io.unlock()


## 主线程进入（name 非空）或离开（空串）一个小段；不写日志，只供 STALL 行显示主线程停在哪一段里。
static func main_in(name: String) -> void:
	if _running and OS.get_thread_caller_id() == OS.get_main_thread_id():
		_io.lock()
		_main_in = name
		_main_in_at = Time.get_ticks_msec()
		_io.unlock()


## 某线程开始等锁 name（取锁前调）。
static func lock_wait(name: String) -> void:
	if not _running:
		return
	_io.lock()
	_waiting[OS.get_thread_caller_id()] = [name, Time.get_ticks_msec()]
	_io.unlock()


## 某线程拿到锁 name（取锁后调）；可重入，同一线程再拿只加层数。
static func lock_got(name: String) -> void:
	if not _running:
		return
	var thread: int = OS.get_thread_caller_id()
	_io.lock()
	_waiting.erase(thread)
	var held: Array = _held.get(name, [])
	if not held.is_empty() and held[0] == thread:
		var depth: int = held[1]
		held[1] = depth + 1
	else:
		_held[name] = [thread, 1, Time.get_ticks_msec()]
	_io.unlock()


## 某线程放开锁 name（放锁前调）；层数归零才算放开。
static func lock_free(name: String) -> void:
	if not _running:
		return
	var thread: int = OS.get_thread_caller_id()
	_io.lock()
	var held: Array = _held.get(name, [])
	if not held.is_empty() and held[0] == thread:
		var depth: int = held[1]
		held[1] = depth - 1
		if depth <= 1:
			_held.erase(name)
	_io.unlock()


## 线程号的读法：主线程写 main，后台搭建线程写 worker，其余写 t<号>。调用方须已持 _io。
static func _who(thread: int) -> String:
	if thread == OS.get_main_thread_id():
		return "main"
	if thread == _worker_thread:
		return "worker"
	return "t%d" % thread


## 主线程在等的锁与各锁持有者（STALL 行尾）。调用方须已持 _io。
static func _locks_text(now: int) -> String:
	var waits: String = "-"
	var main_wait: Array = _waiting.get(OS.get_main_thread_id(), [])
	if not main_wait.is_empty():
		var since: int = main_wait[1]
		waits = "%s(%dms)" % [main_wait[0], now - since]
	var owners: PackedStringArray = []
	var names: Array = _held.keys()
	names.sort()
	for name: Variant in names:
		var held: Array = _held[name]
		var owner: int = held[0]
		var got: int = held[2]
		owners.append("%s:%s(%dms)" % [name, _who(owner), now - got])
	var others: PackedStringArray = []
	for thread: int in _waiting:
		if thread != OS.get_main_thread_id():
			var wait: Array = _waiting[thread]
			var started: int = wait[1]
			others.append("%s>%s(%dms)" % [_who(thread), wait[0], now - started])
	return (
		"main_waits=%s held=%s other_waits=%s"
		% [
			waits,
			",".join(owners) if not owners.is_empty() else "-",
			",".join(others) if not others.is_empty() else "-",
		]
	)


## 看门狗写的一条停滞记录（测试也用它核对内容）。
static func stall_line(now: int) -> String:
	_io.lock()
	var job: String = "none"
	if _task >= 0:
		job = "done" if WorkerThreadPool.is_task_completed(_task) else "running"
	var line: String = (
		(
			"STALL main_stopped=%dms main_stage=%s(%dms ago) worker_step=%s(%dms ago) job=%s"
			+ " main_art=%s(%dms ago) main_in=%s %s"
		)
		% [
			now - _beat,
			_main_stage if not _main_stage.is_empty() else "-",
			now - _main_at,
			_worker_step if not _worker_step.is_empty() else "-",
			now - _worker_at,
			job,
			_main_art if not _main_art.is_empty() else "-",
			now - _main_art_at,
			"%s(%dms)" % [_main_in, now - _main_in_at] if not _main_in.is_empty() else "-",
			_locks_text(now),
		]
	)
	_io.unlock()
	return line


static func _watch() -> void:
	var reported: int = 0
	var stalled_beat: int = -1
	while _running:
		OS.delay_msec(200)
		var now: int = Time.get_ticks_msec()
		var beat_at: int = _beat
		if stalled_beat >= 0 and beat_at != stalled_beat:
			_write("RESUMED after %dms" % (beat_at - stalled_beat))
			stalled_beat = -1
		if now - beat_at < stall_ms:
			continue
		if stalled_beat < 0 or now - reported >= REPEAT_MS:
			stalled_beat = beat_at
			reported = now
			_write(stall_line(now))


static func _write(text: String) -> void:
	_io.lock()
	if _file != null:
		_file.store_line("t=%d %s" % [Time.get_ticks_msec(), text])
		_file.flush()
	_io.unlock()
