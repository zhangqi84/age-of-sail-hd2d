# 需求：HD-2D 海战海面与岸图（docs/art/hd2d-battle-coast-paintings.md §5）   验收：无（RC-424 回归）
# 出处：RC-419 补拍北岸时见两处，对拍确认 RC-419 前就有。① 岸图拐角（北岸西端拐向侧岸）靠侧边约半格，从崖顶到
# 崖脚一整条平涂沙色，成一团竖向米黄（RC-308 #1611 的侧岸沙色过渡）；n2 崖脚沿圆角绕过去成一个尖角加一团灰白。
# ② 直岸外侧一排等宽、等亮、等距的白色碎浪点连成直线（RC-372 #1609 按规则格量的离岸距离岸直它就直）。
# 修法：侧岸只留约 0.2 格细沙边、沙带带内陆图明暗、边界噪声改细；朝向转过去的岸刚性取图；侧岸透明度淡入段加宽并按
# 世界坐标噪声扭动；地面在岸线距离约 1.3 格内留在水面下（原来 0.15 格起抬出水面，半透明处露出规则陆格的直边绿地）。
# 碎浪跟岸图边缘同一份扭动、加小扰动、沿岸成簇留空、宽度随沿岸变化、斑点有深有浅。海上航行与港内不开 surf_own，照旧。
extends GutTest


## 错开处（含侧岸）：内陆图在规则岸线外侧约 0.05 格就完全回来，只留约 0.2 格细沙边；阈值不随朝向变，拐点不出尖。
func test_side_shore_keeps_only_thin_sand_rim() -> void:
	assert_almost_eq(BattleCoastPaint.side_rim(0.05), 1.0, 0.0001, "规则岸线内 0.05 格已是内陆图")
	assert_almost_eq(BattleCoastPaint.side_rim(-0.15), 0.0, 0.0001, "沙边只在岸线外 0.2 格内")
	var code: String = BattleCoastPaint.SHADER.code
	assert_string_contains(
		code,
		"float rim = smoothstep(0.35, 0.55, d + coast_shift + side_bend * side_warp * 0.5);",
		"着色器与 side_rim 同一算法，阈值不含朝向"
	)
	assert_string_contains(
		code, "float side_bend = edge_bend(p + vec2(31.7, 12.9));", "拐点两边同一份世界坐标噪声"
	)
	assert_string_contains(code, "uniform float side_warp = 0.3;", "侧岸扭动约 0.3 格")
	assert_string_contains(code, "sand *= clamp(lit, 0.7, 1.15);", "沙带带内陆图明暗")
	assert_false(code.contains("noise(cells * 2.3)"), "边界不再用 2.3 的低频噪声")


## 朝向转过去的岸（侧岸、拐角）刚性取图，不再按规则岸线距离把崖脚、浪带沿圆角绕过去（n2 尖角）。
func test_turned_shore_samples_rigidly() -> void:
	var code: String = BattleCoastPaint.SHADER.code
	assert_string_contains(
		code, "float ax = mix(rule, a, max(smoothstep(0.6, 1.2, depth), 1.0 - same));", "转过去的岸取刚性坐标"
	)
	assert_lt(code.find("float same = "), code.find("float ax = "), "same 先算")


## 侧岸透明度淡入段加宽扭动：起点只往内陆挪，规则海格上仍完全透明（sea_leaks 照旧）。
func test_side_fade_only_moves_inland() -> void:
	var code: String = BattleCoastPaint.SHADER.code
	assert_string_contains(
		code, "float side_fade = (1.0 - same) * (1.0 - smoothstep(0.9, 1.5, d));"
	)
	assert_string_contains(
		code,
		"sea_clear + edge_warp * (bend * 0.5 + 0.5) + side_fade * side_warp * (side_shift * 0.5 + 0.5),",
		"起点加的都是非负量"
	)
	assert_string_contains(code, "ALPHA = max(alpha, foam_alpha) * smoothstep(sea_clear, 0.0, d);")


## 地面在岸图淡入段（侧岸最宽到约 0.9 格）以内都在水面下：岸图半透明处底下是海面，不露规则陆格的直边地面；
## 水下坡（透过海面看到的浅水色）位置不变。
func test_ground_stays_under_water_below_fade() -> void:
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	classes.fill(CombatService.TerrainClass.WATER)
	# 北岸带一个拐角：陆地在上方、右半边，左边是侧岸。
	for y: int in range(0, 14):
		for x: int in range(20, BattleMap.WIDTH):
			classes[y * BattleMap.WIDTH + x] = CombatService.TerrainClass.LAND
	var fields: Dictionary = BattleTerrainFields.fields_for(classes, 2.5, {"profile": "painted"})
	var signed: Image = fields["signed"]
	var hex: Image = fields["hex"]
	var height: Image = fields["height"]
	var grid: Vector2i = (
		Vector2i(BattleMap.WIDTH, BattleMap.HEIGHT) + BattleTerrainFields.MARGIN * 2
	)
	var size: Vector2 = Vector2(height.get_width() - 1, height.get_height() - 1)
	var exposed: int = 0
	var checked: int = 0
	var slope: int = 0
	for y: int in height.get_height():
		for x: int in height.get_width():
			var uv: Vector2 = Vector2(x, y) / size
			var d: float = minf(
				BattleCoastPaint._bilinear(signed, uv),
				BattleCoastPaint._bilinear(hex, uv) - BattleTerrainFields.PAINT_INSET
			)
			if d < -0.2 or d > 0.9:
				continue
			checked += 1
			var h: float = height.get_pixel(x, y).r
			if h > 0.0:
				exposed += 1
			if d < 0.0 and h < -0.1:
				slope += 1
	assert_gt(checked, 1000, "淡入段有足够样本（%d）" % checked)
	assert_eq(exposed, 0, "淡入段内地面不高出水面")
	assert_gt(slope, 0, "规则岸线外仍是往下的水下坡")
	assert_eq(grid.x * BattleTerrainFields.FINE + 1, height.get_width())


## 碎浪的扭动、扰动、成簇与宽度只在 surf_own（绘制岸图海战）里起作用；默认值让海上与港内照旧。
func test_surf_breakup_only_when_surf_own() -> void:
	var code: String = Hd2dSeaShared.WATER_SHADER.code
	assert_string_contains(code, "uniform float surf_warp = 0.0;", "默认不扭")
	assert_string_contains(code, "uniform float surf_jitter = 0.0;", "默认不扰动")
	var at: int = code.find("float fleck_cut = step(0.5, fleck);")
	assert_gt(at, 0, "默认仍是原来的硬阈值斑点")
	var branch: int = code.find("if (surf_own) {", at)
	assert_gt(branch, at, "新碎浪只在 surf_own 分支")
	var body: String = code.substr(branch, code.find("\n\t}\n", branch) - branch)
	assert_string_contains(
		body, "vnoise(q * shore_warp_freq + vec2(17.3, 5.1))", "与岸图 edge_bend 同一噪声"
	)
	assert_string_contains(body, "surf_gate_freq", "沿岸成簇留空")
	assert_string_contains(body, "smoothstep(0.42, 0.62, fleck)", "斑点有深有浅")
	assert_string_contains(body, "mix(0.45, 1.0,", "成簇处只稀不断，空档不超过约 2 格")
	assert_false(body.contains("TIME"), "扭动只按世界坐标取值")
	for path: String in [
		"res://game/views/hd2d/sea/runtime/hd2d_sea_chunk.gd",
		"res://game/views/hd2d/city/hd2d_city_harbor.gd",
	]:
		var source: String = (load(path) as GDScript).source_code
		for key: String in ["surf_own", "surf_warp", "surf_jitter", "surf_gate_freq", "surf_width"]:
			assert_false(source.contains(key), "%s 不设 %s" % [path, key])


## 海战按格换算成世界单位：扭动幅度与岸图 edge_warp 相同，簇间距约 2.2 格。
func test_battle_converts_surf_cells_to_world_units() -> void:
	var look: BattleWaterLook = BattleWaterLook.from_desc({"edge_warp": 0.12})
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dSeaShared.WATER_SHADER
	look.apply_shore(material, 2.5)
	assert_almost_eq(_param(material, "surf_warp"), 0.3, 0.0001, "与岸图边缘同幅度 0.12 格")
	assert_almost_eq(_param(material, "surf_jitter"), 0.1, 0.0001, "小扰动 0.04 格")
	assert_almost_eq(_param(material, "surf_gate_freq"), 1.0 / 3.5, 0.0001, "约 1.4 格一簇")
	var width: Vector2 = material.get_shader_parameter("surf_width")
	assert_almost_eq(width.x, 0.075, 0.0001)
	assert_almost_eq(width.y, 0.35, 0.0001, "碎浪带宽度随沿岸变化")


func _param(material: ShaderMaterial, key: String) -> float:
	var value: float = material.get_shader_parameter(key)
	return value
