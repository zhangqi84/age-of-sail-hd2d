# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 10-26 海战缺口第 2 项：海上进海战、接舷转单挑、单挑回海战、海战回海上加 0.35 秒淡化，
# 低档、演出速度 0、无头时跳过；只是表现，规则不等它。
extends GutTest


func after_each() -> void:
	Hd2dStage.preferred_tier = Hd2dStage.TIER_HIGH


func test_cover_fades_out_and_frees_itself() -> void:
	var parent: Node = Node.new()
	add_child_autofree(parent)
	var image: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var fade: SceneCrossfade = SceneCrossfade.cover_image(parent, image)
	assert_not_null(fade)
	assert_eq(fade.layer, SceneCrossfade.LAYER, "盖在战斗视图与面板之上")
	assert_eq(fade.cover_rect.mouse_filter, Control.MOUSE_FILTER_IGNORE, "不挡输入")
	await get_tree().create_timer(SceneCrossfade.SECONDS * 0.5).timeout
	assert_true(is_instance_valid(fade))
	assert_lt(fade.cover_rect.modulate.a, 1.0, "逐渐淡出")
	await get_tree().create_timer(SceneCrossfade.SECONDS).timeout
	assert_false(is_instance_valid(fade), "淡完自行释放")


func test_skips_when_instant_low_tier_headless_or_empty() -> void:
	var parent: Node = Node.new()
	add_child_autofree(parent)
	assert_false(SceneCrossfade.wanted(parent, 0.0), "演出速度 0 照旧硬切")
	Hd2dStage.preferred_tier = Hd2dStage.TIER_LOW
	assert_false(SceneCrossfade.wanted(parent, 1.0), "低档跳过")
	Hd2dStage.preferred_tier = Hd2dStage.TIER_MEDIUM
	assert_true(SceneCrossfade.wanted(parent, 1.0))
	var orphan: Node = Node.new()
	assert_false(SceneCrossfade.wanted(orphan, 1.0), "不在场景树里")
	orphan.free()
	assert_null(SceneCrossfade.cover_image(parent, Image.new()), "拿不到画面时跳过")
	if BattleFxParticles.headless():
		assert_null(SceneCrossfade.cover(parent, 1.0), "无头运行不截图")


func test_host_skips_fade_without_views_or_speed() -> void:
	var host: CombatViewHost = CombatViewHost.new()
	add_child_autofree(host)
	host.views = null
	assert_null(host._crossfade(&"battle"), "没配视图套时硬切")
	host.speed = 0.0
	host.views = ViewSet.new()
	assert_null(host._crossfade(&"duel"), "速度 0 跳过")


func _white() -> Image:
	var image: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return image


func test_cover_holds_until_new_scene_is_shown() -> void:
	var parent: Node = Node.new()
	add_child_autofree(parent)
	var done: Array[bool] = [false]
	var fade: SceneCrossfade = SceneCrossfade.cover_image(parent, _white())
	fade.shown = func() -> bool: return done[0]
	await get_tree().create_timer(SceneCrossfade.SECONDS * 1.5).timeout
	assert_eq(fade.cover_rect.modulate.a, 1.0, "地形没建好前静帧不淡")
	done[0] = true
	await get_tree().create_timer(SceneCrossfade.SECONDS * 0.5).timeout
	assert_lt(fade.cover_rect.modulate.a, 1.0, "就绪后开始淡出")
	await get_tree().create_timer(SceneCrossfade.SECONDS).timeout
	assert_false(is_instance_valid(fade))


func test_cover_gives_up_waiting_after_limit() -> void:
	var parent: Node = Node.new()
	add_child_autofree(parent)
	var fade: SceneCrossfade = SceneCrossfade.cover_image(parent, _white())
	fade.shown = func() -> bool: return false
	await get_tree().create_timer(SceneCrossfade.MAX_WAIT + SceneCrossfade.SECONDS + 0.3).timeout
	assert_false(is_instance_valid(fade), "最多等 1.5 秒，超时照常淡完")


class FakeBattle:
	extends BattleViewBase
	var terrain: BattleTerrain


func test_host_waits_for_hd_battle_terrain() -> void:
	var host: CombatViewHost = CombatViewHost.new()
	add_child_autofree(host)
	assert_true(host.battle_shown(), "没有海战时不等")
	var view: FakeBattle = FakeBattle.new()
	host.battle = view
	host.add_child(view)
	assert_true(host.battle_shown(), "没有 3D 地形的视图（忠实 2D）不等")
	var terrain: BattleTerrain = BattleTerrain.new()
	view.terrain = terrain
	assert_false(host.battle_shown(), "地形还在后台建")
	terrain.placeholder = Node3D.new()
	assert_true(host.battle_shown(), "地形就绪后淡出")
	terrain.placeholder.free()
	terrain.free()
