# RC-285：房屋墙面贴图按最近邻采样、不带 mipmap，墙侧着朝镜头时（如主角走过时半透明那户临街的侧墙）
# 一屏像素要跨好几十个贴图像素，压成一条条竖纹。墙面材质设 grazing_flat 与贴图平均色 albedo_mean：
# 越侧着越往平均色过渡（hd2d_occluder_fade.gdshaderinc），正面看的墙不受影响。
# RCW-0163（RC8 实机）：远看、斜看仍有点阵条纹，墙面与屋面另换带 mipmap 的同一张图（apply_mipmaps）。
# RC-459（12-05 实拍进伦敦段错误）：副本缓存是静态字典，城市搭建在 WorkerThreadPool 上跑，弃置的旧任务、新任务、
# 主线程同步搭建（剧情侧视取景、无头）会同时读写它；prune 还在搭建线程里放掉副本的最后一份引用，在线程上释放贴图
# （日志：在搭建线程里 propagate_notification）。改为：读写都持 _lock；失效的副本先挪进 _graveyard，只在主线程放手。
class_name Hd2dCityGrazing
extends RefCounted

## 法线与视线夹角余弦低于这个值开始往平均色过渡，低于它的 0.4 倍时全是平均色。
const FLAT_BELOW: float = 0.15
## 取平均色时先缩到这么大（像素）再求平均，省时间。
const SAMPLE: int = 16
## 取过的带 mipmap 副本：原贴图实例号 → [原贴图的弱引用, ImageTexture]（同一张墙面、屋面材质各户共用一份）。
## 不强引用原贴图（线 8 两小时轮换普查 2026-11-22：键是贴图实例时原图与副本都被钉住，每重建一次会话涨 3 条）：
## 回标题、读档重建会话后旧解析器的贴图释放，下次建副本时把失效条目清掉。
static var _mipmapped: Dictionary = {}
## 保护 _mipmapped 与 _graveyard（搭建线程与主线程都会进来）。
static var _lock: Mutex = Mutex.new()
## 已失效、等主线程放手的副本（线程里不释放贴图资源）。
static var _graveyard: Array[Texture2D] = []


## 给按网格 UV 平铺的墙面材质设斜视过渡；贴图取不到像素时不设（照旧）。
static func apply(material: ShaderMaterial, texture: Texture2D) -> void:
	var mean: Variant = mean_color(texture)
	if mean is Color:
		material.set_shader_parameter(&"albedo_mean", mean)
		material.set_shader_parameter(&"grazing_flat", FLAT_BELOW)


## 给按网格 UV 平铺的墙面、屋面材质换用带 mipmap 的同一张图（RCW-0163 点阵条纹）；取不到像素时不设（照旧）。
static func apply_mipmaps(material: ShaderMaterial, texture: Texture2D) -> void:
	var copy: Texture2D = mipmapped(texture)
	if copy != null:
		material.set_shader_parameter(&"tiled_texture", copy)
		material.set_shader_parameter(&"use_tiled_mip", true)


## 带 mipmap 的副本（像素不变，只多出各级缩小图）；取不到像素时为 null。线程安全。
static func mipmapped(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var key: int = texture.get_instance_id()
	var kept: Texture2D = _cached(key, texture)
	if kept != null:
		return kept
	prune()
	var image: Image = WorkerSyncGuard.pixels(texture, "grazing.mipmapped")
	if image == null or image.is_empty():
		return null
	image = image.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return null
	if not image.has_mipmaps() and image.generate_mipmaps() != OK:
		return null
	var copy: ImageTexture = ImageTexture.create_from_image(image)
	_lock.lock()
	# 两个线程可能同时为同一张图建副本：先放进去的为准，后来的这份交给主线程放手。
	var entry: Array = _mipmapped.get(key, [])
	if _alive(entry, texture):
		_graveyard.append(copy)
		var first: Texture2D = entry[1]
		_lock.unlock()
		_release_later()
		return first
	if not entry.is_empty():
		_graveyard.append(entry[1])
	_mipmapped[key] = [weakref(texture), copy]
	_lock.unlock()
	return copy


static func _cached(key: int, texture: Texture2D) -> Texture2D:
	_lock.lock()
	var entry: Array = _mipmapped.get(key, [])
	var kept: Texture2D = null
	if _alive(entry, texture):
		kept = entry[1]
	_lock.unlock()
	return kept


## 条目的原图还是这张贴图（弱引用没失效）。
static func _alive(entry: Array, texture: Texture2D) -> bool:
	if entry.is_empty():
		return false
	var original: WeakRef = entry[0]
	return original.get_ref() == texture


## 清掉原贴图已释放的副本：条目立刻移除，副本挪进 _graveyard，在主线程才放手（线程里调时排到主线程）。
static func prune() -> void:
	_lock.lock()
	for key: Variant in _mipmapped.keys():
		var entry: Array = _mipmapped[key]
		var original: WeakRef = entry[0]
		if original.get_ref() == null:
			_graveyard.append(entry[1])
			_mipmapped.erase(key)
	var dead: bool = not _graveyard.is_empty()
	_lock.unlock()
	if dead:
		_release_later()


## 主线程上立刻放手失效副本；搭建线程上排到主线程的下一次空闲。
static func _release_later() -> void:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		release_dead()
	else:
		Hd2dCityGrazing.release_dead.call_deferred()


## 放手 _graveyard 里的副本（只在主线程调）。
static func release_dead() -> void:
	_lock.lock()
	_graveyard.clear()
	_lock.unlock()


## 等主线程放手的副本条数（用例核对）。
static func dead_count() -> int:
	_lock.lock()
	var count: int = _graveyard.size()
	_lock.unlock()
	return count


## 现存副本条数（用例核对不随会话重建增长）。
static func cached_count() -> int:
	_lock.lock()
	var count: int = _mipmapped.size()
	_lock.unlock()
	return count


## 贴图的平均色（不透明像素）；取不到像素时为 null。
static func mean_color(texture: Texture2D) -> Variant:
	if texture == null:
		return null
	var image: Image = WorkerSyncGuard.pixels(texture, "grazing.mean_color")
	if image == null or image.is_empty():
		return null
	image = image.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.convert(Image.FORMAT_RGBA8)
	image.resize(SAMPLE, SAMPLE, Image.INTERPOLATE_BILINEAR)
	var sum: Color = Color(0, 0, 0, 0)
	var count: int = 0
	for y: int in SAMPLE:
		for x: int in SAMPLE:
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.5:
				sum += pixel
				count += 1
	if count == 0:
		return null
	var mean: Color = sum / float(count)
	mean.a = 1.0
	return mean
