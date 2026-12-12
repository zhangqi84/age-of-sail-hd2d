# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-459（线 1 2026-12-05 拍 r14 进伦敦段错误）。Hd2dCityGrazing 的 mipmap 副本缓存是静态字典，城市搭建在
# 线程池上跑，弃置的旧任务、新任务与主线程同时读写它；prune 还在搭建线程里释放副本。改后读写持锁，失效副本
# 只在主线程放手。用例：几个线程反复取副本、清失效条目，主线程同时放掉一半原图；不崩、条数对得上，
# 线程里清掉的副本在主线程放手之前一直活着。
extends GutTest

const THREADS: int = 4
const ROUNDS: int = 400
const TEXTURES: int = 12


func _texture(seed_value: int) -> ImageTexture:
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(float(seed_value % 7) / 7.0, 0.5, 0.25, 1.0))
	return ImageTexture.create_from_image(image)


## 线程里只走命中缓存与 prune（不建贴图：空渲染器建贴图不是线程安全的），专压字典并发读写。
func _hammer(textures: Array[Texture2D]) -> void:
	for round_index: int in ROUNDS:
		for texture: Texture2D in textures:
			Hd2dCityGrazing.mipmapped(texture)
		Hd2dCityGrazing.prune()
		Hd2dCityGrazing.cached_count()


## 建 TEXTURES 张图与副本：偶数张留着，奇数张放进 dropped（之后放掉），记下它们副本的弱引用。
## 单独一个函数，免得循环变量在测试函数里多钉住一张图或一份副本。
func _fill(kept: Array[Texture2D], dropped: Array[Texture2D], copies: Array[WeakRef]) -> void:
	for index: int in TEXTURES:
		var texture: ImageTexture = _texture(index)
		var copy: Texture2D = Hd2dCityGrazing.mipmapped(texture)
		assert_not_null(copy)
		if index % 2 == 0:
			kept.append(texture)
		else:
			dropped.append(texture)
			copies.append(weakref(copy))


func test_concurrent_lookup_and_prune() -> void:
	Hd2dCityGrazing.prune()
	Hd2dCityGrazing.release_dead()
	var before: int = Hd2dCityGrazing.cached_count()
	var kept: Array[Texture2D] = []
	var dropped: Array[Texture2D] = []
	var copies: Array[WeakRef] = []
	_fill(kept, dropped, copies)
	assert_eq(Hd2dCityGrazing.cached_count(), before + TEXTURES)
	var workers: Array[Thread] = []
	for index: int in THREADS:
		var worker: Thread = Thread.new()
		worker.start(_hammer.bind(kept.duplicate()))
		workers.append(worker)
	# 主线程同时放掉另一半原图，线程里的 prune 会把它们的副本挪进待放手清单。
	dropped.clear()
	for worker: Thread in workers:
		worker.wait_to_finish()
	Hd2dCityGrazing.prune()
	assert_eq(Hd2dCityGrazing.cached_count(), before + kept.size(), "只剩原图还活着的条目")
	await get_tree().process_frame
	Hd2dCityGrazing.release_dead()
	assert_eq(Hd2dCityGrazing.dead_count(), 0, "主线程放手后待放手清单清空")
	for copy: WeakRef in copies:
		var gone: Object = copy.get_ref()
		assert_null(gone, "失效副本最终被释放")
	for texture: Texture2D in kept:
		assert_not_null(Hd2dCityGrazing.mipmapped(texture), "活着的原图仍取得到副本")


## 线程里 prune 不在线程上释放副本：放手前副本还活着，主线程放手后才释放。
func test_prune_on_thread_defers_release() -> void:
	var texture: ImageTexture = _texture(99)
	var copy: WeakRef = weakref(Hd2dCityGrazing.mipmapped(texture))
	texture = null
	var worker: Thread = Thread.new()
	worker.start(Hd2dCityGrazing.prune)
	worker.wait_to_finish()
	var held: Object = copy.get_ref()
	assert_not_null(held, "线程里清掉的副本先留着，不在线程上释放")
	held = null
	assert_gt(Hd2dCityGrazing.dead_count(), 0)
	await get_tree().process_frame
	Hd2dCityGrazing.release_dead()
	var freed: Object = copy.get_ref()
	assert_null(freed, "主线程放手后释放")
