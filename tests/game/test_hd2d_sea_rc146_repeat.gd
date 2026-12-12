# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-146（RCW-0076）：皮耶特返航，白天海面上有一条笔直的竖向亮暗接缝。
# 原因：海面的离岸距离图 depth_tex 没写 repeat_disable，按默认重复采样；线性过滤在区块边缘半个 texel 内混进贴图另一侧
# 边缘的值。大西洋接缝（x = 2160 / 0）处两块并排、边缘直接露在画面里，第 8 列东缘外海混进西缘岸边，离岸距离骤降，
# 海色偏浅，画出一道亮竖线（服务器实拍：只把 depth 取样短路或 UV 往里收半个 texel，线就消失）。
# 按区块铺的贴图一律不平铺；本来就要平铺的纹理（海面法线、地表图集、树冠法线）保持重复。
extends GutTest

const WATER: String = "res://game/views/hd2d/sea/runtime/hd2d_sea_water.gdshader"
const GROUND: String = "res://game/views/hd2d/sea/runtime/hd2d_sea_ground.gdshader"
const TILED: Array[String] = ["normal_tex", "ground", "canopy_normal"]


## 着色器里每个 sampler 的名字 → 冒号后的提示串
func _samplers(path: String) -> Dictionary:
	var shader: Shader = load(path)
	var regex: RegEx = RegEx.create_from_string(
		"uniform\\s+sampler2D(?:Array)?\\s+(\\w+)\\s*:\\s*([^;]*);"
	)
	var out: Dictionary = {}
	for found: RegExMatch in regex.search_all(shader.code):
		out[found.get_string(1)] = found.get_string(2)
	return out


func test_region_textures_do_not_repeat() -> void:
	for path: String in [WATER, GROUND]:
		var samplers: Dictionary = _samplers(path)
		assert_gt(samplers.size(), 3, path)
		for name: String in samplers:
			var hints: String = samplers[name]
			if name in TILED:
				assert_string_contains(hints, "repeat_enable", "%s：%s 是平铺纹理" % [path, name])
			else:
				assert_string_contains(
					hints, "repeat_disable", "%s：%s 按区块铺，边缘不能混进另一侧" % [path, name]
				)


func test_depth_tex_is_covered() -> void:
	var samplers: Dictionary = _samplers(WATER)
	assert_true(samplers.has("depth_tex"))
	var hints: String = samplers.get("depth_tex", "")
	assert_string_contains(hints, "repeat_disable")
