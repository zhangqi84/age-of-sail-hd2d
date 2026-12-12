# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-466（线 8 2026-12-07，城市堆崩溃排查中查出）。Hd2dCityHouseModels（_warm/_boxes/_primed）、
# Hd2dCityFloraSpread（_widths）、Hd2dCityMooredShips（_warm）是静态字典，后台搭城线程缺项时会写入，弃置的旧任务、
# 新任务与主线程预热、同步搭建可能同时读写。改后读写持锁（同 RC-459 Hd2dCityGrazing）。用例：几个线程反复查
# 这些缓存、主线程同时增删；再让几个“港”的 BuildJob 在线程池上并行搭、主线程同时写缓存。不崩、结果对得上。
# 局限：BuildJob 用的是替身几何（build 里只查这三个缓存、不建网格）。无头的空渲染器在线程里建网格不是线程安全的
# （RC-454），所以真实港口在线程内并行搭建，无头测不了；这里只覆盖缓存字典本身的并发读写。
extends GutTest

const THREADS: int = 12
const ROUNDS: int = 3000
const MODELS: int = 6
const TEXTURES: int = 8
const PORTS: int = 8


## RC-409 守卫（WorkerSyncGuard）：第一个用例里主线程会定期 forget_primed 清掉测试模型，线程里查不到时守卫按
## “线程里不解析 GLB”返回空（同以前缺数据返回空）——这是本用例有意制造的缺项，调试构建的断言会把每次都打成
## 引擎 ERROR 刷屏，所以只在本文件关掉断言；计数照记，各用例末尾核对：只许出现有意制造的 models.resolve。
func before_each() -> void:
	WorkerSyncGuard.assert_in_debug = false


func after_each() -> void:
	WorkerSyncGuard.assert_in_debug = true
	WorkerSyncGuard.reset()


func _scene() -> PackedScene:
	var root: Node3D = Node3D.new()
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


func _texture(seed_value: int) -> ImageTexture:
	var image: Image = Image.create(8 + seed_value, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.5, 0.5, 0.5, 1.0))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	# RC-409：城市贴图解析时挂着解码 Image，线程里量宽高读它，不调 get_image（同 ArtResolver.resolve_keeping_pixels）。
	texture.set_meta(WorkerSyncGuard.PIXELS, image)
	return texture


## 线程里只查缓存：模型、包围盒（实例化空 Node3D，不建网格）与已量过的贴图宽高。
func _hammer(resolver: ArtResolver, textures: Array[Texture2D]) -> void:
	for round_index: int in ROUNDS:
		for index: int in MODELS:
			var id: String = "rc466_model_%d" % index
			Hd2dCityHouseModels._scene(resolver, id)
			Hd2dCityHouseModels.model_box(resolver, id, {"yaw": float(index * 90)})
		for texture: Texture2D in textures:
			Hd2dCityFloraSpread.height(texture)
		Hd2dCityHouseModels.warmed_count()
		Hd2dCityMooredShips.warmed_count()


func test_caches_survive_concurrent_lookup_and_main_thread_writes() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data")
	var scenes: Array[PackedScene] = []
	for index: int in MODELS:
		scenes.append(_scene())
		Hd2dCityHouseModels.prime(resolver, "rc466_model_%d" % index, scenes[index])
	var textures: Array[Texture2D] = []
	for index: int in TEXTURES:
		var texture: ImageTexture = _texture(index)
		Hd2dCityFloraSpread.height(texture)
		textures.append(texture)
	var workers: Array[Thread] = []
	for index: int in THREADS:
		var worker: Thread = Thread.new()
		worker.start(_hammer.bind(resolver, textures.duplicate()))
		workers.append(worker)
	# 主线程同时反复换掉、清掉测试模型，并量新贴图（写 _warm、_boxes、_primed、_widths）。
	var extra: Array[Texture2D] = []
	for round_index: int in ROUNDS / 3:
		var slot: int = round_index % MODELS
		Hd2dCityHouseModels.prime(resolver, "rc466_model_%d" % slot, scenes[slot])
		if round_index % 25 == 24:
			Hd2dCityHouseModels.forget_primed()
		var texture: ImageTexture = _texture(round_index % 5)
		Hd2dCityFloraSpread.height(texture)
		extra.append(texture)
	for worker: Thread in workers:
		worker.wait_to_finish()
	for index: int in MODELS:
		Hd2dCityHouseModels.prime(resolver, "rc466_model_%d" % index, scenes[index])
		assert_eq(
			Hd2dCityHouseModels._scene(resolver, "rc466_model_%d" % index),
			scenes[index],
			"并发之后换上的测试模型仍是同一份"
		)
		assert_eq(
			Hd2dCityHouseModels.model_box(resolver, "rc466_model_%d" % index, {}),
			AABB(),
			"空模型的包围盒为零大小"
		)
	for index: int in TEXTURES:
		assert_almost_eq(
			Hd2dCityFloraSpread.height(textures[index]),
			16.0 / Hd2dCityGeometry.PIXELS_PER_METER,
			0.0001,
			"量过的贴图高不被并发写坏"
		)
	for what: Variant in WorkerSyncGuard.hits():
		assert_eq(str(what), "models.resolve", "守卫只记到有意清掉的测试模型，贴图像素不缺")
	Hd2dCityHouseModels.forget_primed()


## 几个“港”的 BuildJob 同时在线程池上搭（替身几何：build 里只查这三个缓存，不建网格——无头的空渲染器
## 建网格不是线程安全的，见 RC-454），其中一半派出后就弃置；主线程同时换测试模型、量新贴图、读预热条数。
func test_parallel_build_jobs_hit_caches_while_main_thread_writes() -> void:
	var resolver: ArtResolver = ArtResolver.new("user://missing-data")
	var scenes: Array[PackedScene] = []
	for index: int in MODELS:
		scenes.append(_scene())
		Hd2dCityHouseModels.prime(resolver, "rc466_model_%d" % index, scenes[index])
	var textures: Array[Texture2D] = []
	for index: int in TEXTURES:
		var texture: ImageTexture = _texture(index)
		Hd2dCityFloraSpread.height(texture)
		textures.append(texture)
	Hd2dCityBuildJob.force_thread = true
	var jobs: Array[Hd2dCityBuildJob] = []
	for index: int in PORTS:
		var job: Hd2dCityBuildJob = Hd2dCityBuildJob.new(CacheGeometry.new(resolver, textures))
		job.start()
		jobs.append(job)
	for index: int in PORTS:
		if index % 2 == 1:
			jobs[index].abandon()
	var extra: Array[Texture2D] = []
	var started: int = Time.get_ticks_msec()
	var round_index: int = 0
	while Time.get_ticks_msec() - started < 30000:
		var slot: int = round_index % MODELS
		Hd2dCityHouseModels.prime(resolver, "rc466_model_%d" % slot, scenes[slot])
		var texture: ImageTexture = _texture(round_index % 5)
		Hd2dCityFloraSpread.height(texture)
		extra.append(texture)
		Hd2dCityMooredShips.warmed_count()
		round_index += 1
		var busy: bool = Hd2dCityBuildJob.abandoned_count() > 0
		for index: int in PORTS:
			if index % 2 == 0 and not jobs[index].is_done():
				busy = true
		if not busy:
			break
		await get_tree().process_frame
	Hd2dCityBuildJob.force_thread = false
	for index: int in PORTS:
		if index % 2 == 0:
			assert_true(jobs[index].is_done(), "后台搭建在时限内结束")
			var root: Node3D = jobs[index].take_root()
			assert_not_null(root, "后台搭出节点")
			if root != null:
				assert_eq(root.get_child_count(), CacheGeometry.ROUNDS, "每轮查缓存都拿到模型")
				root.free()
	assert_eq(Hd2dCityBuildJob.abandoned_count(), 0, "弃置的任务搭完后回收")
	assert_eq(WorkerSyncGuard.hits(), {}, "主线程只换不清，线程里查缓存一次也不缺")
	Hd2dCityHouseModels.forget_primed()


## 替身几何：build 在线程里反复查房屋模型、包围盒与植被贴图宽高缓存，每轮挂一个节点作计数。
class CacheGeometry:
	extends Hd2dCityGeometry
	const ROUNDS: int = 1500
	var _probe_resolver: ArtResolver
	var _probe_textures: Array[Texture2D]

	func _init(resolver: ArtResolver, textures: Array[Texture2D]) -> void:
		super(CityMapDef.new())
		_probe_resolver = resolver
		_probe_textures = textures

	func build() -> Node3D:
		var root: Node3D = Node3D.new()
		for round_index: int in ROUNDS:
			var found: int = 0
			for index: int in MODELS:
				var id: String = "rc466_model_%d" % index
				if Hd2dCityHouseModels._scene(_probe_resolver, id) != null:
					found += 1
				Hd2dCityHouseModels.model_box(
					_probe_resolver, id, {"yaw": float(round_index % 4) * 90.0}
				)
			for texture: Texture2D in _probe_textures:
				Hd2dCityFloraSpread.height(texture)
			if found == MODELS:
				root.add_child(Node3D.new())
		return root
