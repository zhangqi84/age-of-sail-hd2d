# 需求：REQ-M13-PRESENT   验收：无（RC-412：RC20 复测敌方接舷开播那一帧 151 ms，疑为首次绘制编管线，未验证）
# 脚本建节点无头实测不到 2 ms；主导 11-30 批准：绳材质与网格共用、开战预放一组看不见的接舷部件、加 FrameLog 分段，画面不变。
# 这里核：绳子各段共用一份材质与网格、段长与原先现建的圆柱一致；第一次刷新单位后放了预热部件且几帧后释放，
# 预热件看不见（绳缩到千分之一、刀光近乎全透明）。
extends "res://tests/game/test_battle_boarding_fx.gd"


func test_rope_pieces_share_material_and_mesh_and_keep_their_length() -> void:
	var from: Vector3 = Vector3(0, 1, 0)
	var to: Vector3 = Vector3(4, 1, 0)
	var rope: Node3D = BattleBoardingFx.rope(from, to, 0.5, 0.03, 8)
	var other: Node3D = BattleBoardingFx.rope(Vector3.ZERO, Vector3(2, 0, 1), 0.2, 0.03, 8)
	add_child_autofree(rope)
	add_child_autofree(other)
	var first: MeshInstance3D = rope.get_child(0)
	var again: MeshInstance3D = other.get_child(3)
	assert_same(first.material_override, again.material_override, "共用一份材质")
	assert_same(first.mesh, again.mesh, "同粗细共用一份网格")
	var total: float = 0.0
	for piece: Node in rope.get_children():
		var segment: MeshInstance3D = piece
		total += segment.basis.y.length() * (segment.mesh as CylinderMesh).height
	var previous: Vector3 = from
	var expected: float = 0.0
	for index: int in range(1, 9):
		var weight: float = index / 8.0
		var point: Vector3 = from.lerp(to, weight) - Vector3(0.0, sin(weight * PI) * 0.5, 0.0)
		expected += previous.distance_to(point)
		previous = point
	assert_almost_eq(total, expected, 0.0001, "各段长度之和等于折线长")
	var axis: Vector3 = first.basis.y.normalized()
	assert_almost_eq(
		absf(axis.dot(Vector3.UP)), absf((first.position - from).normalized().dot(Vector3.UP)), 0.05
	)


func test_first_refresh_primes_invisible_boarding_parts_then_frees_them() -> void:
	var host: CombatViewHost = _host()
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var fx: BattleFxPlayer = view.fx
	var rope: Node3D = fx.get_node_or_null("BoardPrimeRope")
	var slash: Sprite3D = fx.get_node_or_null("BoardPrimeSlash")
	assert_not_null(rope, "放了预热绳")
	assert_not_null(slash, "放了预热刀光")
	if rope != null:
		assert_almost_eq(rope.scale.x, 0.001, 0.00001, "绳缩到千分之一")
	if slash != null:
		assert_lt(slash.modulate.a, 0.01, "刀光近乎全透明")
	for frame: int in 40:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	assert_null(fx.get_node_or_null("BoardPrimeRope"), "预热绳已释放")
	assert_null(fx.get_node_or_null("BoardPrimeSlash"), "预热刀光已释放")
