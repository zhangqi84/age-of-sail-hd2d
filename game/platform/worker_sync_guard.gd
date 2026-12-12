# RC-409（RC26 果阿靠港卡死）：后台搭建线程里不许调要主线程配合的渲染同步接口（Texture2D.get_image、
# Mesh.surface_get_arrays、PrimitiveMesh.get_mesh_arrays 等）。它们会停下来等主线程处理渲染命令，
# 主线程只要被别的东西挡住，两边就互等、窗口未响应。做法是主线程预先备好结果，线程里只读缓存；
# 这里是统一的入口与守卫：线程里仍调到时记 ERROR（调试构建断言），返回“不许调”，并把本次后台任务记为
# “需主线程重搭”（begin_task/end_task）：Hd2dCityBuildJob 交回时丢弃线程结果、在主线程同步重搭，画面与同步搭建一致。
# 贴图像素：解析器读城市贴图时把解码后的 Image 挂在贴图的元数据 PIXELS 上（ArtResolver.resolve_keeping_pixels），
# pixels() 先取它，与 get_image() 是同一份数据（建贴图就是用它建的）。
class_name WorkerSyncGuard
extends RefCounted

## 贴图元数据键：解码后的 Image（只读共用，要改先 duplicate）。
const PIXELS: StringName = &"rc409_pixels"

## 测试用：把主线程当作搭建线程（主线程同步跑真实港口的搭建，核对整条路径上一次都不调同步接口）。
static var as_worker: bool = false
## 调试构建下线程里调到时断言；用例数次数时关掉。
static var assert_in_debug: bool = true
static var _lock: Mutex = Mutex.new()
## 接口名 → 线程里被调到的次数。
static var _hits: Dictionary = {}
## 线程号 → 本次任务里是否撞上过守卫（begin_task 起记，end_task 取走）。撞上的任务交回时由主线程丢弃结果重搭。
static var _tainted: Dictionary = {}


## 当前是不是在主线程以外（或测试里当作搭建线程）。
static func off_main() -> bool:
	return as_worker or OS.get_thread_caller_id() != OS.get_main_thread_id()


## 能不能调同步接口 what：主线程能；线程里不能，记一次（每个接口首次记 ERROR），调试构建断言。
static func allow(what: String) -> bool:
	if not off_main():
		return true
	_lock.lock()
	var count: int = _hits.get(what, 0)
	_hits[what] = count + 1
	_tainted[OS.get_thread_caller_id()] = true
	_lock.unlock()
	if count == 0:
		Diagnostics.error(&"view.sync_call_in_worker", {"what": what})
	if assert_in_debug and OS.is_debug_build() and not as_worker:
		assert(false, "RC-409：搭建线程里调了同步接口 %s" % what)
	return false


## 把解码后的 Image 挂到贴图元数据 PIXELS 上（RC-485 审计：读写同一贴图的元数据统一经 _lock 保护，
## 防止主线程补挂与后台线程读 PIXELS 并发改写 Object 元数据表）。已有时保留先挂入的那份。
static func attach_pixels(texture: Texture2D, image: Image) -> void:
	if texture == null or image == null:
		return
	_lock.lock()
	if not texture.has_meta(PIXELS):
		texture.set_meta(PIXELS, image)
	_lock.unlock()


## 读取贴图上已挂的解码 Image（不触发同步读回，也不记守卫）；没挂时返回 null。线程安全。
static func kept_pixels(texture: Texture2D) -> Image:
	if texture == null:
		return null
	_lock.lock()
	var kept: Variant = texture.get_meta(PIXELS) if texture.has_meta(PIXELS) else null
	_lock.unlock()
	if kept is Image:
		var image: Image = kept
		return image
	return null


## 贴图的像素：先取解析器挂上的解码 Image；没有时主线程照旧 get_image()，线程里记守卫并返回 null。
static func pixels(texture: Texture2D, what: String) -> Image:
	if texture == null:
		return null
	var kept: Image = kept_pixels(texture)
	if kept != null:
		return kept
	if not allow(what):
		return null
	return texture.get_image()


## 后台任务开始：本线程的“撞上过守卫”标记清零。
static func begin_task() -> void:
	_lock.lock()
	_tainted[OS.get_thread_caller_id()] = false
	_lock.unlock()


## 后台任务结束：取走本线程从 begin_task 起是否撞上过守卫。
static func end_task() -> bool:
	_lock.lock()
	var thread: int = OS.get_thread_caller_id()
	var tainted: bool = _tainted.get(thread, false)
	_tainted.erase(thread)
	_lock.unlock()
	return tainted


## 线程里被调到的次数（副本）。
static func hits() -> Dictionary:
	_lock.lock()
	var result: Dictionary = _hits.duplicate()
	_lock.unlock()
	return result


static func reset() -> void:
	_lock.lock()
	_hits.clear()
	_lock.unlock()
