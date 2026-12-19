# 需求：NAV-23（海上高档 60 帧）   验收：无（性能项，帧时间见 docs/release/perf.md）
# 出处：主导 2026-10-27 定：树本身不投影，改由椭球替身画阴影图（实测树投影约占 1 ms，林冠处画面差 0.24 灰阶）。
extends GutTest


func _chunk(tier: int) -> Hd2dSeaChunk:
	var shared: Hd2dSeaShared = Hd2dSeaShared.new(
		Hd2dSeaChunkSource.new("res://nonexistent_sea_chunks")
	)
	var tree: BoxMesh = BoxMesh.new()
	tree.size = Vector3(0.8, 1.2, 0.6)
	shared._trees["test_tree"] = tree
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	chunk._shared = shared
	chunk.tier = tier
	chunk.ground_mat = ShaderMaterial.new()
	chunk.water_mat = ShaderMaterial.new()
	chunk._build_trees(
		[
			{
				"mesh": "test_tree",
				"q": Vector4.ZERO,
				"c": Vector4.ZERO,
				"sectors": {Vector2i(0, 0): {}}
			}
		]
	)
	add_child_autofree(chunk)
	return chunk


func test_trees_cast_through_ellipsoid_proxy_only() -> void:
	var chunk: Hd2dSeaChunk = _chunk(Hd2dSeaQuality.HIGH)
	var entry: Dictionary = chunk._tree_secs[Vector2i(0, 0)]
	var trees: Array = entry["mmi"]
	var casters: Array = entry["shadow"]
	assert_eq(trees.size(), Hd2dSeaChunk.TREE_SPLIT * Hd2dSeaChunk.TREE_SPLIT)
	assert_eq(casters.size(), trees.size(), "每个树多实例配一个投影替身")
	var first: MultiMeshInstance3D = trees[0]
	var caster: MultiMeshInstance3D = casters[0]
	assert_eq(first.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "树本身不投影")
	assert_eq(caster.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "替身只画阴影图")
	assert_true(caster.visible, "高档投影")
	var proxy: ArrayMesh = caster.multimesh.mesh as ArrayMesh
	assert_not_null(proxy)
	var triangles: int = proxy.surface_get_array_index_len(0) / 3
	assert_eq(triangles, 36, "去掉两极的 12 个退化面")
	assert_eq(proxy.surface_get_array_len(0), 20, "三圈各六点，南北极各一点")
	# 六段的椭球横截面是六边形：一个方向顶到树的包围盒，另一个方向为其 cos 30° ≈ 0.87
	var box: AABB = proxy.get_aabb()
	var tree: Vector3 = Vector3(0.8, 1.2, 0.6)
	for axis: int in 3:
		assert_between(box.size[axis], tree[axis] * 0.85, tree[axis] + 1e-4, "椭球内切于树模型")


func test_proxy_follows_tree_instances_upload_and_release() -> void:
	var chunk: Hd2dSeaChunk = _chunk(Hd2dSeaQuality.HIGH)
	var bufs: Array[PackedFloat32Array] = []
	for part: int in Hd2dSeaChunk.TREE_SPLIT * Hd2dSeaChunk.TREE_SPLIT:
		var buf: PackedFloat32Array = PackedFloat32Array()
		if part == 3:
			buf.resize(32)
			buf.fill(0.0)
			buf[0] = 1.0
			buf[5] = 1.0
			buf[10] = 1.0
			buf[15] = 1.0
			buf[16] = 1.0
			buf[21] = 1.0
			buf[26] = 1.0
			buf[31] = 1.0
		bufs.append(buf)
	chunk.apply_trees(Vector2i(0, 0), bufs)
	var entry: Dictionary = chunk._tree_secs[Vector2i(0, 0)]
	var tree: MultiMeshInstance3D = entry["mmi"][3]
	var caster: MultiMeshInstance3D = entry["shadow"][3]
	assert_eq(tree.multimesh.instance_count, 2)
	assert_eq(caster.multimesh.instance_count, 2, "替身与树同一份实例数据")
	assert_eq(chunk.tree_instances(), 2, "树数只算树本身")
	chunk.release_far_trees(Vector2(100000, 100000))
	assert_eq(caster.multimesh.instance_count, 0, "释放时替身一起清空")


func test_low_tiers_hide_proxy() -> void:
	var chunk: Hd2dSeaChunk = _chunk(Hd2dSeaQuality.HIGH)
	chunk.set_tier(Hd2dSeaQuality.MEDIUM)
	var caster: MultiMeshInstance3D = chunk._tree_secs[Vector2i(0, 0)]["shadow"][0]
	assert_false(caster.visible, "中档树不投影（Hd2dSeaQuality.TREE_SHADOW）")
	var low: Hd2dSeaChunk = _chunk(Hd2dSeaQuality.LOW)
	var low_caster: MultiMeshInstance3D = low._tree_secs[Vector2i(0, 0)]["shadow"][0]
	assert_false(low_caster.visible)


## NAV-23：夜灯由区块着色器自己算，每块最多 MAX_LAMPS 盏；多了取离镜头焦点最近的，不报错。
func test_chunk_lamps_cap_at_max_and_keep_nearest_to_focus() -> void:
	var chunk: Hd2dSeaChunk = _chunk(Hd2dSeaQuality.HIGH)
	chunk.ground_mat.shader = Hd2dSeaShared.GROUND_SHADER
	chunk.water_mat.shader = Hd2dSeaShared.WATER_SHADER
	chunk.rect = Rect2(0, 0, 100, 100)
	var points: Array[Vector3] = []
	for index: int in Hd2dSeaChunk.MAX_LAMPS + 3:
		points.append(Vector3(10.0 + index * 5.0, 1.0, 20.0))
	points.append(Vector3(500.0, 1.0, 500.0))  # 离本块太远，不算
	var used: int = chunk.set_lamps(points, Vector3(0, 0, 20), Color("ff8c2a"), 2.5, 3.0)
	assert_eq(used, Hd2dSeaChunk.MAX_LAMPS, "多于上限时只取上限盏")
	for material: ShaderMaterial in [chunk.ground_mat, chunk.water_mat]:
		var count: int = material.get_shader_parameter("lamp_count")
		assert_eq(count, Hd2dSeaChunk.MAX_LAMPS)
		var lamps: PackedVector4Array = material.get_shader_parameter("lamps")
		assert_eq(lamps.size(), Hd2dSeaChunk.MAX_LAMPS)
		assert_almost_eq(lamps[0].x, 10.0, 1e-4, "离焦点最近的在前")
		assert_almost_eq(lamps[Hd2dSeaChunk.MAX_LAMPS - 1].x, 25.0, 1e-4, "第 4 近的那盏")
	assert_eq(chunk.set_lamps([], Vector3.ZERO, Color.WHITE, 2.5, 3.0), 0, "白天关灯")
	var off: int = chunk.ground_mat.get_shader_parameter("lamp_count")
	assert_eq(off, 0)
