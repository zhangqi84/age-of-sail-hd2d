# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-161（RCW-0086）：斯德哥尔摩东侧起浓雾，海上画面几乎全白，海水、陆地、船体分不清。
# 原版浓雾只换雾色表（地形变灰，船与单位颜色不变，整屏照样看得见）。这里给雾定上限：雾天距离雾改为深度雾，
# 旗舰所在深度以内不起雾、往远处渐浓并封顶；整屏雾层在旗舰周围留清晰区、不透明度封顶。暴风、晴天的雾不变。
extends GutTest

const SEA: String = "res://content/hd2d/scenes/sea.json"


func _weather() -> Dictionary:
	var scene: Dictionary = JSON.parse_string(PackFiles.read_text(SEA))
	return scene["weather"]


func test_fog_uses_capped_depth_fog_starting_at_flagship() -> void:
	var desc: Dictionary = _weather()
	var env: Environment = Environment.new()
	Hd2dSeaFog.apply(env, desc, &"fog", true, 50.0, 1.0)
	assert_true(env.fog_enabled)
	assert_eq(env.fog_mode, Environment.FOG_MODE_DEPTH, "雾天用深度雾")
	assert_gte(env.fog_depth_begin, 50.0, "旗舰所在深度以内不起雾")
	assert_gt(env.fog_depth_end, env.fog_depth_begin)
	assert_lte(env.fog_density, 0.6, "雾的浓度有上限，不会整屏发白")


func test_storm_and_clear_keep_exponential_fog() -> void:
	var desc: Dictionary = _weather()
	var env: Environment = Environment.new()
	Hd2dSeaFog.apply(env, desc, &"fog", true, 50.0, 1.0)
	Hd2dSeaFog.apply(env, desc, &"storm", true, 50.0, 1.0)
	assert_eq(env.fog_mode, Environment.FOG_MODE_EXPONENTIAL, "离开雾天要换回指数雾")
	var factors: Dictionary = desc["fog_factor"]
	var storm: float = factors["storm"]
	assert_almost_eq(env.fog_density, storm / 50.0, 1e-6, "暴风仍按系数 ÷ 镜头距离")
	Hd2dSeaFog.apply(env, desc, &"clear", true, 50.0, 0.0)
	assert_false(env.fog_enabled, "晴天地貌不要雾时关掉")


func test_fog_layer_leaves_clear_area_and_caps_alpha() -> void:
	var params: Dictionary = Hd2dSeaFog.layer_params(_weather())
	var radius: float = params.get("clear_radius", 0.0)
	var cap: float = params.get("max_alpha", 1.0)
	assert_gt(radius, 0.0, "旗舰周围留清晰区")
	assert_lt(cap, 0.85, "雾层不透明度比原来的 0.85 低")
	assert_true(Hd2dSeaFog.layer_params({}).is_empty(), "没写参数时不改着色器默认值（海战照旧）")


func test_fog_layer_shader_defaults_keep_battle_unchanged() -> void:
	var shader: Shader = load("res://game/views/hd2d/sea/runtime/hd2d_sea_fog_layer.gdshader")
	var names: Array[String] = []
	for uniform: Dictionary in shader.get_shader_uniform_list():
		names.append(str(uniform["name"]))
	assert_has(names, "clear_center", "雾层有清晰区参数")
	assert_string_contains(shader.code, "uniform float clear_radius = 0.0;", "默认不留清晰区")
	assert_string_contains(shader.code, "uniform float max_alpha = 0.85;", "默认上限与原来相同")
