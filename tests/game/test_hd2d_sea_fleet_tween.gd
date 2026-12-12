# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/architecture/hd2d.md §11.4 V3（SeaFleetLayer）；审计 NAV-16。
# NPC 舰队走一步时补间到新格（与旗舰同一步长），新出现、跳远或关动画时直接落位。
# 补间暂停后用 custom_step 手动推进，不依赖帧率。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func test_npc_fleet_tweens_one_step_and_snaps_on_jump() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var state: GameState = session.ctx.state
	var player: Fleet = state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	var npc: Fleet = Fleet.new()
	npc.uid = 999
	npc.slot = 1
	npc.status_condition_0 = true
	npc.world_x = 15
	npc.world_y = 13
	# 格内分数 30 时船落在整格船位（RC-098：海上按“整格 + 分数”连续摆放）
	npc.fraction_x = 30
	npc.fraction_y = 30
	state.fleets.append(npc)
	var world: WorldService = session.ctx.services.world
	world.lookout_radius = 6
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1.0)
	view.idle_steps = false
	view.enter(state)
	assert_true(view.fleets.drawn.has(npc.uid), "旗舰旁的舰队可见")
	var ship: Node3D = view.fleets.get_node("Fleet_%d" % npc.uid)
	var start: Vector3 = ship.position
	assert_eq(start, view.ship_point(Vector2i(15, 13)), "新出现直接落位")
	npc.world_x = 16
	view.refresh()
	assert_eq(ship.position, start, "走一步从原位补间，不瞬移")
	var tween: Tween = ship.get_meta(&"move")
	tween.pause()
	view.refresh()
	assert_true(tween.is_valid(), "目标没变时刷新不打断补间")
	var goal: Vector3 = view.ship_point(Vector2i(16, 13))
	tween.custom_step(view.step_duration() * 0.5)
	assert_almost_eq(ship.position.x, (start.x + goal.x) / 2.0, 1e-3, "走到半路")
	tween.custom_step(view.step_duration())
	assert_eq(ship.position, goal, "走完落在新格")
	npc.world_x = 20
	view.refresh()
	assert_eq(ship.position, view.ship_point(Vector2i(20, 13)), "跳远直接落位")
	view.animation_speed = 0.0
	npc.world_x = 19
	view.refresh()
	assert_eq(ship.position, view.ship_point(Vector2i(19, 13)), "关动画时直接落位")
	view.leave()
