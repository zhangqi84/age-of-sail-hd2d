# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：线 6 10-25 实测——在 WorkerThreadPool 里 ResourceLoader.load 每次留下一个引擎内部 RefCounted；
# BattleTerrain 原在后台线程载入共用资源与区块，海战每场漏 2 个。改为主线程发起分线程载入，后台只做计算。
extends GutTest

const ROUNDS: int = 4


func test_building_battle_terrain_repeatedly_does_not_grow_objects() -> void:
	var art: ArtResolver = ArtResolver.new()
	var root: String = Hd2dSeaGround.chunk_root("", art)
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	if root.is_empty() or not PackFiles.exists(source.shared_path()):
		pending("没有海图区块数据")
		return
	# 大西洋中部远洋（全是海）：只建海面，走完整的载入与后台计算。
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	await _round(classes, root, art)
	var before: int = await _objects()
	for round_index: int in ROUNDS:
		await _round(classes, root, art)
	var growth: int = await _objects() - before
	assert_lt(growth, ROUNDS, "开战再撤出 %d 次，对象数不随场次增长（增量 %d）" % [ROUNDS, growth])


func _round(classes: PackedByteArray, root: String, art: ArtResolver) -> void:
	var terrain: BattleTerrain = BattleTerrain.new()
	terrain.art = art
	add_child(terrain)
	terrain.build(classes, 2.5, root, Vector2i(2100, 358))
	await terrain.wait_built()
	assert_not_null(terrain.water, "远洋建出海面")
	terrain.free()


func _objects() -> int:
	for frame: int in 3:
		await get_tree().process_frame
	return int(Performance.get_monitor(Performance.OBJECT_COUNT))
