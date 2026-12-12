# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# C1 第二步：删忠实 2D 视图前，把经典海上视图上验过的“情报命令”规则补到 HD 海上视图。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func _view() -> Hd2dSeaView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.enter(session.ctx.state)
	return view


## ACC-M13-INPUT-C27
## 海上等输入时按“/”交出情报命令，不移动、不改游戏状态。C1 第二步为删经典视图补到 HD 海上视图（原 test_classic_movement 同名用例）。
func test_information_action_crosses_actual_sea_view_wait_without_movement() -> void:
	var view: Hd2dSeaView = _view()
	view.idle_steps = false
	var before: Dictionary = view.session.ctx.state.to_dict()
	var probe: Array[SeaCommand] = []
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame
	assert_true(view.controls.waiting)
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_SLASH
	event.pressed = true
	view.controls._unhandled_input(event)
	await get_tree().process_frame
	assert_eq(probe.size(), 1)
	if not probe.is_empty():
		assert_eq(probe[0].action, &"info")
	assert_eq(view.session.ctx.state.to_dict(), before)
	view.leave()
