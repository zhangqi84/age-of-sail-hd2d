# 交付门槛④：发布包逐帧日志（--print-fps 每秒只有一个平均值，算不出 1% 低帧）。默认关闭，
# 启动参数 --frame-log（导出包写在 -- 之后或直接写）或环境变量 NK2_FRAME_LOG=1 打开。
#
# 写 user://logs/frames-<启动时间>.csv，每秒一行，先缓存再写盘：
#   本秒开头的时间（本地，到毫秒）,帧数,process 毫秒,渲染 CPU 毫秒,渲染 GPU 毫秒,静态内存,显存,对象数,资源数,逐帧间隔（微秒，空格分隔）
# v2（RC-376）另有本秒末的静态内存、显存（MB）、对象数、资源数；发布模板不统计静态内存，恒为 0，
# 进程私有内存要从外部采样。process 毫秒是引擎 TIME_PROCESS 的逐帧累加再平均：引擎每秒才更新一次这个值，
# 存的是上一秒最慢一帧的处理时间，所以这一列实为“上一秒最慢帧”，滞后一秒，不是各帧平均（RC-411）；
# 渲染 CPU、GPU 毫秒是本秒各帧的平均。无头渲染器不计时，后两项为 0。汇总用 tests/perf/fps_log_summary.py --log。
#
# 慢帧明细（RC-411）：单帧间隔超过 SLOW_USEC 时，另写一行到 frames-<启动时间>-slow.csv：
#   时间,帧间墙钟间隔,脚本（各节点 _process，本节点最先、尾随节点最后）,渲染提交（frame_pre_draw→post_draw）,
#   其余（墙钟减前两项：物理、输入与系统事件、进程被挂起或呈现阻塞）,各步耗时（键=毫秒;…，由 lap() 记）,
#   本帧新进场景树的节点（类名或脚本类名×个数，前 5 名，空格分隔）
# “其余”远大于前两项说明是进程外的停顿；脚本大而有新节点多半是开界面建节点；某步占大头就是它。
# 各步计时只在本日志打开时记（detail_on）；关着时 begin() 返回 0，lap() 立即返回。
#
# 写盘（RC-443）：两份文件逐行只写进缓冲，每 SYNC_USEC（10 秒）刷一次盘，退出、关窗、崩溃、释放前各补刷一次。
# 原来每行 flush，服务器磁盘一卡这一帧就多出 0.1～1.3 秒“脚本”时间，被当成游戏卡顿。写盘、刷盘的耗时超过
# 1 毫秒时记成 frame_log_io 分段，跟在下一条慢帧里，日志能自证哪些长帧是它自己造成的。
class_name FrameLog
extends Node

const ARG: String = "--frame-log"
const ENV: String = "NK2_FRAME_LOG"
const HEADER: String = (
	"NK2_FRAMES v2 start,frames,process_ms,render_cpu_ms,render_gpu_ms,"
	+ "static_mb,video_mb,objects,resources,usec"
)
const ROW_USEC: int = 1000000
const SLOW_USEC: int = 16667
## 刷盘间隔（微秒）
const SYNC_USEC: int = 10000000
## 本节点写盘耗时超过这么多微秒才记 frame_log_io
const IO_NOTE_USEC: int = 1000
const SLOW_HEADER: String = "NK2_SLOW v1 at,wall_ms,script_ms,draw_ms,other_ms,steps,added"
const ADDED_TOP: int = 5
## 最先与最后处理的优先级：本节点最先跑，尾随节点最后跑，两者之间就是本帧所有脚本 _process。
const FIRST: int = -1000000000
const LAST: int = 1000000000

static var detail_on: bool = false
static var _steps: Dictionary = {}

## 输出目标；测试注入收集函数，默认写文件。
var sink: Callable = Callable()
## 逐帧日志文件路径；空时按启动时刻写 user://logs/frames-<时刻>.csv（测试指定）。
var file_path: String = ""
var _file: FileAccess
var _viewport: RID
var _stamp: String = ""
var _last: int = -1
var _elapsed: int = 0
var _frames: PackedStringArray = []
var _process_ms: float = 0.0
var _cpu_ms: float = 0.0
var _gpu_ms: float = 0.0
var _slow_file: FileAccess
var _tail: Node
var _tail_at: int = -1
var _pre_at: int = -1
var _post_at: int = -1
var _slow_rows: int = 0
## 本帧新进树的节点：类名 → 个数（只在日志打开时记）。
var _added: Dictionary = {}
var _synced_at: int = -1
var _syncs: int = 0
var _io_usec: int = 0


## 计时起点；日志关着时返回 0，lap 见 0 不记。
static func begin() -> int:
	return Time.get_ticks_usec() if detail_on else 0


## 把 from 到现在的耗时累加到本帧的 key 上（同一帧多次累加）。
static func lap(key: StringName, from: int) -> void:
	if from <= 0:
		return
	var spent: float = _steps.get(key, 0.0)
	_steps[key] = spent + (Time.get_ticks_usec() - from) / 1000.0


## 把单参数回调包一层计时（如事件总线的处理函数，RC-443 main_event）；日志关着时只多一次判断。
static func timed(key: StringName, target: Callable) -> Callable:
	return func(value: Variant) -> void:
		var started: int = begin()
		target.call(value)
		lap(key, started)


static func install_from(
	arguments: PackedStringArray, environment: String, root: Window
) -> FrameLog:
	if not (ARG in arguments or environment == "1"):
		return null
	var node: FrameLog = FrameLog.new()
	node.name = "FrameLog"
	root.add_child.call_deferred(node)
	return node


static func stamp_now() -> String:
	var unix: float = Time.get_unix_time_from_system()
	var whole: String = Time.get_datetime_string_from_system()
	return "%s.%03d" % [whole, int(fposmod(unix, 1.0) * 1000.0)]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = FIRST
	detail_on = true
	_steps.clear()
	_tail = _Tail.new()
	_tail.name = "FrameLogTail"
	_tail.process_mode = Node.PROCESS_MODE_ALWAYS
	_tail.process_priority = LAST
	_tail.set_meta(&"log", self)
	add_child(_tail)  # 处理顺序按优先级全树排序，挂在本节点下也最后跑，随本节点释放
	get_tree().node_added.connect(_on_node_added)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_viewport = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport, true)
	if not sink.is_valid():
		DirAccess.make_dir_recursive_absolute("user://logs")
		var name_part: String = Time.get_datetime_string_from_system().replace(":", "")
		var path: String = (
			file_path if not file_path.is_empty() else "user://logs/frames-%s.csv" % name_part
		)
		_file = FileAccess.open(path, FileAccess.WRITE)
		if _file == null:
			push_warning("逐帧日志打不开：%s" % path)
			set_process(false)
			return
		print("NK2_FRAMES log=%s" % ProjectSettings.globalize_path(path))
		_slow_file = FileAccess.open(path.replace(".csv", "-slow.csv"), FileAccess.WRITE)
	_write(HEADER)
	_write_slow(SLOW_HEADER)


func _process(_delta: float) -> void:
	tick(Time.get_ticks_usec(), stamp_now)


## 记一帧；now 为单调时钟（微秒），stamp 只在每行开头取一次。
func tick(now: int, stamp: Callable) -> void:
	if _last < 0:
		_last = now
		_stamp = stamp.call()
		return
	if now - _last > SLOW_USEC:
		_slow(now, stamp)
	_steps.clear()
	_added.clear()
	_frames.append(str(now - _last))
	_elapsed += now - _last
	_last = now
	_process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	if _viewport.is_valid():
		_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(_viewport)
		_cpu_ms += RenderingServer.get_frame_setup_time_cpu()
		_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(_viewport)
	if _elapsed >= ROW_USEC:
		flush()
		_stamp = stamp.call()
	sync_files(false, now)
	if _io_usec >= IO_NOTE_USEC:
		_steps[&"frame_log_io"] = _io_usec / 1000.0
	_io_usec = 0


## 记一行慢帧明细；各段取上一帧（_last 起）的时刻，取不到的段记 0。
func _slow(now: int, stamp: Callable) -> void:
	var wall: float = (now - _last) / 1000.0
	var script_ms: float = (_tail_at - _last) / 1000.0 if _tail_at >= _last else 0.0
	var draw_ms: float = (
		(_post_at - _pre_at) / 1000.0 if _pre_at >= _last and _post_at >= _pre_at else 0.0
	)
	var parts: PackedStringArray = []
	for key: StringName in _steps:
		parts.append("%s=%.2f" % [key, _steps[key]])
	_slow_rows += 1
	_write_slow(
		(
			"%s,%.2f,%.2f,%.2f,%.2f,%s,%s"
			% [
				stamp.call(),
				wall,
				script_ms,
				draw_ms,
				wall - script_ms - draw_ms,
				";".join(parts),
				_top_added()
			]
		)
	)


func _top_added() -> String:
	var rows: Array = []
	for key: String in _added:
		var count: int = _added[key]
		rows.append([count, key])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: PackedStringArray = []
	for row: Array in rows.slice(0, ADDED_TOP):
		out.append("%s×%d" % [row[1], row[0]])
	return " ".join(out)


func _on_node_added(node: Node) -> void:
	var key: String = node.get_class()
	var attached: Script = node.get_script()
	if attached != null and not attached.get_global_name().is_empty():
		key = attached.get_global_name()
	var count: int = _added.get(key, 0)
	_added[key] = count + 1


func slow_rows() -> int:
	return _slow_rows


func mark_tail(now: int) -> void:
	_tail_at = now


func _on_pre_draw() -> void:
	_pre_at = Time.get_ticks_usec()


func _on_post_draw() -> void:
	_post_at = Time.get_ticks_usec()


func flush() -> void:
	var count: int = _frames.size()
	if count == 0:
		return
	_write(
		(
			"%s,%d,%.3f,%.3f,%.3f,%.1f,%.1f,%d,%d,%s"
			% [
				_stamp,
				count,
				_process_ms / count,
				_cpu_ms / count,
				_gpu_ms / count,
				Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6,
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6,
				Performance.get_monitor(Performance.OBJECT_COUNT),
				Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
				" ".join(_frames)
			]
		)
	)
	_frames = []
	_elapsed = 0
	_process_ms = 0.0
	_cpu_ms = 0.0
	_gpu_ms = 0.0


func _write(line: String) -> void:
	if sink.is_valid():
		sink.call(line)
	elif _file != null:
		var started: int = Time.get_ticks_usec()
		_file.store_line(line)
		_io_usec += Time.get_ticks_usec() - started


func _write_slow(line: String) -> void:
	if sink.is_valid():
		sink.call("SLOW " + line)
	elif _slow_file != null:
		var started: int = Time.get_ticks_usec()
		_slow_file.store_line(line)
		_io_usec += Time.get_ticks_usec() - started


## 两份文件刷盘：距上次满 SYNC_USEC 才刷，force 时立即刷（退出、关窗、崩溃、释放前）。
func sync_files(force: bool = false, now: int = -1) -> void:
	if now < 0:
		now = Time.get_ticks_usec()
	if _synced_at < 0:
		_synced_at = now
	if not force and now - _synced_at < SYNC_USEC:
		return
	_synced_at = now
	if _file == null and _slow_file == null:
		return
	var started: int = Time.get_ticks_usec()
	if _file != null:
		_file.flush()
	if _slow_file != null:
		_slow_file.flush()
	_syncs += 1
	_io_usec += Time.get_ticks_usec() - started


## 刷盘次数（自检用）
func sync_count() -> int:
	return _syncs


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_CRASH, NOTIFICATION_PREDELETE]:
		flush()
		sync_files(true)


func _exit_tree() -> void:
	flush()
	sync_files(true)
	detail_on = false
	_steps.clear()
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	if RenderingServer.frame_pre_draw.is_connected(_on_pre_draw):
		RenderingServer.frame_pre_draw.disconnect(_on_pre_draw)
		RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	if _viewport.is_valid():
		RenderingServer.viewport_set_measure_render_time(_viewport, false)


## 尾随节点：最后一个跑 _process，记下脚本阶段结束的时刻。
class _Tail:
	extends Node

	func _process(_delta: float) -> void:
		var owner_log: Object = get_meta(&"log", null)
		if owner_log is FrameLog and is_instance_valid(owner_log):
			owner_log.call(&"mark_tail", Time.get_ticks_usec())
