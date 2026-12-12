# 需求：REQ-M13-PRESENT   验收：无（RC-369 海战开场：海上持有当前区块文件、海战借用海上共用资源，主导 12-07 要求核释放时机与退回路径）
# RC-369 前，海上地形拼好区块就放掉区块文件，开海战时同一块不在资源缓存里，海战地形要等载入线程，静帧多停一百多毫秒。
# 改法：海上地形对拼好的块留着区块文件引用（info["held"]）；换块（_show）时只留新的当前块，别的放掉；卸块时随登记
# 一起放；离海、进港时海上视图连同地形释放，全部放掉。海战地形开战时借用海上视图建好的共用资源（弱引用登记，
# 不延长寿命），海上视图已释放时借不到，照旧自己载 shared.res、自建共用资源。
# 这里核：真区块拼好后当前块留着引用并在缓存里；换块只留当前块；卸块与地形释放后引用放掉；借用在对方释放后失效，
# 海战地形退回自己载 shared.res、自建一份，借得到时用的就是海上那一份。
extends GutTest


func _alive(ref: WeakRef) -> bool:
	var target: Variant = ref.get_ref()
	return target != null


func _idle_terrain() -> Hd2dSeaTerrain:
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	terrain.set_process(false)
	add_child_autofree(terrain)
	return terrain


func _fake_chunk(k: Vector2i) -> Hd2dSeaChunk:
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
	add_child_autofree(chunk)
	return chunk


## 真区块：拼好显示后，当前块的区块文件仍被持有、在资源缓存里（海战同一块直接命中）。
func test_ready_chunk_keeps_file_cached() -> void:
	var root: String = Hd2dSeaGround.chunk_root("", ArtResolver.new())
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	var lisbon: Vector2i = Hd2dSeaChunkSource.chunk_of(Vector2(118.5, 358.5))
	if not source.has(lisbon):
		pending("海上区块不在本检出；缺数据不计为通过")
		return
	var terrain: Hd2dSeaTerrain = Hd2dSeaTerrain.new()
	add_child_autofree(terrain)
	terrain.configure({"tier": Hd2dSeaQuality.LOW, "focus": Vector2i(118, 358)}, source)
	terrain.set_focus_point(Vector2(118.5, 358.5))
	var started: int = Time.get_ticks_msec()
	while terrain.current_chunk() != lisbon and Time.get_ticks_msec() - started < 15000:
		await wait_process_frames(1)
	assert_eq(terrain.current_chunk(), lisbon, "里斯本外海所在块载好并显示")
	var info: Dictionary = terrain._chunks.get(lisbon, {})
	assert_true(info.get("held") is Resource, "当前块留着区块文件引用")
	assert_true(ResourceLoader.has_cached(source.path(lisbon)), "区块文件在资源缓存里")
	assert_true(Hd2dSeaShared.reuse(source) == terrain.shared, "海上共用资源已登记，可借用")
	terrain.wait_idle()


## 换块只留新的当前块；卸块随登记放掉；地形释放（离海、进港）后全部放掉。
func test_held_files_released_on_switch_unload_and_free() -> void:
	var terrain: Hd2dSeaTerrain = _idle_terrain()
	var a: Vector2i = Vector2i(1, 3)
	var b: Vector2i = Vector2i(2, 3)
	var res_a: Resource = Resource.new()
	var res_b: Resource = Resource.new()
	var ref_a: WeakRef = weakref(res_a)
	var ref_b: WeakRef = weakref(res_b)
	terrain._chunks = {
		a: {"state": "ready", "node": _fake_chunk(a), "held": res_a},
		b: {"state": "ready", "node": _fake_chunk(b), "held": res_b},
	}
	res_a = null
	res_b = null
	terrain._show(a)
	assert_true(_alive(ref_a), "当前块留着")
	assert_false(_alive(ref_b), "换块：别的块放掉")
	terrain._show(b)
	assert_false(_alive(ref_a), "再换块：原当前块放掉")
	var res_c: Resource = Resource.new()
	var ref_c: WeakRef = weakref(res_c)
	var info_b: Dictionary = terrain._chunks[b]
	info_b["held"] = res_c
	res_c = null
	info_b = {}
	terrain._unload(b)
	assert_false(_alive(ref_c), "卸块：随登记放掉")
	var res_d: Resource = Resource.new()
	var ref_d: WeakRef = weakref(res_d)
	terrain._chunks[a] = {"state": "ready", "node": _fake_chunk(a), "held": res_d}
	res_d = null
	terrain._chunks = {}
	assert_false(_alive(ref_d), "地形释放登记（离海、进港时海上视图连同地形释放）后放掉")


## 海上共用资源只按弱引用登记：海上视图释放后借不到，不延长寿命。
func test_borrow_lapses_after_sea_shared_freed() -> void:
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new("res://__rc369_missing__")
	var shared: Hd2dSeaShared = Hd2dSeaShared.new(source)
	shared.ground_layers = Texture2DArray.new()
	Hd2dSeaShared.remember(shared)
	assert_true(Hd2dSeaShared.reuse(source) == shared, "海上那份活着：借得到")
	var ref: WeakRef = weakref(shared)
	shared = null
	assert_false(_alive(ref), "登记不延长寿命")
	assert_null(Hd2dSeaShared.reuse(source), "海上那份已释放：借不到")


## 海战地形：借得到时用海上那一份；借不到时自己载 shared.res、自建一份。
func test_battle_terrain_borrows_or_falls_back() -> void:
	var art: ArtResolver = ArtResolver.new()
	var root: String = Hd2dSeaGround.chunk_root("", art)
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	var cell: Vector2i = Vector2i(2100, 358)
	if root.is_empty() or not source.has(Hd2dSeaChunkSource.chunk_of(Vector2(cell))):
		pending("海上区块不在本检出；缺数据不计为通过")
		return
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	# 借不到：自建一份。
	Hd2dSeaShared._built.erase(source.shared_path())
	var alone: BattleTerrain = BattleTerrain.new()
	alone.art = art
	add_child_autofree(alone)
	alone.build(classes, 2.5, root, cell)
	var own: Variant = alone._compute_args[0] if not alone._compute_args.is_empty() else null
	assert_true(own is Hd2dSeaShared, "借不到时自己载 shared.res、自建共用资源")
	await alone.wait_built()
	# 借得到：用海上那一份，不载 shared.res。
	var sea: Hd2dSeaShared = Hd2dSeaShared.new(source)
	assert_true(sea.load_all(), "前提：海上共用资源建得出")
	Hd2dSeaShared.remember(sea)
	var borrowed: BattleTerrain = BattleTerrain.new()
	borrowed.art = art
	add_child_autofree(borrowed)
	borrowed.build(classes, 2.5, root, cell)
	var used: Variant = borrowed._compute_args[0] if not borrowed._compute_args.is_empty() else null
	var same: bool = is_same(used, sea)
	assert_true(same, "用的就是海上那一份")
	await borrowed.wait_built()
	Hd2dSeaShared._built.erase(source.shared_path())
