# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：审计 HD2D-26、APP-16；2026-12-13 现代改进（DEC-MODERNIZE）：海上表现镜头解耦原版 24×24
# 逻辑视窗与 scroll_range 死区，无论 sea_origin 相对旗舰偏多少格，镜头始终持续居中对准旗舰；
# 仅在显式关闭 centered 时保留旧式视窗中心跟随。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func test_camera_stays_centered_on_flagship_when_origin_shifts() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 14
	player.world_y = 13
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.idle_steps = false
	view.enter(session.ctx.state)
	assert_eq(view.stage.rig.focus, view.player.position, "旗舰在视窗中心时镜头正对旗舰")
	# 逻辑视窗偏离旗舰（模拟原版 scroll_range=5 死区或分段边），表现镜头仍持续对准旗舰。
	world.sea_origin = Vector2i(4, 2)
	view.refresh()
	await _settle()
	assert_almost_eq(view.stage.rig.focus.x, view.player.position.x, 1e-4, "原点东偏时镜头仍居中对准旗舰")
	assert_almost_eq(view.stage.rig.focus.z, view.player.position.z, 1e-4)
	world.sea_origin = Vector2i(3, 8)
	view.refresh()
	await _settle()
	assert_almost_eq(view.stage.rig.focus.x, view.player.position.x, 1e-4, "原点南偏时镜头仍居中对准旗舰")
	assert_almost_eq(view.stage.rig.focus.z, view.player.position.z, 1e-4)
	world.sea_origin = Vector2i(3, 2)
	view.refresh()
	await _settle()
	assert_almost_eq(view.stage.rig.focus.x, view.player.position.x, 1e-4)
	view.leave()


## 镜头每 tick 时长至多挪一格；动画速度再快，tick 也不短于 SeaViewBase.STEP_MIN_SECONDS，等它走完。
func _settle() -> void:
	await get_tree().create_timer(SeaViewBase.STEP_MIN_SECONDS * 3.0).timeout
	await get_tree().process_frame
