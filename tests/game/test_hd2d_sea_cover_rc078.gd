# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-078（Codex RCW-0033，Windows RC1）：海上航行途中没有进港，整屏被深蓝载入遮罩盖住约 20 秒，
# 日志 NK2_SEA_COVER_TIMEOUT at=(345, 404)。原因：地形按船 2×2 占地的中心（格 +1，y = 405）换到下一行区块、
# 把旗舰格（y = 404）所在的块隐藏了，遮罩却只认旗舰格所在的块，就一直盖着。
extends GutTest


func _terrain_at(focus: Vector2) -> Hd2dSeaTerrain:
	var root: String = Hd2dSeaGround.chunk_root("", ArtResolver.new())
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	add_child_autofree(terrain)
	terrain.configure({"tier": Hd2dSeaQuality.LOW, "focus": Vector2i(focus)}, source)
	terrain.set_focus_point(focus)
	return terrain


## 手工登记区块的地形：不跑 _process（没有区块源，不载入）。
func _idle_terrain() -> Hd2dSeaTerrain:
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	terrain.set_process(false)
	add_child_autofree(terrain)
	return terrain


func _fake_chunk(k: Vector2i, shown: bool) -> Hd2dSeaChunk:
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	chunk.chunk = k
	var core: Rect2 = Rect2(
		k.x * Hd2dSeaChunkSource.CHUNK_W,
		k.y * Hd2dSeaChunkSource.CHUNK_H,
		Hd2dSeaChunkSource.CHUNK_W,
		Hd2dSeaChunkSource.CHUNK_H
	)
	chunk.core = core
	chunk.rect = core.grow(Hd2dSeaChunk.WATER_MARGIN)
	chunk.visible = shown
	add_child_autofree(chunk)
	return chunk


## 旗舰格在块边上一格、焦点已换到下一块：显示中的块边距盖得住，就算画得出来，不盖遮罩。
func test_flagship_cell_on_chunk_edge_counts_as_ready() -> void:
	var terrain: Hd2dSeaTerrain = _idle_terrain()
	var upper: Hd2dSeaChunk = _fake_chunk(Vector2i(1, 2), false)
	var lower: Hd2dSeaChunk = _fake_chunk(Vector2i(1, 3), true)
	terrain._chunks = {
		Vector2i(1, 2): {"state": "ready", "node": upper},
		Vector2i(1, 3): {"state": "ready", "node": lower},
	}
	terrain._cur = Vector2i(1, 3)
	assert_true(terrain.is_ready_at(Vector2i(345, 404)), "RC-078：旗舰格 y=404，焦点 y=405 已换块")
	assert_true(terrain.is_ready_at(Vector2i(345, 420)), "显示中的块内")
	assert_false(terrain.is_ready_at(Vector2i(345, 370)), "离显示中块的边不到 READY_MARGIN 格、所在块又没显示")
	var far: Hd2dSeaTerrain = _idle_terrain()
	far._chunks = {Vector2i(1, 2): {"state": "ready", "node": _fake_chunk(Vector2i(1, 2), false)}}
	assert_false(far.is_ready_at(Vector2i(345, 404)), "没有显示中的块时仍要盖")


## 遮罩超时的退路：改显示离焦点最近的已载区块，并能打出各块状态。
func test_show_nearest_switches_to_closest_ready_chunk() -> void:
	var terrain: Hd2dSeaTerrain = _idle_terrain()
	var near: Hd2dSeaChunk = _fake_chunk(Vector2i(1, 2), false)
	var far: Hd2dSeaChunk = _fake_chunk(Vector2i(3, 2), false)
	terrain._chunks = {
		Vector2i(1, 2): {"state": "ready", "node": near},
		Vector2i(3, 2): {"state": "ready", "node": far},
		Vector2i(1, 3): {"state": "loading"},
	}
	terrain.focus = Vector2(346, 405)
	assert_eq(terrain.show_nearest(), str(Vector2i(1, 2)))
	assert_true(near.visible, "最近的已载块显示出来")
	assert_false(far.visible)
	assert_string_contains(terrain.describe(), "loading")
	# 假的载入中登记没有任务号，留着会让地形退出时 wait_idle 去等它（读不到 task 键报错、GUT 分片非零退出）
	terrain._chunks.erase(Vector2i(1, 3))
	var empty: Hd2dSeaTerrain = _idle_terrain()
	assert_eq(empty.show_nearest(), "", "没有已载块时不切")


## 遮罩：盖久了显示“正在载入”，超时强制揭开且载好之前不再盖回，载好后留 hold_frames 帧再揭。
func test_loading_cover_shows_text_then_times_out() -> void:
	var cover: Hd2dSeaLoadingCover = Hd2dSeaLoadingCover.new()
	add_child_autofree(cover)
	cover.set_text("正在载入……")
	cover.text_delay = 0.05
	cover.timeout_ms = 60
	assert_eq(cover.step(true, false), Hd2dSeaLoadingCover.Step.NONE)
	assert_true(cover.visible, "画不出来时盖上")
	cover._process(0.01)
	assert_false(cover.label.visible, "刚盖上不显示文字")
	cover._process(0.1)
	assert_true(cover.label.visible, "盖久了显示正在载入")
	# 按墙钟等（无头 GUT 的帧时间不是真实时间，wait_seconds 可能先到）
	var started: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 100:
		await wait_process_frames(1)
	assert_eq(cover.step(true, false), Hd2dSeaLoadingCover.Step.TIMED_OUT, "超时强制揭开")
	assert_false(cover.visible)
	assert_eq(cover.step(true, false), Hd2dSeaLoadingCover.Step.NONE)
	assert_false(cover.visible, "超时后到载好之前不再盖回")
	cover.hold_frames = 1
	cover.reset_timer()
	cover.hold()
	assert_eq(cover.step(false, false), Hd2dSeaLoadingCover.Step.NONE, "载好后再留一帧")
	assert_eq(cover.step(false, false), Hd2dSeaLoadingCover.Step.REVEALED)
	assert_false(cover.visible)
	assert_false(cover.label.visible, "揭开后文字收起")


## 真区块：焦点在 (346, 405)（旗舰格 (345, 404) 的 2×2 中心）载好后，旗舰格算画得出来。
func test_real_chunks_ready_at_row_edge() -> void:
	var root: String = Hd2dSeaGround.chunk_root("", ArtResolver.new())
	if not Hd2dSeaChunkSource.new(root).has(Vector2i(1, 3)):
		pending("海上区块不在本检出；缺数据不计为通过")
		return
	var terrain: Hd2dSeaTerrain = _terrain_at(Vector2(346, 405))
	var started: int = Time.get_ticks_msec()
	while terrain.current_chunk() != Vector2i(1, 3) and Time.get_ticks_msec() - started < 15000:
		await wait_process_frames(1)
	assert_eq(terrain.current_chunk(), Vector2i(1, 3), "焦点所在块载好并显示")
	assert_true(terrain.is_ready_at(Vector2i(345, 404)), "旗舰格所在块已隐藏，但显示中的块盖得住")
	terrain.wait_idle()  # 正在后台拼的邻块等完再释放，不留孤儿节点
