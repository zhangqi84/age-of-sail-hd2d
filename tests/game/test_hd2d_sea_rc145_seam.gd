# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-145（RCW-0071）：皮耶特去亚历山大途中，海上画面左下角出现一块浅青色、边缘笔直的色块。
# 原因：第 0 列与第 8 列区块在大西洋接缝（x = 2160 / 0）一侧没有边距，靠近接缝时要与另一侧的同行块并排显示。
# 原来只在换块那一刻决定并排，另一块晚一步载好就一直隐藏，镜头露出区块外的背景（浅青色）；载入排序又按航向，
# 往南走时先载下方的块，常驻块数把接缝另一块挤掉；遮罩只认焦点所在块，不管接缝另一侧，所以也不盖。
extends GutTest

const ROW: int = 2


## 手工登记区块的地形：不跑 _process。
func _idle_terrain() -> Hd2dSeaTerrain:
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	terrain.set_process(false)
	add_child_autofree(terrain)
	return terrain


## 接缝两侧的块：第 0 列摆在 x = 0，第 8 列摆在它西边（-240），接缝一侧都没有边距。
func _seam_chunk(column: int, shown: bool) -> Hd2dSeaChunk:
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	chunk.chunk = Vector2i(column, ROW)
	var x: float = 0.0 if column == 0 else -float(Hd2dSeaChunkSource.CHUNK_W)
	chunk.core = Rect2(
		x, ROW * Hd2dSeaChunkSource.CHUNK_H, Hd2dSeaChunkSource.CHUNK_W, Hd2dSeaChunkSource.CHUNK_H
	)
	var margin: float = Hd2dSeaChunk.WATER_MARGIN
	chunk.rect = chunk.core.grow_individual(
		0.0 if column == 0 else margin, margin, margin if column == 0 else 0.0, margin
	)
	chunk.ground_mat = ShaderMaterial.new()
	chunk.water_mat = ShaderMaterial.new()
	chunk.visible = shown
	add_child_autofree(chunk)
	return chunk


func test_partner_loaded_after_switch_is_shown() -> void:
	var terrain: Hd2dSeaTerrain = _idle_terrain()
	var east: Hd2dSeaChunk = _seam_chunk(0, false)
	terrain._chunks = {Vector2i(0, ROW): {"state": "ready", "node": east}}
	terrain._show(Vector2i(0, ROW))
	assert_true(east.visible)
	var west: Hd2dSeaChunk = _seam_chunk(Hd2dSeaChunkSource.COLS - 1, false)
	terrain._chunks[Vector2i(Hd2dSeaChunkSource.COLS - 1, ROW)] = {"state": "ready", "node": west}
	terrain._update_visibility()
	assert_true(west.visible, "换块之后才载好的接缝另一块也并排显示（原来一直隐藏，露出浅青色背景）")
	var other: Hd2dSeaChunk = _seam_chunk(0, true)
	other.chunk = Vector2i(0, ROW + 1)
	other.core.position.y += Hd2dSeaChunkSource.CHUNK_H
	other.rect.position.y += Hd2dSeaChunkSource.CHUNK_H
	terrain._chunks[Vector2i(0, ROW + 1)] = {"state": "ready", "node": other}
	terrain._update_visibility()
	assert_false(other.visible, "不是接缝并排的块照旧隐藏")


func test_ready_near_seam_needs_partner_shown() -> void:
	var terrain: Hd2dSeaTerrain = _idle_terrain()
	var east: Hd2dSeaChunk = _seam_chunk(0, false)
	terrain._chunks = {Vector2i(0, ROW): {"state": "ready", "node": east}}
	terrain._show(Vector2i(0, ROW))
	var near: Vector2i = Vector2i(6, 340)
	assert_false(terrain.is_ready_at(near), "接缝另一块没载好：离接缝 6 格不算画得出来，照常盖遮罩")
	assert_true(terrain.is_ready_at(Vector2i(100, 340)), "离接缝远的照旧")
	var west: Hd2dSeaChunk = _seam_chunk(Hd2dSeaChunkSource.COLS - 1, false)
	terrain._chunks[Vector2i(Hd2dSeaChunkSource.COLS - 1, ROW)] = {"state": "ready", "node": west}
	assert_false(terrain.is_ready_at(near), "载好了但还没显示")
	terrain._update_visibility()
	assert_true(terrain.is_ready_at(near))
	terrain._chunks[Vector2i(Hd2dSeaChunkSource.COLS - 1, ROW)] = {"state": "missing"}
	assert_true(terrain.is_ready_at(near), "另一块判缺块时不等它")


func test_seam_partner_helper() -> void:
	var last: int = Hd2dSeaChunkSource.COLS - 1
	assert_eq(Hd2dSeaTerrain.seam_partner(Vector2i(0, ROW), Vector2(6, 340)), Vector2i(last, ROW))
	assert_eq(Hd2dSeaTerrain.seam_partner(Vector2i(0, ROW), Vector2(60, 340)), Vector2i(-1, -1))
	assert_eq(
		Hd2dSeaTerrain.seam_partner(Vector2i(last, ROW), Vector2(2155, 340)), Vector2i(0, ROW)
	)
	assert_eq(
		Hd2dSeaTerrain.seam_partner(Vector2i(last, ROW), Vector2(-5, 340)),
		Vector2i(0, ROW),
		"焦点按东西向环绕取模"
	)
	assert_eq(Hd2dSeaTerrain.seam_partner(Vector2i(3, ROW), Vector2(722, 340)), Vector2i(-1, -1))


## 低档只常驻 2 块：船在第 0 列靠近接缝、又靠近下一行、往南走，下一块载的是接缝另一侧的同行块。
func test_schedule_loads_seam_partner_first() -> void:
	var root: String = Hd2dSeaGround.chunk_root("", ArtResolver.new())
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	var partner: Vector2i = Vector2i(Hd2dSeaChunkSource.COLS - 1, ROW)
	if not source.has(partner) or not source.has(Vector2i(0, ROW + 1)):
		pending("需要海上区块数据")
		return
	var terrain: Hd2dSeaTerrain = _idle_terrain()
	terrain.source = source
	terrain.shared = Hd2dSeaShared.new(source)
	terrain.tier = Hd2dSeaQuality.LOW
	terrain._chunks = {Vector2i(0, ROW): {"state": "ready", "node": _seam_chunk(0, true)}}
	terrain._cur = Vector2i(0, ROW)
	terrain.set_focus_point(Vector2(6, 400))
	terrain.set_heading(Vector2(0, 1))
	terrain._schedule()
	assert_true(terrain._chunks.has(partner), "先载接缝另一侧的同行块")
	assert_false(terrain._chunks.has(Vector2i(0, ROW + 1)), "航向前方的下一行块排在它后面")
	terrain._chunks.erase(partner)


## 用户 2026-11-06 海上提速：自动航行航向在相邻方位间来回跳，排名靠后的两块不能跟着互换重载；真掉头才换。
func test_loaded_neighbours_stay_when_heading_jitters() -> void:
	var terrain: Hd2dSeaTerrain = _idle_terrain()
	var cw: float = Hd2dSeaChunkSource.CHUNK_W
	var ch: float = Hd2dSeaChunkSource.CHUNK_H
	# 第 3 列第 2 行块的东南角附近：东、南、东南三个邻块都在预载范围内
	terrain.focus = Vector2(cw * 4.0 - 10.0, ch * (ROW + 1) - 10.0)
	terrain.heading = Vector2(0.0, 1.0)
	var first: Array[Vector2i] = terrain._wanted()
	assert_eq(first.size(), Hd2dSeaQuality.RESIDENT[terrain.tier])
	assert_eq(first[1], Vector2i(3, ROW + 1), "往南：南边的块先载")
	for key: Vector2i in first:
		terrain._chunks[key] = {"state": "ready"}
	for heading: Vector2 in [Vector2(1.0, 1.0).normalized(), Vector2(0.0, 1.0)]:
		terrain.heading = heading
		var again: Array[Vector2i] = terrain._wanted()
		assert_eq(_sorted(again), _sorted(first), "相邻方位来回跳，已载入的块不换")
	terrain.heading = Vector2(1.0, 0.0)
	var turned: Array[Vector2i] = terrain._wanted()
	assert_true(Vector2i(4, ROW) in turned, "真转向东边才换上东边的块")
	terrain._chunks.clear()


func _sorted(keys: Array[Vector2i]) -> Array[Vector2i]:
	var copy: Array[Vector2i] = keys.duplicate()
	copy.sort()
	return copy
