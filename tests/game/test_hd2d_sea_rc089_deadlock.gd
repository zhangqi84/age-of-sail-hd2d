# 需求：NAV-23（海上高档 60 帧）   验收：无（RC-089 回归：RC2 出包死锁）
# 出处：线 6 二分，#725 合入后发布视图走查 joao_e2e_save_load_no_battle 第 667 步“确认读档”（海上读档）后死锁。
# 原因：区块后台任务里第一次用到树投影替身时现建 SphereMesh，PrimitiveMesh.get_mesh_arrays 要等主线程应答渲染服务器；
# 读档重建海上视图时主线程正在 Hd2dSeaTerrain.wait_idle 同步等区块任务，两边互等。
# 这里不让主线程真的死等：主线程只忙等不跑帧（等同 wait_idle 期间不处理渲染命令），超时就判失败，再放帧让任务收尾。
extends GutTest

## 主线程忙等的上限：替身是 36 面网格，正常不到 1 毫秒建完
const BUSY_WAIT_MS: int = 2000
const CHUNKS: String = "res://content/art/hd2d/sea/chunks"
const REAL_TREE: String = "boreal_conifer2"


func _shared_with_tree(name: String) -> Hd2dSeaShared:
	var shared: Hd2dSeaShared = Hd2dSeaShared.new(
		Hd2dSeaChunkSource.new("res://nonexistent_sea_chunks")
	)
	var tree: BoxMesh = BoxMesh.new()
	tree.size = Vector3(0.8, 1.2, 0.6)
	shared._trees[name] = tree
	return shared


## 派一个后台任务，主线程不跑帧忙等它完成；返回是否在 BUSY_WAIT_MS 内完成。超时的任务放帧等它收尾，不留给后面的用例。
func _finishes_without_main_thread(job: Callable) -> bool:
	var task: int = WorkerThreadPool.add_task(job)
	var start: int = Time.get_ticks_msec()
	while not WorkerThreadPool.is_task_completed(task):
		if Time.get_ticks_msec() - start > BUSY_WAIT_MS:
			for frame: int in 600:
				if WorkerThreadPool.is_task_completed(task):
					break
				await wait_process_frames(1)
			WorkerThreadPool.wait_for_task_completion(task)
			return false
		OS.delay_usec(500)
	WorkerThreadPool.wait_for_task_completion(task)
	return true


func test_proxy_built_on_worker_without_main_thread() -> void:
	var shared: Hd2dSeaShared = _shared_with_tree("t")
	var built: Array[Mesh] = []
	var done: bool = await _finishes_without_main_thread(
		func() -> void: built.append(shared.tree_shadow_mesh("t"))
	)
	assert_true(done, "后台线程现建替身不等主线程（主线程同步等区块任务时不死锁）")
	assert_eq(built.size(), 1)
	assert_not_null(built[0] if not built.is_empty() else null)


func test_main_thread_tree_paths_prebuild_proxy() -> void:
	var shared: Hd2dSeaShared = _shared_with_tree("t")
	var res: Resource = Resource.new()
	res.set_meta("chunk", {"trees": [{"mesh": "t"}]})
	shared.load_trees(res)
	assert_true(shared._shadow_proxies.has("t"), "无头同步载入时，主线程载树模型顺手建好替身")
	var other: Hd2dSeaShared = Hd2dSeaShared.new(Hd2dSeaChunkSource.new(CHUNKS))
	var chunk: Resource = Resource.new()
	chunk.set_meta("chunk", {"trees": [{"mesh": REAL_TREE}]})
	assert_eq(other.request_trees(chunk), [REAL_TREE] as Array[String])
	other.collect_tree(REAL_TREE, true)
	assert_true(other._shadow_proxies.has(REAL_TREE), "线程载入取回树模型时，主线程建好替身")


## 纯算的椭球与原先用 SphereMesh(6 段 × 3 环) 生成的所有非退化三角形逐角一致，阴影外形不变（NAV-23 的画面对照仍有效）。
func test_ellipsoid_matches_sphere_mesh() -> void:
	var box: AABB = AABB(Vector3(-0.4, 0.2, -0.3), Vector3(0.8, 1.2, 0.6))
	var mesh: ArrayMesh = Hd2dSeaShared.ellipsoid_around(box)
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radial_segments = 6
	sphere.rings = 3
	sphere.radius = 0.5
	sphere.height = 1.0
	var want: Array = sphere.get_mesh_arrays()
	var got: Array = mesh.surface_get_arrays(0)
	var want_points: PackedVector3Array = want[Mesh.ARRAY_VERTEX]
	var got_points: PackedVector3Array = got[Mesh.ARRAY_VERTEX]
	var want_index: PackedInt32Array = want[Mesh.ARRAY_INDEX]
	var got_index: PackedInt32Array = got[Mesh.ARRAY_INDEX]
	var corners: PackedVector3Array = PackedVector3Array()
	for start: int in range(0, want_index.size(), 3):
		var a: Vector3 = want_points[want_index[start]]
		var b: Vector3 = want_points[want_index[start + 1]]
		var c: Vector3 = want_points[want_index[start + 2]]
		if (b - a).cross(c - a).length() > 1e-6:
			corners.append_array(PackedVector3Array([a, b, c]))
	assert_eq(corners.size(), 108)
	assert_eq(got_index.size(), corners.size())
	var worst: float = 0.0
	for index: int in mini(got_index.size(), corners.size()):
		var expected: Vector3 = box.get_center() + corners[index] * box.size
		worst = maxf(worst, got_points[got_index[index]].distance_to(expected))
	assert_lt(worst, 1e-4, "逐角位置和绕序一致（正反面不变）")
