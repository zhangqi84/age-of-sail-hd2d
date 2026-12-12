# 海战天气层（主导 10-26，海战缺口第 5 项）：原先夜、雾、暴风只换光照和浪，复用海上的 Hd2dSeaWeatherFx 补上
# 暴风的整屏雨幕与闪电、雾天的整屏雾层。不建 3D 雨粒子（rain_particles = false）：海战每场新建天气层，
# GPU 粒子的着色器随场次累积不回收（#544）。贴图与画面宽沿用海上场景描述的 weather 段，俯角取海战镜头。
class_name BattleWeather
extends RefCounted


## 挂在地形的父节点下（地形 release 时会清掉自己的子节点，单挑回来后天气要还在）。没有父节点时返回 null。
static func attach(terrain: BattleTerrain, art: ArtResolver) -> Hd2dSeaWeatherFx:
	var parent: Node = terrain.get_parent()
	if parent == null:
		return null
	var desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var weather: Dictionary = Hd2dSceneDesc.section(desc.scene(&"sea"), "weather")
	var ids: Dictionary = Hd2dSceneDesc.section(weather, "textures")
	var textures: Dictionary = {}
	for key: Variant in ids:
		var id: String = Hd2dSceneDesc.text(ids, str(key), "")
		textures[str(key)] = art.resolve(StringName(id), &"hd2d") if art != null else null
	var camera: Dictionary = Hd2dSceneDesc.section(desc.scene(&"battle"), "camera")
	var cell: float = maxf(terrain.projection.cell_size, 0.001)
	var fx: Hd2dSeaWeatherFx = Hd2dSeaWeatherFx.new()
	fx.name = "Weather"
	parent.add_child(fx)
	fx.configure(
		textures,
		terrain.region.size.x / cell,
		Hd2dSceneDesc.number(camera, "pitch_degrees", 34.0),
		false
	)
	# 雾分层（打磨第二档，用户 2026-10-26 选定）：两层噪声缓慢漂移、远处更浓（battle.json fog_layer）。
	var layer: Dictionary = Hd2dSceneDesc.section(desc.scene(&"battle"), "fog_layer")
	if not layer.is_empty():
		(
			fx
			. set_fog_params(
				{
					"amount": Hd2dSceneDesc.number(layer, "amount", 0.42),
					"drift":
					Vector2(
						Hd2dSceneDesc.number(layer, "drift_x", 0.0),
						Hd2dSceneDesc.number(layer, "drift_y", 0.0)
					),
					"far_bias": Hd2dSceneDesc.number(layer, "far_bias", 0.0),
				}
			)
		)
	var center: Vector2 = terrain.region.get_center()
	fx.set_focus_point(Vector3(center.x, 0.0, center.y))
	return fx
