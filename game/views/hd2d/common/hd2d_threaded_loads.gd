# 主线程发起、引擎载入线程执行的一组资源载入（ResourceLoader.load_threaded_request），供后台计算前取资源用。
# 不要在 WorkerThreadPool 里直接 ResourceLoader.load：线 6 10-25 实测每次都留下一个引擎内部 RefCounted，
# 随场次累积。每个请求都必须取回一次（collect 或 drain），否则引擎一直留着载入记录。
# RC-369：一组路径全在资源缓存里时直接在主线程取缓存（ResourceLoader.load + CACHE_MODE_REUSE 命中即返回，
# 不读盘），当场就绪；线程请求即使命中缓存也要等载入线程排到，会让开战多等一帧。
class_name Hd2dThreadedLoads
extends RefCounted

var paths: PackedStringArray = []
## RC-454：无头时（Hd2dSeaTerrain._sync_loads，DisplayServer 为 headless）在主线程同步载入，不走引擎载入线程。
## 无头的空渲染器 RID 表不是线程安全的：载入线程读带网格的区块文件，与主线程同时建网格会偶发
## “Parameter "m" is null”与网格泄漏（海上地形 11 月已按同一原因改为无头同步）。正式渲染器照旧走载入线程。
var sync: bool = Hd2dSeaTerrain._sync_loads()
var _loaded: Array[Resource] = []
## RC-369：这一组全在资源缓存里，已在主线程直接取到（不发线程请求；取缓存不读盘、不建资源）。
var _hit: bool = false


## 发起一组载入（缓存命中的直接算载入完成）。上一组没取回时先丢掉。
func request(wanted: PackedStringArray) -> void:
	drain()
	paths = wanted.duplicate()
	_hit = not sync and not paths.is_empty()
	for path: String in paths:
		_hit = _hit and ResourceLoader.has_cached(path)
	if sync or _hit:
		_loaded = []
		for path: String in paths:
			_loaded.append(ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE))
		return
	for path: String in paths:
		ResourceLoader.load_threaded_request(path, "", false, ResourceLoader.CACHE_MODE_REUSE)


func pending() -> bool:
	return not paths.is_empty()


## 这组载入是否都结束了（成功或失败）。
func finished() -> bool:
	if sync or _hit:
		return true
	for path: String in paths:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return true


## 取回结果（与请求同序，失败为 null）；没结束的会等到结束。
func collect() -> Array[Resource]:
	if sync or _hit:
		var loaded: Array[Resource] = _loaded
		_loaded = []
		_hit = false
		paths = PackedStringArray()
		return loaded
	var result: Array[Resource] = []
	for path: String in paths:
		var resource: Resource = null
		if (
			ResourceLoader.load_threaded_get_status(path)
			!= ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		):
			resource = ResourceLoader.load_threaded_get(path)
		result.append(resource)
	paths = PackedStringArray()
	return result


## 不要结果了（重建、退出）：等载入结束并取回丢掉。
func drain() -> void:
	if pending():
		collect()
