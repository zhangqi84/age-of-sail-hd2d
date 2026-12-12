# 需求：REQ-M13-PRESENT   验收：无（RC-454：#1762 复验偶发 Parameter "m" is null 与 DummyMesh 泄漏，主导 12-05 定方案甲）
# 无头的空渲染器 RID 表不是线程安全的。海战视图开战时 configure 先建地形（经 Hd2dThreadedLoads 读带网格的海图区块），
# 同一次调用里接着在主线程建船的公告板，载入线程与主线程同时建网格会偶发弄乱 RID 表。
# 修法：无头时 Hd2dThreadedLoads 在主线程同步载入（判据同海上地形 Hd2dSeaTerrain._sync_loads）；正式渲染器照旧走载入线程。
# 这里核：无头时海战地形建图不发引擎线程载入请求、载入当场就绪，并照常建出地形；同步模式取回结果与请求同序。
#
# RC-369 改口径（12-07）：原断言“建图后载入还挂着（pending）”只是旁证：同步载入在 request 里当场做完，结果留到下一帧
# _process 才取。RC-369 让建图在载入已就绪时当场取回并起后台计算（正式渲染器下缓存命中同理），载入记录随即清空，
# pending 不再成立。本用例真正守的是“无头不对区块文件发引擎线程载入请求”，改为直接核 shared.res 与本战场区块
# 两个路径的线程载入状态都是 INVALID_RESOURCE（从未请求过），守的东西不变。
# 无头下“当场起算”走的路：Hd2dThreadedLoads.sync 在主线程 ResourceLoader.load 读区块 → 同一调用里在主线程
# 借用或建 Hd2dSeaShared（贴图数组与网格都在主线程建）→ 才派 BattleTerrainJob.compute 到线程池；该任务只做
# PNG 解码、浮点场与 Image 运算，不建网格、不碰 RID（与 RC-369 前相同，只是提前一帧起算）。RC-454 的现象是载入线程
# 读带网格的区块与主线程建网格相撞，这条路上载入线程根本没参与，所以不会复现。
extends GutTest


func test_headless_battle_terrain_loads_on_main_thread() -> void:
	assert_true(Hd2dSeaTerrain._sync_loads(), "前提：GUT 在无头下跑")
	var art: ArtResolver = ArtResolver.new()
	var root: String = Hd2dSeaGround.chunk_root("", art)
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	if root.is_empty() or not PackFiles.exists(source.shared_path()):
		pending("没有海图区块数据")
		return
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	var terrain: BattleTerrain = BattleTerrain.new()
	terrain.art = art
	add_child(terrain)
	terrain.build(classes, 2.5, root, Vector2i(2100, 358))
	assert_true(terrain._loads.sync, "无头时海战地形的载入走同步")
	# RC-369：同步载入当场就绪，建图时就取回结果并起后台计算（不再等下一帧）。
	assert_false(terrain._loads.pending(), "同步载入当场就绪并已取回")
	assert_true(terrain._task >= 0 or terrain.is_ready(), "建图当场起算")
	var chunk: Vector2i = Hd2dSeaChunkSource.chunk_of(Vector2(2100, 358) + Vector2(0.5, 0.5))
	for path: String in [source.shared_path(), source.path(chunk)]:
		assert_eq(
			ResourceLoader.load_threaded_get_status(path),
			ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,
			"没有对 %s 发引擎线程载入请求" % path.get_file()
		)
	await terrain.wait_built()
	assert_not_null(terrain.water, "照常建出海面")
	terrain.free()


func test_sync_collect_returns_in_request_order_and_clears() -> void:
	var loads: Hd2dThreadedLoads = Hd2dThreadedLoads.new()
	loads.sync = true
	var wanted: PackedStringArray = [
		"res://content/duel/placeholder/disc.png", "res://content/duel/placeholder/tray.png"
	]
	loads.request(wanted)
	assert_true(loads.pending())
	assert_true(loads.finished())
	var got: Array[Resource] = loads.collect()
	assert_eq(got.size(), 2, "与请求同数")
	assert_eq(got[0].resource_path, wanted[0], "与请求同序")
	assert_eq(got[1].resource_path, wanted[1], "与请求同序")
	assert_false(loads.pending(), "取回后清空")
	assert_eq(loads.collect().size(), 0, "再取为空")
