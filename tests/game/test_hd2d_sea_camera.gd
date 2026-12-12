# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-sea.md §2（视窗随规则的 sea_origin 移动）；MOD-13:EFFECTIVE:R04（CA9 镜头 0..10）；
# 审计 HD2D-26、APP-16。镜头对准规则视窗中心：旗舰在视窗相对 11 格处时镜头正对旗舰，
# 视窗按海上移動值留边距跟随时，镜头随视窗偏离旗舰，偏移平滑靠过去。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func test_camera_follows_rule_window_center() -> void:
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
	# 边距留出一格：视窗比旗舰偏东一格，镜头随视窗中心偏东。
	world.sea_origin = Vector2i(4, 2)
	view.refresh()
	await _settle()
	var expected: Vector3 = view.player.position + Vector3(view.cell_size, 0.0, 0.0)
	assert_almost_eq(view.stage.rig.focus.x, expected.x, 1e-4, "镜头对准视窗中心")
	assert_almost_eq(view.stage.rig.focus.z, expected.z, 1e-4)
	# 视窗挪回旗舰处，镜头回到旗舰。
	world.sea_origin = Vector2i(3, 2)
	view.refresh()
	await _settle()
	assert_almost_eq(view.stage.rig.focus.x, view.player.position.x, 1e-4)
	view.leave()


## 镜头每 tick 时长至多挪一格；动画速度再快，tick 也不短于 SeaViewBase.STEP_MIN_SECONDS，等它走完。
func _settle() -> void:
	await get_tree().create_timer(SeaViewBase.STEP_MIN_SECONDS * 3.0).timeout
	await get_tree().process_frame
