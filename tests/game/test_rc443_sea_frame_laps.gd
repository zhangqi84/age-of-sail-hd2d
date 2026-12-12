# 验收：无（RC-443 只加逐帧日志计时、不改行为：离港后海上脚本长帧要分出规则与视图各占多少）
# 慢帧明细另记：sea_flow（交出海上命令到同帧再要命令：这一 tick 的规则、事件、界面合计；跨帧的不记）、
# main_event（组合根各界面、表现层的事件处理合计）、sea_view_moved／sea_view_event（海上视图处理事件，含刷新）、
# hud_update（HUD 刷新）。sea_flow 减 main_event 约为规则侧。日志关着时一律不记。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func after_each() -> void:
	FrameLog.detail_on = false
	FrameLog._steps.clear()


func _view() -> Hd2dSeaView:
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
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 8.0)
	view.idle_steps = false
	view.enter(session.ctx.state)
	return view


func _moved() -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = &"voyage.moved"
	event.data = {"heading": 2, "moved": true}
	return event


func test_sea_view_event_is_timed_only_when_log_is_on() -> void:
	var view: Hd2dSeaView = _view()
	view.on_event(_moved())
	assert_true(FrameLog._steps.is_empty(), "日志关着不记")
	FrameLog.detail_on = true
	view.on_event(_moved())
	assert_true(FrameLog._steps.has(&"sea_view_moved"), "视图处理 voyage.moved 记一段")
	view.leave()


func test_timed_wraps_one_argument_callback() -> void:
	var seen: Array[int] = []
	var wrapped: Callable = FrameLog.timed(&"probe", func(value: int) -> void: seen.append(value))
	wrapped.call(3)
	assert_eq(seen, [3] as Array[int], "照常转交参数")
	assert_false(FrameLog._steps.has(&"probe"), "日志关着不记")
	FrameLog.detail_on = true
	wrapped.call(4)
	assert_true(FrameLog._steps.has(&"probe"))


func test_hud_update_is_timed() -> void:
	FrameLog.detail_on = true
	HudStatus.update(null, null, null, null)
	assert_true(FrameLog._steps.has(&"hud_update"))


## 交出命令后同一帧再要命令：中间这段记 sea_flow；跨了帧的不记。没有海上视图时 sea_input 当场返回取消。
func test_sea_flow_between_commands_only_within_one_frame() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	var input: GameInteraction = GameInteraction.new(host, box)
	FrameLog.detail_on = true
	assert_true((await input.sea_input()).cancelled)
	assert_false(FrameLog._steps.has(&"sea_flow"), "第一次要命令前没有上一段")
	assert_true((await input.sea_input()).cancelled)
	assert_true(FrameLog._steps.has(&"sea_flow"), "同帧的这一段记下")
	FrameLog._steps.clear()
	await get_tree().process_frame
	assert_true((await input.sea_input()).cancelled)
	assert_false(FrameLog._steps.has(&"sea_flow"), "跨帧的不记")
