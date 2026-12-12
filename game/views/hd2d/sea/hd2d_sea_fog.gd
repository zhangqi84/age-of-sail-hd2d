# HD-2D 海上视图：雾天的距离雾与整屏雾层参数（RC-161：浓雾时画面近白，海水、陆地、船体分不清）。
# 原版浓雾只换雾色表：地形、海面换成中等偏暗的灰，船与单位的颜色不变，整屏照样看得见（色表 MOD05 PALETTE:4）。
# 这里给雾定上限：旗舰所在深度以内不起距离雾，往画面上方（更远处）渐浓、封顶 fog_depth.max；
# 整屏雾层在旗舰周围留清晰区（fog_layer.clear_radius，按画面高度计），雾层不透明度封顶 fog_layer.max_alpha。
# 参数在 sea.json 的 weather 段；暴风与晴天仍按“系数 ÷ 镜头距离”的指数雾，不变。
class_name Hd2dSeaFog
extends RefCounted


## 写舞台环境的距离雾。weather：clear / storm / calm / fog；fog_scale 为地貌光照给的晴天雾倍数。
static func apply(
	env: Environment,
	weather_desc: Dictionary,
	weather: StringName,
	enabled: bool,
	camera_distance: float,
	fog_scale: float
) -> void:
	var heavy: bool = weather in [&"fog", &"storm"]
	var factors: Dictionary = Hd2dSceneDesc.section(weather_desc, "fog_factor")
	var key: String = String(weather) if heavy else "clear"
	var factor: float = Hd2dSceneDesc.number(factors, key, 0.04)
	var distance: float = maxf(1.0, camera_distance)
	env.fog_enabled = enabled and (heavy or fog_scale > 0.01)
	env.fog_sky_affect = Hd2dSceneDesc.number(
		Hd2dSceneDesc.section(weather_desc, "fog_sky_affect"),
		"fog" if weather == &"fog" else "other",
		0.5
	)
	var depth: Dictionary = Hd2dSceneDesc.section(weather_desc, "fog_depth")
	if weather == &"fog" and not depth.is_empty():
		# 深度雾：雾量 = pow(smoothstep(起, 止, 距离), 曲线) × 浓度；起止按镜头到旗舰的距离折算
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = distance * Hd2dSceneDesc.number(depth, "begin", 1.0)
		env.fog_depth_end = distance * Hd2dSceneDesc.number(depth, "end", 1.6)
		env.fog_depth_curve = Hd2dSceneDesc.number(depth, "curve", 1.0)
		env.fog_density = Hd2dSceneDesc.number(depth, "max", 0.6)
		return
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = factor / distance * (1.0 if heavy else fog_scale)


## 整屏雾层的海上参数（清晰区半径、过渡宽度、不透明度上限）；场景描述没写时取着色器默认值（不留清晰区）。
static func layer_params(weather_desc: Dictionary) -> Dictionary:
	var layer: Dictionary = Hd2dSceneDesc.section(weather_desc, "fog_layer")
	var out: Dictionary = {}
	for key: String in ["clear_radius", "clear_soft", "max_alpha"]:
		if layer.has(key):
			out[key] = Hd2dSceneDesc.number(layer, key, 0.0)
	return out
