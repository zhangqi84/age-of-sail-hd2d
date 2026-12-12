# 需求：HD-2D 海战海面（docs/art/hd2d-battle-coast-paintings.md §5）   验收：无（RC-419 回归）
# 出处：陆地在左右的海战近岸，浅水带与浪线是一条笔直的竖向青绿带。离岸距离按规则六边格算，纵向格边几乎是直线。
# 绘制岸图海战给离岸距离加按世界坐标取值的低频扭曲，浅水带宽度与潟湖色饱和度略收；海上航行与港内不设，照旧。
extends GutTest


func test_defaults_leave_sea_and_harbor_unchanged() -> void:
	var code: String = Hd2dSeaShared.WATER_SHADER.code
	assert_string_contains(code, "uniform float shore_warp = 0.0;", "默认不扭")
	assert_string_contains(code, "uniform float lagoon_width = 1.0;", "默认宽度照旧")
	assert_string_contains(code, "uniform float lagoon_sat = 1.0;", "默认饱和度照旧")
	assert_string_contains(code, "uniform float shore_soft = 0.0;", "默认硬边浅水带照旧")
	assert_string_contains(code, "if (shore_soft > 0.0) {", "不开时不走渐隐")
	assert_string_contains(code, "uniform float shore_lines = 1.0;", "默认浪线照旧")
	assert_string_contains(code, "if (shore_warp <= 0.0) {", "不扭时扭曲量为 0")
	var from: int = code.find("float shore_bend(")
	var body: String = code.substr(from, code.find("\n}\n", from) - from)
	assert_gt(body.length(), 0, "有扭曲函数")
	assert_false(body.contains("time") or body.contains("TIME"), "扭曲只按世界坐标取值，不随时间变")
	for path: String in [
		"res://game/views/hd2d/sea/runtime/hd2d_sea_chunk.gd",
		"res://game/views/hd2d/city/hd2d_city_harbor.gd",
	]:
		var source: String = (load(path) as GDScript).source_code
		for key: String in [
			"shore_warp", "lagoon_width", "lagoon_sat", "shore_soft", "shore_band", "apply_shore"
		]:
			assert_false(source.contains(key), "%s 不设 %s" % [path, key])


func test_battle_converts_cells_to_world_units() -> void:
	var look: BattleWaterLook = (
		BattleWaterLook
		. from_desc(
			{
				"shore_warp": 0.4,
				"shore_wave": 2.0,
				"lagoon_width": 0.9,
				"lagoon_sat": 0.7,
				"shore_soft": 1.2,
				"shore_band": 0.6,
			}
		)
	)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dSeaShared.WATER_SHADER
	look.apply_shore(material, 2.5)
	assert_almost_eq(_param(material, "shore_warp"), 1.0, 0.0001, "0.4 格")
	assert_almost_eq(_param(material, "shore_warp_freq"), 0.2, 0.0001, "波长 2 格")
	assert_almost_eq(_param(material, "lagoon_width"), 0.9, 0.0001)
	assert_almost_eq(_param(material, "lagoon_sat"), 0.7, 0.0001)
	assert_almost_eq(_param(material, "shore_soft"), 3.0, 0.0001, "外缘淡出 1.2 格")
	assert_almost_eq(_param(material, "shore_band"), 0.6, 0.0001)


func test_only_painted_battles_apply_shore() -> void:
	var script: GDScript = load("res://game/views/hd2d/battle/battle_terrain.gd")
	var source: String = script.source_code
	var at: int = source.find("water_look.apply_shore(")
	assert_gt(at, 0, "海战建海面时套用")
	var guard: int = source.rfind('land_desc.get("profile", "") == "painted"', at)
	assert_gt(guard, at - 120, "只在绘制岸图时套用")


func _param(material: ShaderMaterial, key: String) -> float:
	var value: float = material.get_shader_parameter(key)
	return value


func test_paint_edge_warp_keeps_sea_cells_clear() -> void:
	var code: String = BattleCoastPaint.SHADER.code
	assert_string_contains(code, "uniform float edge_warp = 0.0;", "默认不扭")
	assert_string_contains(
		code, "sea_clear + edge_warp * (bend * 0.5 + 0.5)", "淡入起点只往内陆挪，规则海格上仍完全透明"
	)
	var from: int = code.find("float edge_bend(")
	var body: String = code.substr(from, code.find("\n}\n", from) - from)
	assert_false(body.contains("time") or body.contains("TIME"), "只按世界坐标取值")
	var look: BattleWaterLook = BattleWaterLook.from_desc({"edge_warp": 0.5})
	assert_almost_eq(look.edge_warp, 0.15, 0.0001, "幅度上限 0.15 格：再往内陆地面高出水面")
