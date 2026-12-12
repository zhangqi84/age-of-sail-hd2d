# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：线 8 两小时轮换夹具普查（主导 2026-11-22 派，门槛③）：每重建一次会话静态内存 +7.8 MB，逐圈涨的静态容器里
# Hd2dCityGrazing._mipmapped（键是贴图实例，原图与副本都被钉住）与 Hd2dCityMooredShips._warm（键带解析器实例号）
# 归线 1。改后两处都不随会话重建增长：mipmap 副本只弱引用原贴图、失效即清；港内船模按资源路径存一份。
extends GutTest

const ROUNDS: int = 8
const WALL: StringName = &"hd2d:city:south_europe:mat:wall_a"


## 模拟重建会话：每圈新建解析器、取同一张墙面贴图建 mipmap 副本，圈末放掉解析器与贴图；副本条数不涨，
## 静态内存在头几圈之后基本持平。
func test_mipmap_cache_does_not_grow_across_sessions() -> void:
	if ArtResolver.new().resolve(WALL, &"hd2d") == null:
		pending("墙面贴图 %s 没登记，跳过" % WALL)
		return
	var counts: Array[int] = []
	var memory: Array[float] = []
	for round_index: int in ROUNDS:
		_one_mipmap_round()
		Hd2dCityGrazing.prune()
		counts.append(Hd2dCityGrazing.cached_count())
		memory.append(Performance.get_monitor(Performance.MEMORY_STATIC))
	gut.p("NK2_CACHE mipmap 条数 %s" % str(counts))
	gut.p("NK2_CACHE 静态内存 %s" % str(memory))
	assert_true(counts[ROUNDS - 1] <= counts[0], "副本条数不随重建增长")
	var growth: float = memory[ROUNDS - 1] - memory[2]
	assert_lt(growth, 1024.0 * 1024.0, "第 3 圈之后静态内存增长不到 1 MB")


func _one_mipmap_round() -> void:
	var resolver: ArtResolver = ArtResolver.new()
	var texture: Texture2D = resolver.resolve(WALL, &"hd2d") as Texture2D
	if texture == null:
		return
	gut.p("NK2_CACHE 本圈贴图实例 %d" % texture.get_instance_id())
	var copy: Texture2D = Hd2dCityGrazing.mipmapped(texture)
	assert_not_null(copy, "建得出 mipmap 副本")
	assert_eq(Hd2dCityGrazing.mipmapped(texture), copy, "同一张图第二次取到同一个副本")


## 模拟重建会话：每圈新建解析器预热港内船模；预热条数不随重建增长（按资源路径只存一份）。
func test_moored_ship_warm_cache_does_not_grow() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	if Hd2dSceneDesc.section(rules, "moored_ships").is_empty():
		pending("city_props.json 没有 moored_ships，跳过")
		return
	var counts: Array[int] = []
	for round_index: int in ROUNDS:
		var resolver: ArtResolver = ArtResolver.new()
		Hd2dCityMooredShips.warm(resolver, rules)
		counts.append(Hd2dCityMooredShips.warmed_count())
	gut.p("NK2_CACHE 船模预热条数 %s" % str(counts))
	assert_eq(counts[ROUNDS - 1], counts[0], "预热条数不随重建增长")
	assert_lte(counts[0], 1, "一种港内船型只存一份")
