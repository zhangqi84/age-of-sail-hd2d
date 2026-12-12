# 海战地形的后台计算任务（从 BattleTerrain 拆出，RC-409 后续）。
# 静态、只用绑定进来的参数，结果写进起任务时绑定的那个字典：等待超时放手后（Hd2dTaskWait）地形换新的
# 结果槽，晚结束的旧任务写不到已释放的地形实例，也盖不掉新一次的结果。
class_name BattleTerrainJob
extends RefCounted


## 后台线程：地形场与调色。不建节点、不碰场景树，也不载入资源。
static func compute(
	out: Dictionary,
	classes: PackedByteArray,
	shared: Hd2dSeaShared,
	chunk: Resource,
	world_cell: Vector2i,
	cell_size: float,
	land: Dictionary
) -> void:
	var result: Dictionary = {}
	result["shared"] = shared
	var started: int = Time.get_ticks_usec()
	result["palette"] = BattleChunkPalette.sample(chunk, world_cell)
	result["job_palette_usec"] = Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	result.merge(BattleTerrainFields.fields_for(classes, cell_size, land))
	result["job_fields_usec"] = Time.get_ticks_usec() - started
	out.merge(result)


## 后台线程（RC-369）：海岸绘制图解码、取行色，建图时单独起任务，与地形场计算并行。只读文件字节、只做 Image 运算，
## 不建节点、不碰显卡、不载入资源，也不调需要主线程配合的同步接口。结果（含耗时 usec）并入 out。
static func decode_coast(out: Dictionary, path: String, direction: String) -> void:
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = BattleCoastPaint.prepare(path, direction)
	result["usec"] = Time.get_ticks_usec() - started
	out.merge(result)


## 主线程：不要这次计算了（释放、重建）。等任务结束（带泵、有上限）；超时放手时替任务留住参数引用，
## 到回收时才放（RC-090：区块资源不能在线程池里析构）。返回 -1 供调用方清任务号。
static func drop(task: int, held: Array) -> int:
	if task >= 0:
		Hd2dTaskWait.join(task, "海战地形", Callable(), held.duplicate())
	return -1
