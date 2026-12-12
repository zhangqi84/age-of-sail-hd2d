# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主线二打磨第二档“单挑打击感”（用户 2026-10-26 选定）：命中火花、顿帧、横震，胜负推近；
# 只是画面，演出速度 0 时全部跳过，演完镜头与精灵速度复原。
extends GutTest


func test_hit_sparks_freezes_and_shakes_then_restores() -> void:
	var world: Node3D = Node3D.new()
	add_child_autofree(world)
	var camera: Camera3D = Camera3D.new()
	world.add_child(camera)
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	world.add_child(sprite)
	sprite.speed = 1.0
	DuelImpact.hit(world, camera, Vector3(0.3, 1.0, 0.1), [sprite, null], 1.0)
	var sparks: Array[Node] = world.find_children("HitSpark", "Sprite3D", false, false)
	assert_eq(sparks.size(), 1, "接触点放火花")
	assert_eq(sprite.speed, 0.0, "顿帧")
	# 等火花真正离开场景树（上限 2 秒，超时判失败）：服务器高并发下一帧可能长过火花寿命与固定等待之差，
	# 计时器先于补间回调和帧末释放处理，固定等 0.3 秒会在火花释放前就检查（rc1385 偶发）。
	var gone: Array[bool] = [false]
	sparks[0].tree_exited.connect(func() -> void: gone[0] = true)
	var deadline: int = Time.get_ticks_msec() + 2000
	while not gone[0] and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_true(gone[0], "火花自行释放")
	await get_tree().create_timer(0.3).timeout
	assert_eq(sprite.speed, 1.0, "顿帧后复原")
	assert_almost_eq(camera.h_offset, 0.0, 0.001, "横震后回正")


func test_instant_speed_skips_everything() -> void:
	var world: Node3D = Node3D.new()
	add_child_autofree(world)
	var camera: Camera3D = Camera3D.new()
	world.add_child(camera)
	DuelImpact.hit(world, camera, Vector3.ZERO, [], 0.0)
	assert_eq(world.get_child_count(), 1, "速度 0 不放火花")
	var fov: float = camera.fov
	DuelImpact.push_in(camera, 0.4, 0.0)
	assert_eq(camera.fov, fov)


func test_outcome_pushes_camera_toward_winner() -> void:
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	var fov: float = camera.fov
	DuelImpact.push_in(camera, -0.4, 4.0)
	await get_tree().create_timer(DuelImpact.PUSH_SECONDS / 4.0 + 0.1).timeout
	assert_almost_eq(camera.fov, fov - DuelImpact.PUSH_DEGREES, 0.05, "视角收窄")
	assert_almost_eq(camera.h_offset, -0.4, 0.01, "焦点移向胜方")
