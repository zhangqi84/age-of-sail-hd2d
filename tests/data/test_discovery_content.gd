# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
# 真实内容包的100个原版地点：期望取自研究 explore/types.json 与 sites.json（手抄计数和样本），
# 不取自转换器输出；未提供 NEWKOUKAI2_DATA 时 pending，不算通过。
extends GutTest


## ACC-M08-EXPLORE-C11
func test_real_discovery_table_has_100_original_sites_type_counts_and_samples() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty() or not PackFiles.exists(directory.path_join("tables/discoveries.json")):
		pending("未提供本批次生成的地点表")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var originals: PackedInt32Array = data.pool(&"discoveries", &"original")
	assert_eq(originals.size(), 100)
	# types.json：类型0..7各自的地点数。
	var expected_counts: PackedInt32Array = [11, 11, 31, 7, 18, 10, 9, 3]
	var counts: PackedInt32Array = []
	counts.resize(8)
	for ordinal: int in 100:
		var identifier: int = data.id_of(StringName("original:discovery:%d" % ordinal))
		assert_true(originals.has(identifier), "原版地点%d" % ordinal)
		var site: DiscoveryDef = data.discovery(identifier)
		assert_true(site.category >= 0 and site.category < 8)
		counts[site.category] += 1
	assert_eq(counts, expected_counts)
	# sites.json 难度样本：初始化域外的98/99为0，边界50/97与026。
	var samples: Dictionary = {0: 10, 26: 30, 49: 55, 50: 20, 97: 100, 98: 0, 99: 0}
	for ordinal: int in samples:
		var identifier: int = data.id_of(StringName("original:discovery:%d" % ordinal))
		var difficulty: int = samples[ordinal]
		assert_eq(data.discovery(identifier).difficulty, difficulty, "地点%d难度" % ordinal)
	assert_eq(data.discovery(data.id_of(&"original:discovery:98")).category, 0)
	assert_eq(data.discovery(data.id_of(&"original:discovery:99")).category, 0)
