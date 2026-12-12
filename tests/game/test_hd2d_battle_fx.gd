# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-battle-fx-particles.md（海战着火、冒烟、炮烟、炮口火光的粒子版；#544 改用 CPUParticles3D；
# §4 美术第二轮，用户 2026-10-25 认可：参数按 §4.1，写在代码取值里，清单同名项可覆盖）。
extends GutTest


func test_cpu_particles_with_real_art_run_and_free_cleanly() -> void:
	# #544：粒子版改用 CPUParticles3D 后无头也照常用粒子。四种特效挂上场景树播几帧再释放，GUT 不应有引擎错误。
	var particles: BattleFxParticles = BattleFxParticles.new(
		ArtResolver.new(), 2.5, Hd2dStage.TIER_HIGH
	)
	assert_true(particles.available(), "第二轮序列帧齐全时用粒子版")
	var root: Node3D = Node3D.new()
	add_child_autofree(root)
	var nodes: Array[Node3D] = [
		particles.damage_smoke(1),
		particles.fire(2),
		particles.cannon_smoke(Vector2.LEFT, 0.7, 3),
		particles.muzzle_flash(4, Vector2.LEFT, 180.0),
	]
	for node: Node3D in nodes:
		root.add_child(node)
		for emitter: CPUParticles3D in BattleFxParticles.emitters_of(node):
			assert_true(emitter.emitting)
			var material: StandardMaterial3D = (
				(emitter.mesh as QuadMesh).material as StandardMaterial3D
			)
			assert_not_null(material.albedo_texture, "%s 有贴图" % emitter.name)
	for frame: int in 5:
		await get_tree().process_frame
	# 网格按清单（content/art/hd2d/fx/particles/manifest.json）。
	var smoke: CPUParticles3D = nodes[0] as CPUParticles3D
	var smoke_material: StandardMaterial3D = (smoke.mesh as QuadMesh).material as StandardMaterial3D
	assert_eq(smoke_material.particles_anim_h_frames, 8, "smoke_roll 8×8")
	assert_almost_eq(smoke.lifetime, 3.2, 0.001, "冒烟寿命 3.2")
	assert_eq(smoke.amount, 18, "高档 18 个")
	for node: Node3D in nodes:
		node.free()


func test_second_round_parameters() -> void:
	# §4.1：火舌 5 簇两层（mix 勾轮廓、add 发亮）、焰心与甲板火光、火星、火上黑烟；炮烟按初速分段从小到大；
	# 炮口火光沿炮管转角，带两层光晕与火星。
	var particles: BattleFxParticles = BattleFxParticles.new(null, 2.5, Hd2dStage.TIER_HIGH)
	particles.wind = Vector2(1.0, 0.0)
	var fire: Node3D = particles.fire(1)
	var flames: Array[CPUParticles3D] = []
	for emitter: CPUParticles3D in BattleFxParticles.emitters_of(fire):
		if emitter.name.begins_with("Flame_"):
			flames.append(emitter)
	assert_eq(flames.size(), 10, "5 簇 × 2 层")
	var base: StandardMaterial3D = (flames[0].mesh as QuadMesh).material as StandardMaterial3D
	var glow: StandardMaterial3D = (flames[1].mesh as QuadMesh).material as StandardMaterial3D
	assert_eq(base.blend_mode, BaseMaterial3D.BLEND_MODE_MIX, "打底一层普通混合")
	assert_eq(glow.blend_mode, BaseMaterial3D.BLEND_MODE_ADD, "上面一层叠加")
	assert_almost_eq(base.albedo_color.r, 0.95, 0.001, "按层着色")
	assert_true(base.particles_anim_loop, "火舌循环播放")
	assert_almost_eq(flames[0].lifetime, 64.0 / 30.0, 0.001, "30 fps 放完 64 帧")
	assert_almost_eq(flames[2].anim_offset_min, 13.0 / 64.0, 0.001, "相邻两簇错开 13 帧")
	var edge: float = (flames[0].mesh as QuadMesh).size.y
	assert_between(edge, 0.58 * 0.7 * 2.5 - 0.001, 0.89 * 0.7 * 2.5 + 0.001, "两侧火舌乘 0.7")
	assert_not_null(fire.find_child("Glow_fire_core", false, false), "焰心")
	assert_not_null(fire.find_child("Glow_deck_glow", false, false), "甲板火光")
	var embers: CPUParticles3D = (
		fire.find_child("Particles_fire_ember", false, false) as CPUParticles3D
	)
	assert_eq(embers.amount, 22, "火星 22 颗")
	assert_gt(embers.gravity.x, 0.0, "火星顺风飘")
	var black: CPUParticles3D = (
		fire.find_child("Particles_fire_smoke", false, false) as CPUParticles3D
	)
	assert_eq(black.amount, 14, "火上黑烟 14 个")
	assert_almost_eq(black.lifetime, 2.8, 0.001)
	assert_lt(black.color_ramp.get_color(2).r, 1.0, "黑烟比受损冒烟暗")
	var smoke: CPUParticles3D = particles.damage_smoke(2)
	assert_gt(smoke.gravity.x, 0.0, "冒烟顺风加速飘")
	assert_eq(smoke.draw_order, CPUParticles3D.DRAW_ORDER_LIFETIME, "新粒子在前")
	var puff: Node3D = particles.cannon_smoke(Vector2.RIGHT, 1.0, 2)
	var bands: Array[CPUParticles3D] = BattleFxParticles.emitters_of(puff)
	assert_eq(bands.size(), 3, "初速分三段")
	var total: int = 0
	for index: int in bands.size():
		total += bands[index].amount
		assert_true(bands[index].one_shot, "炮烟只喷一轮")
		assert_gt(bands[index].direction.x, 0.9, "顺炮口朝外喷")
		if index > 0:
			assert_almost_eq(
				bands[index].initial_velocity_min, bands[index - 1].initial_velocity_max, 0.001
			)
	assert_eq(total, 13, "高档 13 个")
	# 指数阻尼 4：最快一颗停在 4.0 ÷ 4 = 1 格处；线性阻尼下 v² ÷ 2d 应相同。
	var fastest: CPUParticles3D = bands[2]
	var reach: float = (
		fastest.initial_velocity_max * fastest.initial_velocity_max / (2.0 * fastest.damping_max)
	)
	assert_almost_eq(reach, 1.0 * 2.5, 0.001, "停止距离与指数阻尼相同")
	var flash: Node3D = particles.muzzle_flash(3, Vector2.RIGHT, 30.0)
	var parts: Array[CPUParticles3D] = BattleFxParticles.emitters_of(flash)
	assert_eq(parts.size(), 4, "火光、两层光晕、火星")
	assert_almost_eq(parts[0].angle_min, 30.0, 0.001, "沿炮管转角")
	assert_gt(parts[0].position.x, 0.0, "中心在炮口前方")
	assert_eq(parts[3].amount, 12, "火星 12 颗")
	for node: Node in [fire, smoke, puff, flash]:
		node.free()


func test_manifest_entries_override_code_values() -> void:
	# 美术调参只改清单：特效项同名字段盖在代码取值上，base 继承受损冒烟。
	var particles: BattleFxParticles = BattleFxParticles.new(null, 2.5, Hd2dStage.TIER_LOW)
	particles._specs = {
		"fire_flame": {"amount": [2, 2, 2], "layers": [{"blend": "add"}]},
		"fire_smoke": {"lifetime": 2.0},
	}
	var spec: Dictionary = particles.spec("fire_smoke")
	assert_almost_eq(Hd2dSceneDesc.number(spec, "lifetime", 0.0), 2.0, 0.001, "清单覆盖")
	assert_almost_eq(Hd2dSceneDesc.number(spec, "rise_power", 0.0), 0.85, 0.001, "继承受损冒烟")
	var fire: Node3D = particles.fire(1)
	var flames: int = 0
	for emitter: CPUParticles3D in BattleFxParticles.emitters_of(fire):
		if emitter.name.begins_with("Flame_"):
			flames += 1
	assert_eq(flames, 2, "两簇一层")
	var smoke: CPUParticles3D = particles.damage_smoke(1)
	assert_eq(smoke.amount, 6, "低档 6 个")
	fire.free()
	smoke.free()


func test_miss_landings_keep_clear_of_the_hull() -> void:
	# 美术 10-25 核对：未命中的落点离船身中线至少半个船宽再加 0.15 格；落在船身范围内的按命中放木屑。
	var cell: float = 2.5
	var half_beam: float = 0.4
	var forward: Vector2 = Vector2(0.6, -0.8)
	var side: Vector2 = Vector2(-forward.y, forward.x)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var sides: Dictionary = {}
	for shot: int in 200:
		var miss: Vector3 = BattleFxPlayer.miss_offset(rng, forward, half_beam, cell)
		var across: float = Vector2(miss.x, miss.z).dot(side)
		assert_true(absf(across) >= half_beam + 0.15 * cell - 0.0001, "离船身中线够远")
		assert_false(BattleFxPlayer.inside_hull(miss, forward, 2.5, half_beam), "不落在船身范围内")
		sides[signf(across)] = true
	assert_eq(sides.size(), 2, "两舷都有落点")
	assert_true(
		BattleFxPlayer.inside_hull(Vector3(0.3, 0.0, -0.4), forward, 2.5, half_beam), "船身上算命中"
	)
