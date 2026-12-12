# 需求：REQ-M13-PRESENT   验收：无（RC-369 海战开场：区块资源已在缓存里时建图当场起算，主导 12-07 要求两条路各断言一次）
# Hd2dThreadedLoads 在正式渲染器下（sync = false）：整组路径都在资源缓存里时直接在主线程取缓存、当场就绪，不发线程
# 载入请求（取缓存不读盘）；只要有一条不在缓存里，整组照旧发线程载入请求，读盘留在载入线程，不带回主线程。
extends GutTest

const CACHED: String = "res://game/views/hd2d/duel/duel_sword_trail.gdshader"
const UNCACHED: String = "res://addons/gut/gui/EditorRadioButton.tres"


func test_all_cached_takes_from_cache_on_main_thread() -> void:
	var held: Resource = load(CACHED)
	assert_true(ResourceLoader.has_cached(CACHED), "前提：资源在缓存里")
	var loads: Hd2dThreadedLoads = Hd2dThreadedLoads.new()
	loads.sync = false
	loads.request(PackedStringArray([CACHED]))
	assert_true(loads.finished(), "整组在缓存里：当场就绪")
	assert_eq(
		ResourceLoader.load_threaded_get_status(CACHED),
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,
		"没有发线程载入请求"
	)
	var got: Array[Resource] = loads.collect()
	assert_eq(got.size(), 1)
	assert_same(got[0], held, "取到的就是缓存里那一份")
	assert_false(loads.pending(), "取回后清空")


func test_any_uncached_keeps_threaded_request() -> void:
	var held: Resource = load(CACHED)
	if ResourceLoader.has_cached(UNCACHED):
		pending("前提不成立：%s 已在缓存里" % UNCACHED)
		return
	var loads: Hd2dThreadedLoads = Hd2dThreadedLoads.new()
	loads.sync = false
	loads.request(PackedStringArray([CACHED, UNCACHED]))
	assert_ne(
		ResourceLoader.load_threaded_get_status(UNCACHED),
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,
		"有一条不在缓存里：整组照旧发线程载入请求"
	)
	var got: Array[Resource] = loads.collect()
	assert_eq(got.size(), 2)
	assert_same(got[0], held)
	assert_not_null(got[1], "线程载入取回")
	assert_false(loads.pending(), "取回后清空")
