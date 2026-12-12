# 验收：无（C2-1 测试基类自检：HdReleaseTest 打开发布特性、严格模式缺图分组、用例后还原）
# 发布特性打开后，美术解析默认严格、名表用现代字库；严格模式下“用原版图”判失败，
# 索引里无键的缺图只记录；用例结束后三处特性查询还原成引擎原值。
extends HdReleaseTest


func test_release_features_on_inside_case() -> void:
	var art_on: bool = ArtResolver.feature_probe.call(ArtResolver.RELEASE_FEATURE)
	var view_on: bool = ViewSet.feature_probe.call(ArtResolver.RELEASE_FEATURE)
	var skin_on: bool = UiSkin.feature_probe.call(ArtResolver.RELEASE_FEATURE)
	assert_true(art_on, "美术解析看到 art_release")
	assert_true(view_on, "视图选择看到 art_release")
	assert_true(skin_on, "界面皮肤看到 art_release")
	assert_true(ArtResolver.new().strict, "新建的美术解析默认严格")
	assert_true(OriginalNameTables.new().use_modern_glyphs, "名表随发布特性只用现代字库")


func test_strict_missing_groups_classic_and_unindexed() -> void:
	var art: ArtResolver = ArtResolver.new()
	var classic: Resource = art.resolve(&"c2_probe_classic", &"classic")
	var absent: Resource = art.resolve(&"c2_probe_absent_key", &"hd2d")
	assert_null(classic, "严格模式不读原版图")
	assert_null(absent, "索引里没有的键取不到")
	var found: Dictionary = strict_missing()
	var blocking: Array[Dictionary] = found["blocking"]
	var unindexed: Array[Dictionary] = found["unindexed"]
	assert_eq(blocking.size(), 1, "用原版图判失败")
	assert_eq(str(blocking[0].get("id", "")), "c2_probe_classic")
	assert_eq(unindexed.size(), 1, "索引里无键只记录")
	assert_eq(str(unindexed[0].get("id", "")), "c2_probe_absent_key")
	var fixture: ArtResolver = ArtResolver.new("user://c2_none", "user://c2_none")
	assert_null(fixture.resolve(&"c2_probe_fixture", &"hd2d"))
	var again: Dictionary = strict_missing()
	var again_blocking: Array[Dictionary] = again["blocking"]
	var again_unindexed: Array[Dictionary] = again["unindexed"]
	assert_eq(again_blocking.size() + again_unindexed.size(), 2, "夹具目录的缺图不计入")
	# 反例已核对：把记录点挪到末尾，免得基类在本用例后把故意造的缺图判成失败。
	_hd_diagnostics_mark = Diagnostics.history().size()


func test_indexed_key_counts_as_indexed() -> void:
	var assets: Dictionary = _hd_index_assets("shared")
	assert_false(assets.is_empty(), "shared 索引读得到")
	var key: String = str(assets.keys()[0])
	assert_true(indexed({"id": key, "requested": "hd2d", "reason": "missing"}), "shared 有键算已入索引")
	assert_false(indexed({"id": "c2_probe_absent_key", "requested": "hd2d", "reason": "missing"}))


func test_probes_restored_after_case() -> void:
	# 基类 before_each 保存的是引擎原值：还原后核对，再重新打开发布特性（返回值丢弃，原值仍由基类保管）。
	restore_release(_hd_saved_probes)
	var art_on: bool = ArtResolver.feature_probe.call(ArtResolver.RELEASE_FEATURE)
	assert_false(art_on, "还原后源码运行不带 art_release")
	assert_false(ArtResolver.new().strict, "还原后美术解析不严格")
	use_release()
