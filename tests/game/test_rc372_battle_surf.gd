# 需求：HD-2D 海战海面（docs/art/hd2d-battle-coast-paintings.md §5）   验收：无（RC-372 回归）
# 出处：海战近岸约一格宽的浅水铺满白色碎块：岸图收进规则陆地格，外圈海面按规则陆地算离岸距离一律为 0，
# 贴岸碎浪整圈命中。海战绘制岸图改按画出来的岸线量（depth_tex 的 G）；海上航行与港内不开开关，照旧。
extends GutTest


func test_surf_measured_from_painted_coast() -> void:
	var ring: float = BattleSurf.offshore(0.5, 0.0, 2.5)
	assert_gt(ring, 0.18, "收进圈内（规则岸边）已离画的岸线超过碎浪最宽 0.18")
	assert_almost_eq(BattleSurf.offshore(2.0, 1.0, 2.5), 0.0, 0.0001, "画的陆地上为 0")
	assert_lt(BattleSurf.offshore(0.5, 0.45, 2.5), 0.18, "贴着画的岸线仍有一道细边")
	assert_gt(BattleSurf.offshore(-2.0, -0.1, 2.5), 1.0, "外海")


func test_switch_is_off_by_default() -> void:
	var code: String = Hd2dSeaShared.WATER_SHADER.code
	assert_string_contains(code, "uniform bool surf_own = false;", "海上与港内默认不开")
	assert_string_contains(code, "if (!surf_own ||", "不开时直接用原来的离岸距离")
	for path: String in [
		"res://game/views/hd2d/sea/runtime/hd2d_sea_chunk.gd",
		"res://game/views/hd2d/city/hd2d_city_harbor.gd",
	]:
		assert_false((load(path) as GDScript).source_code.contains("surf_own"), path)
