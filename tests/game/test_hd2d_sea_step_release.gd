# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-10-29：全量 gut*.err 里有 “Resumed function '_play_points()' after await, but class instance
# is gone”（hd2d_sea_view.gd 的 await，#745 起）。on_event 不 await 地起一步补间，原先 _play_points 在补间结束后
# 还 await 一帧；视图在这一帧内释放（离开海上、用例收尾）时协程在实例已释放后恢复，引擎报错。复验要求 ERROR 为 0。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func _event() -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = &"voyage.moved"
	message.data = {"heading": 2, "moved": true}
	return message


func test_view_freed_right_after_step_does_not_resume_coroutine() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var fleet: Fleet = session.ctx.state.player_fleet()
	fleet.world_x = 14
	fleet.world_y = 13
	var world: WorldService = session.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.idle_steps = false
	view.enter(session.ctx.state)
	fleet.world_x = 15
	view.on_event(_event())
	# 逐帧等补间走完；走完后的下一帧开头（排在视图协程之前）直接释放整个海上舞台，同用例收尾时 autofree 的时序
	for frame: int in 120:
		await get_tree().process_frame
		if view._tween == null or not view._tween.is_running():
			break
	view.leave()
	stage.free()
	for frame: int in 3:
		await get_tree().process_frame
	assert_true(true, "释放后协程不再恢复；有引擎 ERROR 时 GUT 记为本用例的意外错误")
