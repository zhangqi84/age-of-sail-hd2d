# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-090（RCW-0038）——海上选战斗目标确认后窗口卡死。海上叠层先释放全部区块，海战地形后台计算的
# 绑定参数成了区块资源的最后一个引用，任务回收时在引擎线程池里析构，主线程与工作线程全卡在引擎锁上。
# 改为主线程持有参数引用、等完任务再放掉；本用例守住这条约定（无头渲染下不一定能复现原卡死）。
extends GutTest


func test_main_thread_holds_compute_args_until_task_collected() -> void:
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
	terrain.set_process(false)
	terrain.build(classes, 2.5, root, Vector2i(2100, 358))
	while not terrain._loads.finished():
		await get_tree().process_frame
	terrain._start_compute()
	assert_gte(terrain._task, 0, "起了后台计算")
	assert_eq(terrain._compute_args.size(), 2, "主线程持有共用资源与区块资源")
	assert_true(terrain._compute_args[1] is Resource, "区块资源由主线程持有")
	terrain.set_process(true)
	await terrain.wait_built()
	assert_eq(terrain._compute_args.size(), 0, "任务回收后才放掉引用")
	assert_not_null(terrain.water, "远洋建出海面")
	terrain.free()


func test_clear_during_compute_releases_hold() -> void:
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
	terrain.set_process(false)
	terrain.build(classes, 2.5, root, Vector2i(2100, 358))
	while not terrain._loads.finished():
		await get_tree().process_frame
	terrain._start_compute()
	terrain.release()
	assert_eq(terrain._task, -1, "释放时等完后台任务")
	assert_eq(terrain._compute_args.size(), 0, "等完任务后放掉引用")
	terrain.free()
