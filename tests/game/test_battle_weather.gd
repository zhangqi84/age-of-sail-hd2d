# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 10-26 海战缺口第 5 项（COMBAT-8）：海战复用海上天气层的整屏雨幕、闪电与雾层，不建 3D 雨粒子。
# GPU 粒子每建一个就新建一个粒子着色器且不回收（#544），所以“连开几场海战粒子着色器不增长”以场景里不出现
# GPUParticles3D 来保证（无头渲染器拿不到着色器计数）。
extends GutTest


func _battle(parent: Node, kind: StringName) -> BattleTerrain:
	var terrain: BattleTerrain = BattleTerrain.new()
	parent.add_child(terrain)
	terrain.build(PackedByteArray(), 2.5, "", Vector2i(118, 358))
	terrain.set_weather(kind, 2, 5)
	return terrain


func _gpu_particles(root: Node) -> int:
	return root.find_children("*", "GPUParticles3D", true, false).size()


func test_storm_and_fog_get_screen_layers_without_gpu_particles_over_several_battles() -> void:
	var world: Node3D = Node3D.new()
	add_child_autofree(world)
	for round_index: int in 4:
		var stage: Node3D = Node3D.new()
		world.add_child(stage)
		var terrain: BattleTerrain = _battle(stage, &"storm" if round_index % 2 == 0 else &"fog")
		assert_not_null(terrain.weather_fx, "雨雾天建天气层")
		assert_eq(terrain.weather_fx.get_parent(), stage, "挂在地形的父节点下")
		for frame: int in 3:
			await get_tree().process_frame
		assert_eq(_gpu_particles(world), 0, "第 %d 场：海战不建 3D 雨粒子" % (round_index + 1))
		stage.free()
	assert_eq(_gpu_particles(world), 0)


func test_clear_weather_builds_nothing_and_layer_survives_release() -> void:
	var stage: Node3D = Node3D.new()
	add_child_autofree(stage)
	var terrain: BattleTerrain = _battle(stage, &"clear")
	assert_null(terrain.weather_fx, "晴天不建天气层")
	terrain.set_weather(&"storm", 2, 5)
	var fx: Hd2dSeaWeatherFx = terrain.weather_fx
	assert_not_null(fx)
	terrain.release()
	assert_true(is_instance_valid(fx), "单挑休眠放掉地形时天气层还在")
	terrain.set_weather(&"clear", 2, 5)
	assert_eq(fx.kind, &"clear", "转晴时跟着关")


func test_sea_weather_without_rain_particles_still_toggles_screen_layers() -> void:
	var fx: Hd2dSeaWeatherFx = Hd2dSeaWeatherFx.new()
	add_child_autofree(fx)
	fx.configure({}, 34.0, 34.0, false)
	assert_eq(_gpu_particles(fx), 0)
	fx.set_weather(&"storm", false)
	fx.set_focus_point(Vector3(1.0, 0.0, 2.0))
	await get_tree().process_frame
	assert_eq(fx.camera_shake(), fx.camera_shake(), "无雨粒子时其余接口照常")
	fx.set_weather(&"clear", false)
	assert_eq(fx.flash_amount(), 0.0, "转晴不再闪电")


## 打磨第二档“雾分层”：海战雾层两层缓慢漂移、远处更浓；海上天气层不调用，保持默认。
func test_battle_fog_drifts_and_thickens_far_while_sea_keeps_defaults() -> void:
	var stage: Node3D = Node3D.new()
	add_child_autofree(stage)
	var terrain: BattleTerrain = _battle(stage, &"fog")
	var fog: ShaderMaterial = terrain.weather_fx._fog.material
	var drift: Vector2 = fog.get_shader_parameter("drift")
	var far_bias: float = fog.get_shader_parameter("far_bias")
	assert_gt(drift.length(), 0.0, "海战雾层缓慢漂移")
	assert_gt(far_bias, 0.0, "远浓近淡")
	var sea: Hd2dSeaWeatherFx = Hd2dSeaWeatherFx.new()
	add_child_autofree(sea)
	sea.configure({}, 34.0, 34.0, false)
	var plain: ShaderMaterial = sea._fog.material
	var unset: bool = plain.get_shader_parameter("drift") == null
	assert_true(unset, "海上没设，着色器取默认值（不漂移）")
