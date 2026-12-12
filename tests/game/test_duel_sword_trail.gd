# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-duel-trail.md（用户 2026-10-29 定“直剑＋引擎剑影”）：剑身数据按清单 blade 读入，
# 剑影按输出帧历史插值画扫过的带：慢扫不画、越旧越淡、量不准的帧断开；若昂真实素材出刀时画出剑影。
extends GutTest


func _entry(k: int, root: Vector2, tip: Vector2) -> Dictionary:
	return {"k": k, "valid": true, "root": root, "tip": tip}


func _gap(k: int) -> Dictionary:
	return {"k": k, "valid": false}


func _count(built: Dictionary) -> int:
	var points: PackedVector2Array = built["points"]
	return points.size()


func _surfaces(trail: DuelSwordTrail) -> int:
	var mesh: ArrayMesh = trail.mesh as ArrayMesh
	return mesh.get_surface_count()


func test_slow_sweep_draws_nothing_fast_sweep_draws_band() -> void:
	var slow: Array[Dictionary] = [
		_entry(1, Vector2.ZERO, Vector2(100, 0)), _entry(2, Vector2.ZERO, Vector2(100, 14))
	]
	var built: Dictionary = DuelSwordTrail.build(slow, 2)
	assert_eq(_count(built), 0, "蓄力时刀尖每帧 14 像素（若昂 attack_1 刀前最快）不画")
	var fast: Array[Dictionary] = [
		_entry(1, Vector2.ZERO, Vector2(100, 0)), _entry(2, Vector2.ZERO, Vector2(0, 100))
	]
	built = DuelSwordTrail.build(fast, 2)
	var points: PackedVector2Array = built["points"]
	var colors: PackedColorArray = built["colors"]
	assert_gt(points.size(), 0, "快扫画出剑影")
	assert_eq(points.size() % 3, 0, "三角形")
	assert_eq(points.size(), colors.size())
	# 90° 按每步 5° 插 18 步，每步 4 条加两圈羽化边，每条 6 个顶点。
	assert_eq(points.size(), 18 * (DuelSwordTrail.STRIPS + 2) * 6)
	var brightest: float = 0.0
	for color: Color in colors:
		assert_between(color.a, 0.0, DuelSwordTrail.ALPHA + 0.0001)
		brightest = maxf(brightest, color.a)
	assert_gt(brightest, 0.5, "新剑影刀尖一侧接近最浓")
	for point: Vector2 in points:
		assert_lte(point.length(), 100.0 + DuelSwordTrail.FEATHER + 0.01, "不超出刀尖外羽化边")
		assert_gte(point.length(), 100.0 * DuelSwordTrail.INNER - 2.0, "只画剑身外段")


func test_old_sweep_fades_out_and_gap_breaks_trail() -> void:
	var fast: Array[Dictionary] = [
		_entry(1, Vector2.ZERO, Vector2(100, 0)), _entry(2, Vector2.ZERO, Vector2(0, 100))
	]
	var aged: Dictionary = DuelSwordTrail.build(fast, 5)
	assert_eq(_count(aged), 0, "超过寿命 2.2 输出帧后淡尽")
	var broken: Array[Dictionary] = [
		_entry(1, Vector2.ZERO, Vector2(100, 0)), _gap(2), _entry(3, Vector2.ZERO, Vector2(0, 100))
	]
	var built: Dictionary = DuelSwordTrail.build(broken, 3)
	assert_eq(_count(built), 0, "量不准的帧断开，不跨过去连")


func test_alpha_curves_follow_doc() -> void:
	assert_almost_eq(DuelSwordTrail._alpha(0.0), 0.95, 0.0001)
	assert_almost_eq(DuelSwordTrail._alpha(2.2), 0.0, 0.0001)
	assert_almost_eq(DuelSwordTrail._inner(0.0), 0.55, 0.0001)
	assert_almost_eq(DuelSwordTrail._inner(2.2), 1.0, 0.0001)
	assert_almost_eq(DuelSwordTrail._strip(3), 1.0, 0.0001, "刀尖一侧那条最亮")
	assert_almost_eq(DuelSwordTrail._strip(0), 0.25 + 0.75 * pow(0.25, 1.5), 0.0001)


func test_joao_attack_draws_trail_and_idle_clears_it() -> void:
	var resolver: ArtResolver = ArtResolver.new()
	var sprite: Hd2dIndexedSprite = Hd2dIndexedSprite.new()
	add_child_autofree(sprite)
	sprite.set_process(false)
	var states: Array[StringName] = [&"idle", &"attack_2"]
	if not sprite.load_sequences(resolver, "original:person:0:duel", states):
		pending("若昂单挑素材未入库；缺素材不计为通过")
		return
	var trail: DuelSwordTrail = DuelSwordTrail.new(sprite)
	trail.set_process(false)
	sprite.add_child(trail)
	sprite.play(&"idle")
	assert_eq(sprite.blade_points().size(), 0, "待机没有剑身数据")
	sprite.play(&"attack_2")
	var drew: bool = false
	var hit: int = sprite.hit_frame(&"attack_2")
	for step: int in hit + 4:
		sprite.advance(1.0 / 24.0)
		trail.advance(1.0 / 24.0)
		drew = drew or _surfaces(trail) > 0
	assert_true(drew, "出刀到命中帧之间画出剑影")
	sprite.facing_right = false
	var flipped: PackedVector2Array = sprite.blade_points()
	sprite.facing_right = true
	var straight: PackedVector2Array = sprite.blade_points()
	if straight.size() == 2:
		assert_almost_eq(flipped[1].x, -straight[1].x, 0.01, "翻转时刀尖 x 取反")
		assert_gt(straight[1].y, 0.0, "刀尖在地面以上（y 向上为正）")
	sprite.play(&"idle")
	for step: int in 6:
		trail.advance(1.0 / 24.0)
	assert_eq(_surfaces(trail), 0, "收刀后旧剑影淡尽")
